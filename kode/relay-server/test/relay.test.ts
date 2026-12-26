import { describe, it, before, after } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readdirSync, rmSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { randomBytes } from "node:crypto";
import {
  b64,
  closeAll,
  connect,
  deriveMailbox,
  envelopeId,
  inviteSlot,
  mailbox,
  paddedBlob,
  send,
  startRelay,
  waitFor,
} from "./helpers.js";
import { containsForbiddenTrace } from "../src/log.js";
import { INVITE_TTL_MS, MAX_ENVELOPE_TTL_MS } from "../src/constants.js";
import { decodeBlob, parseClientMessage } from "../src/protocol.js";

describe("KODE relay", () => {
  it("delivers a sealed envelope to a blind mailbox subscriber", async () => {
    const { relay, port } = await startRelay();
    const a = await connect(port);
    const b = await connect(port);
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);

    send(b, { t: "sub", m: [box] });
    await waitFor(b, (m) => m.t === "ok");

    const incoming = waitFor(b, (m) => m.t === "env");
    send(a, { t: "put", m: box, id, b: b64(blob) });
    await waitFor(a, (m) => m.t === "ok");
    const env = await incoming;

    assert.equal(env.m, box);
    assert.equal(env.id, id);
    assert.equal(Buffer.from(String(env.b), "base64").length, 4096);
    assert.deepEqual(Buffer.from(String(env.b), "base64"), blob);

    await closeAll(relay, [a, b]);
  });

  it("purges the envelope from RAM immediately on ACK", async () => {
    const { relay, port } = await startRelay();
    const a = await connect(port);
    const box = mailbox();
    const id = envelopeId();

    send(a, { t: "put", m: box, id, b: b64(paddedBlob(4096)) });
    await waitFor(a, (m) => m.t === "ok");
    assert.equal(relay.store.stats().envelopes, 1);

    send(a, { t: "ack", m: box, id });
    await waitFor(a, (m) => m.t === "ok");
    assert.equal(relay.store.stats().envelopes, 0);
    assert.equal(relay.store.list(box).length, 0);

    await closeAll(relay, [a]);
  });

  it("hard-expires undelivered envelopes at 24 hours", async () => {
    const { relay, port, clock } = await startRelay();
    const a = await connect(port);
    const box = mailbox();
    send(a, { t: "put", m: box, id: envelopeId(), b: b64(paddedBlob(16384)) });
    await waitFor(a, (m) => m.t === "ok");
    assert.equal(relay.store.stats().envelopes, 1);

    clock.advance(MAX_ENVELOPE_TTL_MS - 1);
    relay.store.sweep();
    assert.equal(relay.store.stats().envelopes, 1);

    clock.advance(2);
    relay.store.sweep();
    assert.equal(relay.store.stats().envelopes, 0);

    await closeAll(relay, [a]);
  });

  it("exchanges a single-use invite blob and rejects a second take", async () => {
    const { relay, port } = await startRelay();
    const a = await connect(port);
    const b = await connect(port);
    const slot = inviteSlot();
    const blob = paddedBlob(4096);

    send(a, { t: "inv.put", s: slot, b: b64(blob) });
    await waitFor(a, (m) => m.t === "inv.ok");

    send(b, { t: "inv.take", s: slot });
    const taken = await waitFor(b, (m) => m.t === "inv.blob" || m.t === "err");
    assert.equal(taken.t, "inv.blob");
    assert.deepEqual(Buffer.from(String(taken.b), "base64"), blob);

    send(a, { t: "inv.take", s: slot });
    const second = await waitFor(a, (m) => m.t === "inv.blob" || m.t === "err");
    assert.equal(second.t, "err");
    assert.equal(second.c, "invite_missing");
    assert.equal(relay.store.stats().invites, 0);

    await closeAll(relay, [a, b]);
  });

  it("expires unused invite codes after 10 minutes", async () => {
    const { relay, port, clock } = await startRelay();
    const a = await connect(port);
    const slot = inviteSlot();
    send(a, { t: "inv.put", s: slot, b: b64(paddedBlob(4096)) });
    await waitFor(a, (m) => m.t === "inv.ok");

    clock.advance(INVITE_TTL_MS + 1);
    send(a, { t: "inv.take", s: slot });
    const miss = await waitFor(a, (m) => m.t === "inv.blob" || m.t === "err");
    assert.equal(miss.t, "err");
    assert.equal(relay.store.stats().invites, 0);

    await closeAll(relay, [a]);
  });

  it("never writes envelopes or invites to disk", async () => {
    const dir = mkdtempSync(join(tmpdir(), "kode-relay-"));
    const before = snapshot(dir);
    const cwd = process.cwd();
    process.chdir(dir);
    try {
      const { relay, port } = await startRelay();
      const a = await connect(port);
      send(a, {
        t: "put",
        m: mailbox(),
        id: envelopeId(),
        b: b64(paddedBlob(65536)),
      });
      await waitFor(a, (m) => m.t === "ok");
      send(a, { t: "inv.put", s: inviteSlot(), b: b64(paddedBlob(4096)) });
      await waitFor(a, (m) => m.t === "inv.ok");
      assert.equal(relay.store.diskWrites, 0);
      assert.equal(relay.store.stats().envelopes, 1);
      await closeAll(relay, [a]);
      const after = snapshot(dir);
      assert.deepEqual(after, before);
    } finally {
      process.chdir(cwd);
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it("routes only by opaque mailbox tokens and never stores identities", async () => {
    const { relay, port } = await startRelay();
    const alice = await connect(port);
    const bob = await connect(port);
    const shared = randomBytes(32);
    const epoch = 42;
    const a2b = deriveMailbox(shared, epoch, "a2b");
    const b2a = deriveMailbox(shared, epoch, "b2a");
    const nextEpoch = deriveMailbox(shared, epoch + 1, "a2b");

    send(bob, { t: "sub", m: [a2b] });
    await waitFor(bob, (m) => m.t === "ok");

    const blob = paddedBlob(4096);
    const incoming = waitFor(bob, (m) => m.t === "env");
    send(alice, { t: "put", m: a2b, id: envelopeId(), b: b64(blob) });
    const env = await incoming;
    assert.equal(env.m, a2b);

    const keys = relay.store.inspectKeys();
    const serialized = JSON.stringify(keys) + JSON.stringify(relay.store.stats());
    assert.equal(serialized.includes("alice"), false);
    assert.equal(serialized.includes("bob"), false);
    assert.equal(serialized.includes("KODE-"), false);
    assert.ok(keys.mailboxes.every((k) => /^[0-9a-f]{64}$/.test(k)));
    assert.notEqual(a2b, b2a);
    assert.notEqual(a2b, nextEpoch);

    // A subscriber of the reverse / next-epoch mailbox must not receive this blob.
    const eve = await connect(port);
    send(eve, { t: "sub", m: [b2a, nextEpoch] });
    await waitFor(eve, (m) => m.t === "ok");
    let leaked = false;
    eve.on("message", (data) => {
      const msg = JSON.parse(data.toString()) as { t: string };
      if (msg.t === "env") leaked = true;
    });
    send(alice, {
      t: "put",
      m: a2b,
      id: envelopeId(),
      b: b64(paddedBlob(4096)),
    });
    await waitFor(alice, (m) => m.t === "ok");
    await new Promise((r) => setTimeout(r, 80));
    assert.equal(leaked, false);

    await closeAll(relay, [alice, bob, eve]);
  });

  it("rejects envelopes that are not padded to a fixed bucket", async () => {
    const { relay, port } = await startRelay();
    const a = await connect(port);
    send(a, {
      t: "put",
      m: mailbox(),
      id: envelopeId(),
      b: b64(randomBytes(100)),
    });
    const err = await waitFor(a, (m) => m.t === "err" || m.t === "ok");
    assert.equal(err.t, "err");
    assert.equal(err.c, "bad_bucket");
    assert.equal(relay.store.stats().envelopes, 0);

    send(a, {
      t: "put",
      m: mailbox(),
      id: envelopeId(),
      b: b64(paddedBlob(4096)),
    });
    await waitFor(a, (m) => m.t === "ok");
    assert.equal(relay.store.stats().envelopes, 1);

    await closeAll(relay, [a]);
  });

  it("accepts cover-traffic dummy blobs that are indistinguishable in size", async () => {
    const { relay, port } = await startRelay();
    const a = await connect(port);
    const b = await connect(port);
    const box = mailbox();
    send(b, { t: "sub", m: [box] });
    await waitFor(b, (m) => m.t === "ok");

    const real = paddedBlob(16384);
    const dummy = paddedBlob(16384);
    const first = waitFor(b, (m) => m.t === "env");
    send(a, { t: "put", m: box, id: envelopeId(), b: b64(real) });
    const env1 = await first;
    const second = waitFor(b, (m) => m.t === "env");
    send(a, { t: "put", m: box, id: envelopeId(), b: b64(dummy) });
    const env2 = await second;

    assert.equal(Buffer.from(String(env1.b), "base64").length, 16384);
    assert.equal(Buffer.from(String(env2.b), "base64").length, 16384);
    assert.equal(
      Buffer.from(String(env1.b), "base64").length,
      Buffer.from(String(env2.b), "base64").length,
    );

    await closeAll(relay, [a, b]);
  });

  it("never logs client IPs, user agents, or request headers", async () => {
    const { relay, port, log } = await startRelay();
    const a = await connect(port);
    send(a, { t: "ping" });
    await waitFor(a, (m) => m.t === "pong");
    send(a, {
      t: "put",
      m: mailbox(),
      id: envelopeId(),
      b: b64(paddedBlob(4096)),
    });
    await waitFor(a, (m) => m.t === "ok");

    const dump = log.snapshot().join("\n");
    assert.equal(containsForbiddenTrace(dump), false);
    assert.equal(dump.includes("127.0.0.1"), false);
    assert.equal(dump.toLowerCase().includes("user-agent"), false);
    assert.equal(dump.toLowerCase().includes("x-forwarded-for"), false);
    assert.equal(/\b\d{1,3}(?:\.\d{1,3}){3}\b/.test(dump), false);

    await closeAll(relay, [a]);
  });

  it("serves a zero-log status page and health endpoint", async () => {
    const { relay, port, log } = await startRelay();
    const home = await fetch(`http://127.0.0.1:${port}/`);
    const health = await fetch(`http://127.0.0.1:${port}/health`);
    assert.equal(home.status, 200);
    assert.match(await home.text(), /KODE/);
    assert.equal(health.status, 200);
    assert.deepEqual(await health.json(), { ok: true });
    const dump = log.snapshot().join("\n");
    assert.equal(dump.includes("127.0.0.1"), false);
    await closeAll(relay, []);
  });

  it("exchanges single-use invites over HTTP without logging slots", async () => {
    const { relay, port, log } = await startRelay();
    const slot = inviteSlot();
    const blob = paddedBlob(4096);
    const put = await fetch(`http://127.0.0.1:${port}/invite`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ s: slot, b: b64(blob) }),
    });
    assert.equal(put.status, 200);
    const take = await fetch(`http://127.0.0.1:${port}/invite/take`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ s: slot }),
    });
    assert.equal(take.status, 200);
    const taken = (await take.json()) as { b: string };
    assert.deepEqual(Buffer.from(taken.b, "base64"), blob);
    const again = await fetch(`http://127.0.0.1:${port}/invite/take`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ s: slot }),
    });
    assert.equal(again.status, 404);
    const dump = log.snapshot().join("\n");
    assert.equal(dump.includes(slot), false);
    await closeAll(relay, []);
  });

  it("exchanges sealed envelopes over HTTPS send and poll with instant wake-up", async () => {
    const { relay, port } = await startRelay();
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);

    const pollPromise = fetch(`http://127.0.0.1:${port}/v1/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, waitMs: 4000 }),
    });
    await new Promise((r) => setTimeout(r, 80));
    const started = Date.now();
    const send = await fetch(`http://127.0.0.1:${port}/v1/send`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, id, b: b64(blob) }),
    });
    assert.equal(send.status, 200);
    const polled = await pollPromise;
    const elapsed = Date.now() - started;
    assert.equal(polled.status, 200);
    const body = (await polled.json()) as {
      ok: boolean;
      envelopes: Array<{ id: string; b: string }>;
    };
    assert.equal(body.ok, true);
    assert.equal(body.envelopes.length, 1);
    assert.equal(body.envelopes[0]?.id, id);
    assert.deepEqual(Buffer.from(body.envelopes[0]!.b, "base64"), blob);
    assert.ok(elapsed < 1500, `poll woke too slowly: ${elapsed}ms`);
    assert.equal(relay.store.stats().envelopes, 1);
    const ack = await fetch(`http://127.0.0.1:${port}/v1/ack`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, id }),
    });
    assert.equal(ack.status, 200);
    assert.equal(relay.store.stats().envelopes, 0);
    await closeAll(relay, []);
  });

  it("keeps unacked HTTPS envelopes after poll and removes them on ack", async () => {
    const { relay, port } = await startRelay();
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(4096);
    const send = await fetch(`http://127.0.0.1:${port}/v1/send`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, id, b: b64(blob) }),
    });
    assert.equal(send.status, 200);

    const first = await fetch(`http://127.0.0.1:${port}/v1/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, waitMs: 0 }),
    });
    const firstBody = (await first.json()) as { envelopes: Array<{ id: string }> };
    assert.equal(firstBody.envelopes.length, 1);
    assert.equal(relay.store.stats().envelopes, 1);

    // Simulate a dropped poll response: the envelope must still be queued.
    const second = await fetch(`http://127.0.0.1:${port}/v1/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, waitMs: 0 }),
    });
    const secondBody = (await second.json()) as { envelopes: Array<{ id: string }> };
    assert.equal(secondBody.envelopes[0]?.id, id);
    assert.equal(relay.store.list(box).length, 1);

    const ack = await fetch(`http://127.0.0.1:${port}/v1/ack`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, ids: [id] }),
    });
    assert.equal(ack.status, 200);
    assert.equal(relay.store.stats().envelopes, 0);
    const third = await fetch(`http://127.0.0.1:${port}/v1/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, waitMs: 0 }),
    });
    const thirdBody = (await third.json()) as { envelopes: unknown[] };
    assert.equal(thirdBody.envelopes.length, 0);
    await closeAll(relay, []);
  });

  it("carries call-signal sized sealed blobs over HTTPS poll", async () => {
    const { relay, port } = await startRelay();
    const box = mailbox();
    const blob = paddedBlob(16384);
    const send = await fetch(`http://127.0.0.1:${port}/v1/send`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        envelopes: [{ mailbox: box, id: envelopeId(), b: b64(blob) }],
      }),
    });
    assert.equal(send.status, 200);
    const poll = await fetch(`http://127.0.0.1:${port}/v1/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, waitMs: 0 }),
    });
    const body = (await poll.json()) as { envelopes: Array<{ b: string }> };
    assert.equal(body.envelopes.length, 1);
    assert.equal(Buffer.from(body.envelopes[0]!.b, "base64").length, 16384);
    await closeAll(relay, []);
  });

  it("completes a 10-minute dead-drop handshake and deletes the slot after poll", async () => {
    const { relay, port, clock } = await startRelay();
    const slot = mailbox();
    const host = paddedBlob(4096);
    const guest = paddedBlob(4096);
    const created = await fetch(`http://127.0.0.1:${port}/v1/handshake/create`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ slot, b: b64(host) }),
    });
    assert.equal(created.status, 200);
    const pending = await fetch(`http://127.0.0.1:${port}/v1/handshake/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ slot }),
    });
    assert.equal(((await pending.json()) as { pending?: boolean }).pending, true);
    const claimed = await fetch(`http://127.0.0.1:${port}/v1/handshake/claim`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ slot, b: b64(guest) }),
    });
    assert.equal(claimed.status, 200);
    const claimedBody = (await claimed.json()) as { b: string };
    assert.deepEqual(Buffer.from(claimedBody.b, "base64"), host);
    const polled = await fetch(`http://127.0.0.1:${port}/v1/handshake/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ slot }),
    });
    const polledBody = (await polled.json()) as { b: string };
    assert.deepEqual(Buffer.from(polledBody.b, "base64"), guest);
    assert.equal(relay.store.handshakeCount(), 0);

    const slot2 = mailbox();
    await fetch(`http://127.0.0.1:${port}/v1/handshake/create`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ slot: slot2, b: b64(host) }),
    });
    clock.advance(10 * 60 * 1000 + 1);
    const expired = await fetch(`http://127.0.0.1:${port}/v1/handshake/claim`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ slot: slot2, b: b64(guest) }),
    });
    assert.equal(expired.status, 404);
    await closeAll(relay, []);
  });

  it("purges a device inbox immediately", async () => {
    const { relay, port } = await startRelay();
    const box = mailbox();
    await fetch(`http://127.0.0.1:${port}/v1/send`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, id: envelopeId(), b: b64(paddedBlob(4096)) }),
    });
    assert.equal(relay.store.stats().envelopes, 1);
    const purged = await fetch(`http://127.0.0.1:${port}/v1/inbox/purge`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box }),
    });
    assert.equal(purged.status, 200);
    assert.equal(relay.store.stats().envelopes, 0);
    await closeAll(relay, []);
  });

  it("carries a 2 MB video-note bucket through HTTPS send and poll", async () => {
    const { relay, port } = await startRelay();
    const box = mailbox();
    const id = envelopeId();
    const blob = paddedBlob(2097152);
    const send = await fetch(`http://127.0.0.1:${port}/v1/send`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, id, b: b64(blob) }),
    });
    assert.equal(send.status, 200);
    const poll = await fetch(`http://127.0.0.1:${port}/v1/poll`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mailbox: box, waitMs: 0 }),
    });
    assert.equal(poll.status, 200);
    const body = (await poll.json()) as {
      envelopes: Array<{ id: string; b: string }>;
    };
    assert.equal(body.envelopes.length, 1);
    assert.equal(body.envelopes[0]?.id, id);
    assert.equal(Buffer.from(String(body.envelopes[0]?.b), "base64").length, 2097152);
    await closeAll(relay, []);
  });

  it("rejects identity-bearing protocol fields", () => {
    assert.equal(
      parseClientMessage(
        JSON.stringify({ t: "put", from: "KODE-AAAA-BBBB", to: "x" }),
      ),
      null,
    );
    assert.equal(decodeBlob(b64(randomBytes(12))), null);
    assert.ok(decodeBlob(b64(paddedBlob(4096))));
  });
});

function snapshot(dir: string): string[] {
  const out: string[] = [];
  const walk = (p: string) => {
    for (const name of readdirSync(p)) {
      const full = join(p, name);
      const st = statSync(full);
      if (st.isDirectory()) walk(full);
      else out.push(`${full}:${st.size}:${st.mtimeMs}`);
    }
  };
  walk(dir);
  return out.sort();
}
