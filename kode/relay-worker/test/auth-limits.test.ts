import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import { envelopeId, mailbox, makeIdentity, openWs, paddedBlob, send, signedJson, b64 } from "./helpers";

describe("KODE worker abuse controls", () => {
  it("rejects unsigned requests before they can touch relay state", async () => {
    const box = mailbox();
    const unsigned = await SELF.fetch("https://kode-relay.test/v1/send", {
      method: "POST",
      headers: { "content-type": "application/json", "cf-connecting-ip": "198.51.100.9", "cf-ipcountry": "TR", "x-kode-client": "3" },
      body: JSON.stringify({ mailbox: box, id: envelopeId(), b: b64(paddedBlob(4096)) }),
    });
    expect(unsigned.status).toBe(401);
    expect(((await unsigned.json()) as { c: string }).c).toBe("unsigned");

    const idn = await makeIdentity();
    const poll = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    expect(((await poll.json()) as { envelopes: unknown[] }).envelopes).toHaveLength(0);
  });

  it("rejects invalid identity signatures", async () => {
    const idn = await makeIdentity();
    const { signHeaders } = await import("./helpers");
    const body = JSON.stringify({ mailbox: mailbox(), waitMs: 0 });
    const headers = await signHeaders(idn, "POST", "/v1/poll", new TextEncoder().encode(body).buffer as ArrayBuffer);
    headers["x-kode-sig"] = headers["x-kode-sig"]!.replace(/[A-Za-z0-9]/, (ch) => (ch === "A" ? "B" : "A"));
    const res = await SELF.fetch("https://kode-relay.test/v1/poll", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        ...headers,
      },
      body,
    });
    expect(res.status).toBe(401);
  });

  it("rejects oversized JSON bodies", async () => {
    const idn = await makeIdentity();
    const huge = "x".repeat(8_000_100);
    const res = await signedJson(idn, "/v1/send", { mailbox: mailbox(), id: envelopeId(), b: huge });
    expect(res.status).toBe(413);
  });

  it("rate-limits a noisy identity", async () => {
    const idn = await makeIdentity();
    let limited = false;
    for (let i = 0; i < 220; i++) {
      const res = await signedJson(idn, "/v1/poll", { mailbox: mailbox(), waitMs: 0 });
      if (res.status === 429) {
        limited = true;
        break;
      }
    }
    expect(limited).toBe(true);
  });

  it("caps websocket connections per identity", async () => {
    const idn = await makeIdentity();
    const sockets = [await openWs(idn), await openWs(idn), await openWs(idn), await openWs(idn)];
    const path = "/v1/ws";
    const { signHeaders } = await import("./helpers");
    const headers = {
      ...(await signHeaders(idn, "GET", path, new ArrayBuffer(0))),
      Upgrade: "websocket",
      "cf-ipcountry": "TR",
      "x-kode-client": "3",
    };
    const overflow = await SELF.fetch(`https://kode-relay.test${path}`, { headers });
    expect(overflow.status).toBe(429);
    for (const socket of sockets) socket.close();
  });

  it("rejects malformed websocket messages", async () => {
    const idn = await makeIdentity();
    const ws = await openWs(idn);
    const err = new Promise<Record<string, unknown>>((resolve) => {
      ws.addEventListener("message", (event) => resolve(JSON.parse(String(event.data)) as Record<string, unknown>));
    });
    send(ws, { t: "put", from: "KODE-AAAA-BBBB" });
    expect((await err).t).toBe("err");
    ws.close();
  });

  it("returns STUN-only ICE servers when TURN secrets are missing", async () => {
    const idn = await makeIdentity();
    const unsigned = await SELF.fetch("https://kode-relay.test/v1/turn-credentials", {
      method: "POST",
      headers: { "cf-connecting-ip": "198.51.100.10", "cf-ipcountry": "TR", "x-kode-client": "3" },
    });
    expect(unsigned.status).toBe(401);
    const signed = await signedJson(idn, "/v1/turn-credentials", {});
    expect(signed.status).toBe(200);
    const body = (await signed.json()) as { iceServers: Array<{ urls: string[] }>; turn: boolean };
    expect(body.turn).toBe(false);
    expect(body.iceServers).toEqual([{ urls: ["stun:stun.cloudflare.com:3478"] }]);
  });
});
