import { describe, expect, it } from "vitest";
import { b64, makeIdentity, openWs, send, signedFetch, waitFor } from "./helpers";

describe("KODE worker calls", () => {
  it("exchanges encrypted call audio over HTTP POST/GET with instant wake", async () => {
    const idn = await makeIdentity();
    const room = "c".repeat(32);
    const left = "peerleft01";
    const right = "peerright";
    const frame = crypto.getRandomValues(new Uint8Array(48));
    const waiting = signedFetch(idn, `/v1/call-audio?room=${room}&peer=${right}&after=-1&wait=10000`);
    await new Promise((resolve) => setTimeout(resolve, 20));
    const posted = await signedFetch(idn, `/v1/call-audio?room=${room}&sender=${left}&seq=1`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: frame,
    });
    expect(posted.status).toBe(204);
    const polled = await waiting;
    expect(polled.status).toBe(200);
    const body = (await polled.json()) as { frames: Array<{ seq: number; dataBase64: string; kind: string }> };
    expect(body.frames).toHaveLength(1);
    expect(body.frames[0]?.seq).toBe(1);
    expect(body.frames[0]?.kind).toBe("audio");

    const hangup = await signedFetch(idn, `/v1/call-audio?room=${room}&sender=${left}&seq=2&kind=hangup`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: new TextEncoder().encode("hangup"),
    });
    expect(hangup.status).toBe(204);
    const control = await signedFetch(idn, `/v1/call-audio?room=${room}&peer=${right}&after=1&wait=200`);
    expect(((await control.json()) as { frames: Array<{ kind: string }> }).frames[0]?.kind).toBe("hangup");

    const videoOff = await signedFetch(idn, `/v1/call-audio?room=${room}&sender=${left}&seq=3&kind=video_off`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: new TextEncoder().encode("video_off"),
    });
    expect(videoOff.status).toBe(204);
    const videoOffPoll = await signedFetch(idn, `/v1/call-audio?room=${room}&peer=${right}&after=2&wait=200`);
    expect(((await videoOffPoll.json()) as { frames: Array<{ kind: string }> }).frames[0]?.kind).toBe("video_off");
  });

  it("relays opaque WebRTC signaling blobs without inspecting SDP", async () => {
    const idn = await makeIdentity();
    const room = "d".repeat(32);
    const left = "peerleft01";
    const right = "peerright";
    const opaque = new TextEncoder().encode("sealed-offer-not-plaintext-sdp");
    const waiting = signedFetch(idn, `/v1/call-signal?room=${room}&peer=${right}&after=-1&wait=10000`);
    await new Promise((resolve) => setTimeout(resolve, 20));
    const posted = await signedFetch(idn, `/v1/call-signal?room=${room}&sender=${left}&seq=1`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: opaque,
    });
    expect(posted.status).toBe(204);
    const polled = await waiting;
    const body = (await polled.json()) as { frames: Array<{ seq: number; dataBase64: string }> };
    expect(body.frames).toHaveLength(1);
    expect(JSON.stringify(body).includes("v=0")).toBe(false);
    const selfPoll = await signedFetch(idn, `/v1/call-signal?room=${room}&peer=${left}&after=-1&wait=50`);
    expect(((await selfPoll.json()) as { frames: unknown[] }).frames).toHaveLength(0);
    const bad = await signedFetch(idn, `/v1/call-signal?room=short&sender=${left}&seq=2`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: opaque,
    });
    expect(bad.status).toBe(400);
  });

  it("pushes call media and signaling over websocket", async () => {
    const leftId = await makeIdentity();
    const rightId = await makeIdentity();
    const left = await openWs(leftId);
    const right = await openWs(rightId);
    const room = "e".repeat(32);
    send(left, { t: "call.sub", room, peer: "peerleft01" });
    await waitFor(left, (m) => m.t === "ok");
    send(right, { t: "call.sub", room, peer: "peerright" });
    await waitFor(right, (m) => m.t === "ok");
    const audio = waitFor(right, (m) => m.t === "call.audio");
    send(left, { t: "call.audio", room, seq: 1, kind: "audio", b: b64(crypto.getRandomValues(new Uint8Array(16))) });
    const frame = await audio;
    expect(frame.seq).toBe(1);
    const signal = waitFor(right, (m) => m.t === "call.signal");
    send(left, { t: "call.signal", room, seq: 1, b: b64(new TextEncoder().encode("sealed")) });
    expect((await signal).seq).toBe(1);
    left.close();
    right.close();
  });

  it("queues call-signal while the callee is unsubscribed and delivers on poll or later subscribe", async () => {
    const idn = await makeIdentity();
    const room = "f".repeat(32);
    const left = "peerleft01";
    const right = "peerright";
    const opaque = new TextEncoder().encode("sealed-answer-before-subscribe");
    const posted = await signedFetch(idn, `/v1/call-signal?room=${room}&sender=${left}&seq=7`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: opaque,
    });
    expect(posted.status).toBe(204);

    const polled = await signedFetch(idn, `/v1/call-signal?room=${room}&peer=${right}&after=-1&wait=200`);
    const body = (await polled.json()) as { frames: Array<{ seq: number; dataBase64: string }> };
    expect(body.frames).toHaveLength(1);
    expect(body.frames[0]?.seq).toBe(7);

    const rightId = await makeIdentity();
    const rightWs = await openWs(rightId);
    const replay = waitFor(rightWs, (m) => m.t === "call.signal");
    send(rightWs, { t: "call.sub", room, peer: right });
    const frame = await replay;
    expect(frame.seq).toBe(7);
    rightWs.close();
  });

  it("keeps call-signal available to HTTPS poll when the recipient websocket is down", async () => {
    const sender = await makeIdentity();
    const room = "g".repeat(32);
    const left = "peerleft01";
    const right = "peerright";
    const posted = await signedFetch(sender, `/v1/call-signal?room=${room}&sender=${left}&seq=3`, {
      method: "POST",
      headers: { "content-type": "application/octet-stream" },
      body: new TextEncoder().encode("queued-while-ws-down"),
    });
    expect(posted.status).toBe(204);
    const polled = await signedFetch(sender, `/v1/call-signal?room=${room}&peer=${right}&after=-1&wait=300`);
    expect(((await polled.json()) as { frames: unknown[] }).frames).toHaveLength(1);
  });
});
