import { afterAll, afterEach, beforeAll, describe, expect, it } from "vitest";
import {
  ALAN_MEMBERS_MAX,
  GROUP_MEMBERS_MAX,
  ROOMS_PER_ALAN_MAX,
  SIMULTANEOUS_CAMERAS_MAX,
  VOICE_PARTICIPANTS_MAX,
} from "../src/constants";
import { CallRosterState } from "../src/roster";
import { sfuConfigured, sfuRequest } from "../src/sfu";
import type { Env } from "../src/env";
import { makeIdentity, signedJson } from "./helpers";

const ROOM = "kodeRoomToken_16xx";

// `fetchMock` from "cloudflare:test" was removed in the Vitest 4+ Workers integration,
// so outbound Cloudflare SFU calls are stubbed on `globalThis.fetch` instead.
const realFetch = globalThis.fetch;
const pending: Array<{ method: string; url: string; status: number; body: string }> = [];

function mockSfuReply(method: string, path: string, status: number, body: string): void {
  pending.push({
    method,
    url: `https://rtc.live.cloudflare.com${path}`,
    status,
    body,
  });
}

beforeAll(() => {
  globalThis.fetch = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = (init?.method ?? (input instanceof Request ? input.method : "GET")).toUpperCase();
    const next = pending.shift();
    if (!next) throw new Error(`Unexpected outbound fetch: ${method} ${url}`);
    if (next.method !== method || next.url !== url) {
      throw new Error(`Unexpected outbound fetch: ${method} ${url}; expected ${next.method} ${next.url}`);
    }
    return new Response(next.body, { status: next.status, headers: { "content-type": "application/json" } });
  }) as typeof fetch;
});

afterAll(() => {
  globalThis.fetch = realFetch;
});

afterEach(() => {
  const leftover = pending.splice(0);
  expect(leftover, "mocked SFU replies that were never requested").toEqual([]);
});

describe("SFU proxy", () => {
  it("reports shared limits and missing SFU secrets without calling Cloudflare", async () => {
    const idn = await makeIdentity();
    const status = await signedJson(idn, "/v1/sfu/status", {});
    expect(status.status).toBe(200);
    const body = (await status.json()) as {
      sfu: boolean;
      e2eeRequired: boolean;
      fallback: string;
      limits: Record<string, number>;
    };
    expect(body.e2eeRequired).toBe(true);
    expect(body.fallback).toBe("p2p");
    expect(body.limits.voiceParticipantsMax).toBe(VOICE_PARTICIPANTS_MAX);
    expect(body.limits.simultaneousCamerasMax).toBe(SIMULTANEOUS_CAMERAS_MAX);
    expect(body.limits.groupMembersMax).toBe(GROUP_MEMBERS_MAX);
    expect(body.limits.roomsPerAlanMax).toBe(ROOMS_PER_ALAN_MAX);
    expect(body.limits.alanMembersMax).toBe(ALAN_MEMBERS_MAX);

    const joinRoom = "kodeJoinRoom_16xx";
    const join = await signedJson(idn, "/v1/sfu/join", { room: joinRoom });
    if (!body.sfu) {
      expect(join.status).toBe(200);
      const joined = (await join.json()) as { ok: boolean; sessionId: string; fallback: string };
      expect(joined.ok).toBe(true);
      expect(joined.sessionId.length).toBeGreaterThan(8);
      expect(joined.fallback).toBe("frames");
      const summary = await signedJson(idn, "/v1/sfu/summary", { room: joinRoom });
      const occupancy = (await summary.json()) as { summary: { count: number } };
      expect(occupancy.summary.count).toBe(1);
      const left = await signedJson(idn, "/v1/sfu/leave", { room: joinRoom, sessionId: joined.sessionId });
      expect(left.status).toBe(200);
    }
  });

  it("rejects unsigned SFU requests", async () => {
    const { SELF } = await import("cloudflare:test");
    const unsigned = await SELF.fetch("https://kode-relay.test/v1/sfu/join", {
      method: "POST",
      headers: { "content-type": "application/json", "cf-connecting-ip": "198.51.100.20", "cf-ipcountry": "TR", "x-kode-client": "3" },
      body: JSON.stringify({ room: ROOM }),
    });
    expect(unsigned.status).toBe(401);
  });

  it("creates a session through the mocked Cloudflare SFU API", async () => {
    const env = { SFU_APP_ID: "app-1", SFU_APP_TOKEN: "secret-token" } as Env;
    expect(sfuConfigured(env)).toBe(true);
    const calls: Array<{ url: string; auth: string; body: string | undefined }> = [];
    const fakeFetch: typeof fetch = async (input, init) => {
      calls.push({
        url: String(input),
        auth: String((init?.headers as Record<string, string>).Authorization),
        body: init?.body ? String(init.body) : undefined,
      });
      return new Response(JSON.stringify({ sessionId: "sess-1" }), {
        status: 200,
        headers: { "content-type": "application/json" },
      });
    };
    const created = await sfuRequest(env, "POST", "/sessions/new", undefined, fakeFetch);
    expect(created.status).toBe(200);
    expect(created.json.sessionId).toBe("sess-1");
    expect(calls[0]?.url).toBe("https://rtc.live.cloudflare.com/v1/apps/app-1/sessions/new");
    expect(calls[0]?.auth).toBe("Bearer secret-token");
    expect(calls[0]?.body).toBeUndefined();
  });

  it("returns a clear error when SFU secrets are absent", async () => {
    const missing = await sfuRequest({} as Env, "POST", "/sessions/new", undefined, async () => {
      throw new Error("should not fetch");
    });
    expect(missing.status).toBe(503);
    expect(missing.json.c).toBe("sfu_unavailable");
  });
});

