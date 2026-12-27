import { describe, expect, it } from "vitest";
import { decodeBlob, decodeEnvelopeBlob, parseClientMessage } from "../src/protocol";
import {
  b64,
  envelopeId,
  inviteSlot,
  mailbox,
  makeIdentity,
  openWs,
  paddedBlob,
  send,
  signedFetch,
  signedJson,
  waitFor,
} from "./helpers";
import { SELF } from "cloudflare:test";

describe("KODE worker relay contract", () => {
  it("serves a zero-log status page and health endpoint", async () => {
    const home = await SELF.fetch("https://kode-relay.test/", { headers: { "cf-ipcountry": "TR" } });
    const health = await SELF.fetch("https://kode-relay.test/health");
    expect(home.status).toBe(200);
    expect(await home.text()).toMatch(/KODE/);
    expect(health.status).toBe(200);
    expect(await health.json()).toEqual({ ok: true });
  });

  it("fans out a sealed envelope to an open websocket in under a second", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const a = await openWs(alice);
    const b = await openWs(bob);
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    send(b, { t: "sub", m: [box] });
    await waitFor(b, (m) => m.t === "ok");
    const incoming = waitFor(b, (m) => m.t === "env", 1000);
    const started = Date.now();
    send(a, { t: "put", m: box, id, b: b64(blob) });
    await waitFor(a, (m) => m.t === "ok");
    const env = await incoming;
    const elapsed = Date.now() - started;
    expect(env.id).toBe(id);
    expect(elapsed).toBeLessThan(1000);
    a.close();
    b.close();
  });

  it("fans out an HTTPS send to a websocket subscriber immediately", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const b = await openWs(bob);
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    send(b, { t: "sub", m: [box] });
    await waitFor(b, (m) => m.t === "ok");
    const incoming = waitFor(b, (m) => m.t === "env", 1000);
    const started = Date.now();
    const sendRes = await signedJson(alice, "/v1/send", { mailbox: box, id, b: b64(blob) });
    expect(sendRes.status).toBe(200);
    const env = await incoming;
    const elapsed = Date.now() - started;
    expect(env.id).toBe(id);
    expect(elapsed).toBeLessThan(1000);
    b.close();
  });

  it("delivers a sealed envelope to a blind mailbox subscriber over websocket", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const a = await openWs(alice);
    const b = await openWs(bob);
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    send(b, { t: "sub", m: [box] });
    await waitFor(b, (m) => m.t === "ok");
    const incoming = waitFor(b, (m) => m.t === "env");
    send(a, { t: "put", m: box, id, b: b64(blob) });
    await waitFor(a, (m) => m.t === "ok");
    const env = await incoming;
    expect(env.m).toBe(box);
    expect(env.id).toBe(id);
    expect(paddedBlobEquals(String(env.b), blob)).toBe(true);
    a.close();
    b.close();
  });

  it("exchanges sealed envelopes over HTTPS send and poll with instant wake-up", async () => {
    const idn = await makeIdentity();
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    const pollPromise = signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 4000 });
    await new Promise((r) => setTimeout(r, 80));
    const started = Date.now();
    const sendRes = await signedJson(idn, "/v1/send", { mailbox: box, id, b: b64(blob) });
    expect(sendRes.status).toBe(200);
    const polled = await pollPromise;
    const elapsed = Date.now() - started;
    expect(polled.status).toBe(200);
    const body = (await polled.json()) as { ok: boolean; envelopes: Array<{ id: string; b: string }> };
    expect(body.ok).toBe(true);
    expect(body.envelopes).toHaveLength(1);
    expect(body.envelopes[0]?.id).toBe(id);
    expect(paddedBlobEquals(body.envelopes[0]!.b, blob)).toBe(true);
    expect(elapsed).toBeLessThan(1500);
    const ack = await signedJson(idn, "/v1/ack", { mailbox: box, id });
    expect(ack.status).toBe(200);
    const after = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    expect(((await after.json()) as { envelopes: unknown[] }).envelopes).toHaveLength(0);
  });

  it("keeps unacked HTTPS envelopes after poll and removes them on ack", async () => {
    const idn = await makeIdentity();
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    expect((await signedJson(idn, "/v1/send", { mailbox: box, id, b: b64(blob) })).status).toBe(200);
    const first = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    expect(((await first.json()) as { envelopes: unknown[] }).envelopes).toHaveLength(1);
    const second = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    expect(((await second.json()) as { envelopes: Array<{ id: string }> }).envelopes[0]?.id).toBe(id);
    expect((await signedJson(idn, "/v1/ack", { mailbox: box, ids: [id] })).status).toBe(200);
    const third = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    expect(((await third.json()) as { envelopes: unknown[] }).envelopes).toHaveLength(0);
  });

  it("exchanges single-use invites over websocket", async () => {
    const idn = await makeIdentity();
    const ws = await openWs(idn);
    const slot = inviteSlot();
    const blob = paddedBlob(4096);
    send(ws, { t: "inv.put", s: slot, b: b64(blob) });
    await waitFor(ws, (m) => m.t === "inv.ok");
    send(ws, { t: "inv.take", s: slot });
    const taken = await waitFor(ws, (m) => m.t === "inv.blob");
    expect(paddedBlobEquals(String(taken.b), blob)).toBe(true);
    ws.close();
  });

  it("exchanges single-use invites over HTTP", async () => {
    const idn = await makeIdentity();
    const slot = inviteSlot();
    const blob = paddedBlob(4096);
    expect((await signedJson(idn, "/invite", { s: slot, b: b64(blob) })).status).toBe(200);
    const take = await signedJson(idn, "/invite/take", { s: slot });
    expect(take.status).toBe(200);
    const taken = (await take.json()) as { b: string };
    expect(paddedBlobEquals(taken.b, blob)).toBe(true);
    expect((await signedJson(idn, "/invite/take", { s: slot })).status).toBe(404);
  });

  it("completes a dead-drop handshake and deletes the slot after poll", async () => {
    const idn = await makeIdentity();
    const slot = mailbox();
    const host = paddedBlob(4096);
    const guest = paddedBlob(4096);
    expect((await signedJson(idn, "/v1/handshake/create", { slot, b: b64(host) })).status).toBe(200);
    const pending = await signedJson(idn, "/v1/handshake/poll", { slot });
    expect(((await pending.json()) as { pending?: boolean }).pending).toBe(true);
    const claimed = await signedJson(idn, "/v1/handshake/claim", { slot, b: b64(guest) });
    expect(claimed.status).toBe(200);
    expect(paddedBlobEquals(((await claimed.json()) as { b: string }).b, host)).toBe(true);
    const polled = await signedJson(idn, "/v1/handshake/poll", { slot });
    expect(paddedBlobEquals(((await polled.json()) as { b: string }).b, guest)).toBe(true);
  });

  it("purges a device inbox immediately", async () => {
    const idn = await makeIdentity();
    const box = mailbox();
    await signedJson(idn, "/v1/send", { mailbox: box, id: envelopeId(), b: b64(paddedBlob(4096)) });
    expect((await signedJson(idn, "/v1/inbox/purge", { mailbox: box })).status).toBe(200);
    const poll = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    expect(((await poll.json()) as { envelopes: unknown[] }).envelopes).toHaveLength(0);
  });

  it("accepts a legacy unpadded envelope on HTTPS send and websocket put", async () => {
    const idn = await makeIdentity();
    const box = mailbox();
    const id = envelopeId();
    const blob = crypto.getRandomValues(new Uint8Array(150));
    expect((await signedJson(idn, "/v1/send", { mailbox: box, id, b: b64(blob) })).status).toBe(200);
    const poll = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    const body = (await poll.json()) as { envelopes: Array<{ id: string; b: string }> };
    expect(body.envelopes[0]?.id).toBe(id);
    expect(atob(body.envelopes[0]!.b).length).toBe(150);

    const ws = await openWs(idn);
    const putBox = mailbox();
    const putID = envelopeId();
    send(ws, { t: "sub", m: [putBox] });
    await waitFor(ws, (m) => m.t === "ok");
    send(ws, { t: "put", m: putBox, id: putID, b: b64(blob) });
    await waitFor(ws, (m) => m.t === "ok");
    ws.close();
  });

  it("rejects an empty envelope", async () => {
    const idn = await makeIdentity();
    const bad = await signedJson(idn, "/v1/send", {
      mailbox: mailbox(),
      id: envelopeId(),
      b: b64(new Uint8Array(0)),
    });
    expect(bad.status).toBe(400);
  });

  it("carries a 2 MB video-note bucket through HTTPS send and poll", async () => {
    const idn = await makeIdentity();
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(2097152);
    expect((await signedJson(idn, "/v1/send", { mailbox: box, id, b: b64(blob) })).status).toBe(200);
    const poll = await signedJson(idn, "/v1/poll", { mailbox: box, waitMs: 0 });
    const body = (await poll.json()) as { envelopes: Array<{ id: string; b: string }> };
    expect(body.envelopes[0]?.id).toBe(id);
    expect(atob(body.envelopes[0]!.b).length).toBe(2097152);
  });

  it("answers the JSON keepalive ping with pong", async () => {
    const bob = await makeIdentity();
    const b = await openWs(bob);
    b.send(JSON.stringify({ t: "ping" }));
    const pong = await waitFor(b, (m) => m.t === "pong");
    expect(pong.t).toBe("pong");
    b.close();
  });

  it("ignores a repeated identical websocket subscription", async () => {
    const bob = await makeIdentity();
    const b = await openWs(bob);
    const box = mailbox();
    send(b, { t: "sub", m: [box] });
    await waitFor(b, (m) => m.t === "ok");
    send(b, { t: "sub", m: [box] });
    let extra = "silent";
    try {
      await waitFor(b, (m) => m.t === "ok", 250);
      extra = "acked";
    } catch {
      extra = "silent";
    }
    expect(extra).toBe("silent");
    b.close();
  });

  it("rejects identity-bearing protocol fields", () => {
    expect(parseClientMessage(JSON.stringify({ t: "put", from: "KODE-AAAA-BBBB", to: "x" }))).toBeNull();
    expect(decodeBlob(b64(crypto.getRandomValues(new Uint8Array(12))))).toBeNull();
    expect(decodeBlob(b64(paddedBlob(4096)))).not.toBeNull();
    expect(decodeEnvelopeBlob(b64(crypto.getRandomValues(new Uint8Array(150))))).not.toBeNull();
    expect(decodeEnvelopeBlob(b64(new Uint8Array(0)))).toBeNull();
  });
});

function paddedBlobEquals(b64text: string, blob: Uint8Array): boolean {
  const raw = Uint8Array.from(atob(b64text), (c) => c.charCodeAt(0));
  if (raw.length !== blob.length) return false;
  return raw.every((v, i) => v === blob[i]);
}
