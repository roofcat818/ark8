import { fetchMock } from "cloudflare:test";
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

beforeAll(() => {
  fetchMock.activate();
});

afterAll(() => {
  fetchMock.deactivate();
});

afterEach(() => {
  fetchMock.assertNoPendingInterceptors();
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
  it("caps a room at 8 participants and 4 cameras including screen share", () => {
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
    expect(roster.setCamera("id-4", false, true)).toEqual({ ok: false, c: "camera_limit" });
    expect(roster.cameraCount()).toBe(4);
    roster.leave("id-0");
    expect(roster.setCamera("id-4", false, true).ok).toBe(true);
    expect(roster.snapshot().participants).toHaveLength(VOICE_PARTICIPANTS_MAX - 1);
  });
});