describe("roster summary", () => {
  it("returns a lightweight occupancy summary without joining media", async () => {
    const roster = new CallRosterState(ROOM);
    expect(roster.snapshot().participants).toHaveLength(0);
    roster.join("a".repeat(64), "sess-a");
    roster.join("b".repeat(64), "sess-b");
    const snap = roster.snapshot();
    expect(snap.participants).toHaveLength(2);
    expect(snap.cameras).toBe(0);

    const idn = await makeIdentity();
    const summary = await signedJson(idn, "/v1/sfu/summary", { room: ROOM });
    expect(summary.status).toBe(200);
    const body = (await summary.json()) as { summary: { count: number; cameras: number; identities: string[] } };
    expect(body.summary.count).toBe(0);
    expect(body.summary.identities).toEqual([]);
  });
});

describe("call roster limits", () => {
  it("caps a room at 8 participants and 4 cameras, and keeps one screen share available", () => {
    const roster = new CallRosterState(ROOM);
    for (let i = 0; i < VOICE_PARTICIPANTS_MAX; i++) {
      const joined = roster.join(`id-${i}`, `sess-${i}`);
      expect(joined.ok).toBe(true);
    }
    expect(roster.join("id-overflow", "sess-x").ok).toBe(false);
    expect(roster.join("id-overflow", "sess-x")).toEqual({ ok: false, c: "room_full" });

    for (let i = 0; i < SIMULTANEOUS_CAMERAS_MAX; i++) {
      expect(roster.setCamera(`id-${i}`, true, false).ok).toBe(true);
    }
    expect(roster.setCamera("id-4", true, false)).toEqual({ ok: false, c: "camera_limit" });
    expect(roster.setCamera("id-4", false, true).ok).toBe(true);
    expect(roster.setCamera("id-5", false, true)).toEqual({ ok: false, c: "screen_limit" });
    expect(roster.cameraCount()).toBe(4);
    expect(roster.screenShareCount()).toBe(1);
    roster.leave("id-4");
    expect(roster.setCamera("id-5", false, true).ok).toBe(true);
    expect(roster.snapshot().participants).toHaveLength(VOICE_PARTICIPANTS_MAX - 1);
  });
});

