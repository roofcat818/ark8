import { describe, expect, it } from "vitest";
import {
  b64,
  envelopeId,
  mailbox,
  makeIdentity,
  openWs,
  paddedBlob,
  send,
  signedJson,
  waitFor,
} from "./helpers";

describe("relay loop guard", () => {
  it("does not reply to a repeated sub on the same socket", async () => {
    const idn = await makeIdentity();
    const ws = await openWs(idn);
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    expect((await signedJson(idn, "/v1/send", { mailbox: box, id, b: b64(blob) })).status).toBe(200);

    const first: Array<Record<string, unknown>> = [];
    const onFirst = (event: MessageEvent) => {
      first.push(JSON.parse(String(event.data)) as Record<string, unknown>);
    };
    ws.addEventListener("message", onFirst);
    send(ws, { t: "sub", m: [box] });
    const deadline = Date.now() + 2000;
    while (Date.now() < deadline && !first.some((m) => m.t === "ok")) {
      await new Promise((resolve) => setTimeout(resolve, 20));
    }
    ws.removeEventListener("message", onFirst);
    expect(first.some((m) => m.t === "ok")).toBe(true);
    expect(first.some((m) => m.t === "env" && m.id === id)).toBe(true);

    const seen: Array<Record<string, unknown>> = [];
    const onMsg = (event: MessageEvent) => {
      seen.push(JSON.parse(String(event.data)) as Record<string, unknown>);
    };
    ws.addEventListener("message", onMsg);
    send(ws, { t: "sub", m: [box] });
    send(ws, { t: "sub", m: [box] });
    await new Promise((resolve) => setTimeout(resolve, 250));
    ws.removeEventListener("message", onMsg);
    expect(seen).toEqual([]);

    const extra = mailbox();
    const changed = waitFor(ws, (m) => m.t === "ok");
    send(ws, { t: "sub", m: [box, extra] });
    await changed;
    ws.close();
  });

  it("drops over-limit socket messages and closes a flooding socket", async () => {
    const idn = await makeIdentity();
    const ws = await openWs(idn);
    const replies: Array<Record<string, unknown>> = [];
    ws.addEventListener("message", (event) => {
      replies.push(JSON.parse(String(event.data)) as Record<string, unknown>);
    });

    for (let i = 0; i < 50; i++) send(ws, { t: "presence", state: "online" });
    await new Promise((resolve) => setTimeout(resolve, 200));
    const oks = replies.filter((m) => m.t === "ok").length;
    expect(oks).toBeGreaterThan(0);
    expect(oks).toBeLessThanOrEqual(40);
    expect(replies.some((m) => m.t === "err" && m.c === "rate_limited")).toBe(true);

    const closed = waitForClose(ws, 6_000);
    const started = Date.now();
    while (Date.now() - started < 3_500 && ws.readyState === WebSocket.OPEN) {
      send(ws, { t: "presence", state: "online" });
      await new Promise((resolve) => setTimeout(resolve, 5));
    }
    const event = await closed;
    expect(event.code).toBe(1000);

    const again = await openWs(idn);
    const reconnectReplies: Array<Record<string, unknown>> = [];
    again.addEventListener("message", (event) => {
      reconnectReplies.push(JSON.parse(String(event.data)) as Record<string, unknown>);
    });
    for (let i = 0; i < 20; i++) send(again, { t: "presence", state: "online" });
    await new Promise((resolve) => setTimeout(resolve, 200));
    expect(reconnectReplies.filter((m) => m.t === "ok").length).toBeLessThanOrEqual(5);
    again.close();
  });
});

function waitForClose(ws: WebSocket, timeoutMs: number): Promise<CloseEvent> {
  return new Promise((resolve, reject) => {
    if (ws.readyState === WebSocket.CLOSED) {
      resolve(new CloseEvent("close", { code: 1000 }));
      return;
    }
    const timer = setTimeout(() => {
      ws.removeEventListener("close", onClose);
      reject(new Error("timeout waiting for ws close"));
    }, timeoutMs);
    const onClose = (event: CloseEvent) => {
      clearTimeout(timer);
      ws.removeEventListener("close", onClose);
      resolve(event);
    };
    ws.addEventListener("close", onClose);
  });
}