describe("SFU push/pull two-peer call flow", () => {
  it("does not advertise tracks in CALL_ROSTER when SFU push fails, and advertises after push succeeds", async () => {
    const { env } = await import("cloudflare:test");
    const { default: worker } = await import("../src/index");
    const { signHeaders } = await import("./helpers");
    const testEnv: Env = {
      ...(env as Env),
      SFU_APP_ID: "app-sim-1",
      SFU_APP_TOKEN: "tok-sim-1",
    };
    const room = "kodeTwoPeerCall_16xx";

    async function callWorker(idn: Awaited<ReturnType<typeof makeIdentity>>, path: string, body: unknown) {
      const { ensureRegistered } = await import("./helpers");
      await ensureRegistered(idn);
      const encoded = new TextEncoder().encode(JSON.stringify(body));
      const buf = encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength) as ArrayBuffer;
      const headers = await signHeaders(idn, "POST", path, buf);
      return worker.fetch(
        new Request(`https://kode-relay.test${path}`, {
          method: "POST",
          headers: {
            ...headers,
            "content-type": "application/json",
            "cf-connecting-ip": idn.ip,
            "cf-ipcountry": "TR",
            "x-kode-client": "3",
          },
          body: encoded,
        }),
        testEnv,
      );
    }

    const alice = await makeIdentity();
    const bob = await makeIdentity();

    // 1. Alice joins
    mockSfuReply("POST", "/v1/apps/app-sim-1/sessions/new", 200, JSON.stringify({ sessionId: "sess-alice" }));
    const aliceJoin = await callWorker(alice, "/v1/sfu/join", { room });
    expect(aliceJoin.status).toBe(200);

    // 2. Alice push fails upstream -> track must NOT appear in roster
    mockSfuReply("POST", "/v1/apps/app-sim-1/sessions/sess-alice/tracks/new", 502, JSON.stringify({ errorCode: "upstream_fail" }));
    const failedPush = await callWorker(alice, "/v1/sfu/push", {
      room,
      sessionId: "sess-alice",
      sessionDescription: { type: "offer", sdp: "v=0\r\na=sendonly\r\n" },
      tracks: [{ mid: "0", trackName: "kode-audio", kind: "audio" }],
    });
    expect(failedPush.status).toBe(502);

    const rosterAfterFail = await callWorker(alice, "/v1/sfu/roster", { room });
    const failBody = (await rosterAfterFail.json()) as { roster: { participants: Array<{ sessionId: string; tracks: unknown[] }> } };
    expect(failBody.roster.participants.find((p) => p.sessionId === "sess-alice")?.tracks).toEqual([]);

    // 3. Alice push succeeds -> track IS advertised in roster
    mockSfuReply("POST", "/v1/apps/app-sim-1/sessions/sess-alice/tracks/new", 200, JSON.stringify({
        sessionDescription: { type: "answer", sdp: "v=0\r\na=recvonly\r\n" },
        tracks: [{ mid: "0", trackName: "kode-audio" }],
      }));
    const okPush = await callWorker(alice, "/v1/sfu/push", {
      room,
      sessionId: "sess-alice",
      sessionDescription: { type: "offer", sdp: "v=0\r\na=sendonly\r\n" },
      tracks: [{ mid: "0", trackName: "kode-audio", kind: "audio" }],
    });
    expect(okPush.status).toBe(200);

    // 4. Bob joins, sees Alice's kode-audio track, pulls it, and renegotiates
    mockSfuReply("POST", "/v1/apps/app-sim-1/sessions/new", 200, JSON.stringify({ sessionId: "sess-bob" }));
    const bobJoin = await callWorker(bob, "/v1/sfu/join", { room });
    expect(bobJoin.status).toBe(200);
    const bobJoinBody = (await bobJoin.json()) as {
      roster: { participants: Array<{ sessionId: string; tracks: Array<{ trackName: string; kind: string }> }> };
    };
    const aliceInRoster = bobJoinBody.roster.participants.find((p) => p.sessionId === "sess-alice");
    expect(aliceInRoster?.tracks).toEqual([{ trackName: "kode-audio", kind: "audio", mid: "0" }]);

    mockSfuReply("POST", "/v1/apps/app-sim-1/sessions/sess-bob/tracks/new", 200, JSON.stringify({
        requiresImmediateRenegotiation: true,
        sessionDescription: { type: "offer", sdp: "v=0\r\na=sendonly\r\n" },
        tracks: [{ sessionId: "sess-alice", trackName: "kode-audio", mid: "1" }],
      }));
    const bobPull = await callWorker(bob, "/v1/sfu/pull", {
      room,
      sessionId: "sess-bob",
      tracks: [{ sessionId: "sess-alice", trackName: "kode-audio" }],
    });
    expect(bobPull.status).toBe(200);

    mockSfuReply("PUT", "/v1/apps/app-sim-1/sessions/sess-bob/renegotiate", 200, JSON.stringify({ ok: true }));
    const bobReneg = await callWorker(bob, "/v1/sfu/renegotiate", {
      room,
      sessionId: "sess-bob",
      sessionDescription: { type: "answer", sdp: "v=0\r\na=recvonly\r\n" },
    });
    expect(bobReneg.status).toBe(200);
  });
});
