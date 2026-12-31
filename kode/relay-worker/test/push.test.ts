import { describe, expect, it, vi } from "vitest";
import {
  PUSH_KINDS,
  alertCopyForKind,
  isIstanbulQuietHours,
  sendAlertPush,
  shouldDeliverPush,
  type PushPrefs,
} from "../src/apns";
import type { Env } from "../src/env";
import { makeIdentity, signedJson } from "./helpers";

const BASE_PREFS: PushPrefs = {
  enabled: true,
  quietHours: false,
  notifyLikes: true,
  notifyMentions: true,
  nudgeEnabled: true,
  blockedSenders: [],
  mutedSenders: {},
  nudgeMutedSenders: [],
  mutedThreads: {},
};

const SENDER = "11".repeat(32);

describe("standard APNs push endpoints", () => {
  it("registers, updates prefs, unregisters, and no-ops notify when APNs secrets are missing", async () => {
    const recipient = await makeIdentity();
    const sender = await makeIdentity();
    const token = "cd".repeat(32);

    const reg = await signedJson(recipient, "/v1/push/register", {
      token,
      prefs: { ...BASE_PREFS, quietHours: true },
    });
    expect(reg.status).toBe(200);
    expect(((await reg.json()) as { ok: boolean }).ok).toBe(true);

    const prefsRes = await signedJson(recipient, "/v1/push/prefs", {
      prefs: { ...BASE_PREFS, notifyLikes: false },
    });
    expect(prefsRes.status).toBe(200);
    expect(((await prefsRes.json()) as { ok: boolean }).ok).toBe(true);

    const recipientHex = await identityHex(recipient.publicKey);
    const notified = await signedJson(sender, "/v1/push/notify", {
      to: [recipientHex],
      kind: "dm",
      eventId: "msg-1",
    });
    expect(notified.status).toBe(200);
    const body = (await notified.json()) as { ok: boolean; sent: number; skipped: number; c?: string };
    expect(body.ok).toBe(true);
    expect(body.sent).toBe(0);
    expect(body.skipped).toBe(1);
    expect(body.c).toBe("apns_unconfigured");

    const unreg = await signedJson(recipient, "/v1/push/register", { token: "" });
    expect(unreg.status).toBe(200);
  });

  it("rejects invalid push token, unknown kind, and self-only notify", async () => {
    const user = await makeIdentity();
    const selfHex = await identityHex(user.publicKey);

    const badToken = await signedJson(user, "/v1/push/register", { token: "1234" });
    expect(badToken.status).toBe(400);
    expect(((await badToken.json()) as { c: string }).c).toBe("bad_push");

    const badKind = await signedJson(user, "/v1/push/notify", { to: [SENDER], kind: "unknown" });
    expect(badKind.status).toBe(400);

    const selfOnly = await signedJson(user, "/v1/push/notify", { to: [selfHex], kind: "dm" });
    expect(selfOnly.status).toBe(400);
  });
});

describe("shouldDeliverPush rules", () => {
  const daytimeMs = Date.UTC(2026, 11, 28, 11, 0, 0); // 14:00 Istanbul (UTC+3)
  const nightMs = Date.UTC(2026, 11, 28, 21, 30, 0); // 00:30 Istanbul (UTC+3)

  it("respects DND (enabled=false), blocks, and Istanbul quiet hours", () => {
    expect(isIstanbulQuietHours(daytimeMs)).toBe(false);
    expect(isIstanbulQuietHours(nightMs)).toBe(true);

    expect(shouldDeliverPush({ ...BASE_PREFS, enabled: false }, { sender: SENDER, kind: "dm", nowMs: daytimeMs })).toBe(false);
    expect(
      shouldDeliverPush({ ...BASE_PREFS, blockedSenders: [SENDER] }, { sender: SENDER, kind: "friend_request", nowMs: daytimeMs }),
    ).toBe(false);
    expect(shouldDeliverPush({ ...BASE_PREFS, quietHours: true }, { sender: SENDER, kind: "dm", nowMs: nightMs })).toBe(false);
    expect(shouldDeliverPush({ ...BASE_PREFS, quietHours: true }, { sender: SENDER, kind: "dm", nowMs: daytimeMs })).toBe(true);
  });

  it("respects kind toggles and sender/thread mutes", () => {
    expect(shouldDeliverPush({ ...BASE_PREFS, notifyLikes: false }, { sender: SENDER, kind: "spark", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush({ ...BASE_PREFS, notifyMentions: false }, { sender: SENDER, kind: "mention", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush({ ...BASE_PREFS, nudgeEnabled: false }, { sender: SENDER, kind: "nudge", nowMs: daytimeMs })).toBe(false);

    const mutedForever: PushPrefs = { ...BASE_PREFS, mutedSenders: { [SENDER]: 0 } };
    expect(shouldDeliverPush(mutedForever, { sender: SENDER, kind: "dm", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush(mutedForever, { sender: SENDER, kind: "voice", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush(mutedForever, { sender: SENDER, kind: "story", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush(mutedForever, { sender: SENDER, kind: "friend_request", nowMs: daytimeMs })).toBe(true);

    const expiredMute: PushPrefs = { ...BASE_PREFS, mutedSenders: { [SENDER]: daytimeMs - 1000 } };
    expect(shouldDeliverPush(expiredMute, { sender: SENDER, kind: "dm", nowMs: daytimeMs })).toBe(true);

    const nudgeMuted: PushPrefs = { ...BASE_PREFS, nudgeMutedSenders: [SENDER] };
    expect(shouldDeliverPush(nudgeMuted, { sender: SENDER, kind: "nudge", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush(nudgeMuted, { sender: SENDER, kind: "dm", nowMs: daytimeMs })).toBe(true);

    const threadMuted: PushPrefs = { ...BASE_PREFS, mutedThreads: { "g:grp1": 0, "a:alan1": 0 } };
    expect(shouldDeliverPush(threadMuted, { sender: SENDER, kind: "group", threadId: "g:grp1", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush(threadMuted, { sender: SENDER, kind: "alan", threadId: "a:alan1:room9", nowMs: daytimeMs })).toBe(false);
    expect(shouldDeliverPush(threadMuted, { sender: SENDER, kind: "voice", threadId: "a:alan1:room9", nowMs: daytimeMs })).toBe(false);
    // Mentions bypass thread mute when notifyMentions is true
    expect(shouldDeliverPush(threadMuted, { sender: SENDER, kind: "mention", threadId: "g:grp1", nowMs: daytimeMs })).toBe(true);
  });

  it("provides generic Turkish E2EE-safe copy for every push kind", () => {
    for (const kind of PUSH_KINDS) {
      const copy = alertCopyForKind(kind);
      expect(copy.title).toBe("KODE");
      expect(copy.body.length).toBeGreaterThan(5);
      expect(copy.threadId.startsWith("kode-")).toBe(true);
    }
  });
});

describe("sendAlertPush APNs wire format", () => {
  it("sends alert push with production bundle topic, collapse id, and detects 410 invalid token", async () => {
    const pair = (await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
    const pkcs8 = new Uint8Array((await crypto.subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
    const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...pkcs8))}\n-----END PRIVATE KEY-----`;
    const fakeEnv = {
      APNS_KEY_ID: "4P3XWV3KU9",
      APNS_TEAM_ID: "R2LHCCP78B",
      APNS_P8: pem,
      APNS_HOST: "https://api.push.apple.com",
    } as unknown as Env;

    const calls: Array<{ url: string; init?: RequestInit }> = [];
    const fetchSpy = vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      calls.push({ url: String(input), init });
      if (calls.length === 1) return new Response(null, { status: 200 });
      return new Response(JSON.stringify({ reason: "Unregistered" }), { status: 410 });
    });

    try {
      const token = "ef".repeat(32);
      const ok = await sendAlertPush(fakeEnv, token, { kind: "nudge", eventId: "evt-42" });
      expect(ok).toEqual({ ok: true });
      expect(calls[0]?.url).toBe(`https://api.push.apple.com/3/device/${token}`);
      const headers = calls[0]?.init?.headers as Record<string, string>;
      expect(headers["apns-topic"]).toBe("app.kode.messenger.R2LHCCP78B");
      expect(headers["apns-push-type"]).toBe("alert");
      expect(headers["apns-priority"]).toBe("10");
      expect(headers["apns-collapse-id"]).toBe("evt-42");
      expect(headers.authorization?.startsWith("bearer ")).toBe(true);
      const sentBody = JSON.parse(String(calls[0]?.init?.body)) as { aps: { alert: { title: string; body: string }; sound: string; "content-available"?: number; "mutable-content"?: number }; kodeKind: string };
      expect(sentBody.aps.alert.title).toBe("KODE");
      expect(sentBody.aps.alert.body).toContain("Lightning");
      expect(sentBody.aps.sound).toBe("default");
      expect(sentBody.aps["content-available"]).toBe(1);
      expect(sentBody.aps["mutable-content"]).toBeUndefined();
      expect(sentBody.kodeKind).toBe("nudge");

      const gone = await sendAlertPush(fakeEnv, token, { kind: "dm" });
      expect(gone.ok).toBe(false);
      if (!gone.ok) expect(gone.invalidToken).toBe(true);
    } finally {
      fetchSpy.mockRestore();
    }
  });

  it("forwards a sealed preview and asks the notification extension to rewrite the banner", async () => {
    const pair = (await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
    const pkcs8 = new Uint8Array((await crypto.subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
    const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...pkcs8))}\n-----END PRIVATE KEY-----`;
    const fakeEnv = {
      APNS_KEY_ID: "4P3XWV3KU9",
      APNS_TEAM_ID: "R2LHCCP78B",
      APNS_P8: pem,
      APNS_HOST: "https://api.push.apple.com",
    } as unknown as Env;

    const calls: Array<{ url: string; init?: RequestInit }> = [];
    const fetchSpy = vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      calls.push({ url: String(input), init });
      return new Response(null, { status: 200 });
    });

    try {
      const cipher = "c2VhbGVkLXByZXZpZXctY2lwaGVyLWJsb2I";
      const ok = await sendAlertPush(fakeEnv, "ef".repeat(32), {
        kind: "dm",
        eventId: "msg-9",
        previewCipher: cipher,
        conversation: "d:aa_bb",
        targetType: "dm",
        contactID: "KODE-AAAA-BBBB",
        threadId: "dm:KODE-AAAA-BBBB",
      });
      expect(ok).toEqual({ ok: true });
      const sentBody = JSON.parse(String(calls[0]?.init?.body)) as {
        aps: { alert: { title: string; body: string }; "mutable-content"?: number };
        kodeCipher?: string;
        kodeConversation?: string;
        kodeKind: string;
      };
      expect(sentBody.aps["mutable-content"]).toBe(1);
      expect(sentBody.aps.alert.body).toBe("Yeni mesajın var");
      expect(sentBody.kodeCipher).toBe(cipher);
      expect(sentBody.kodeConversation).toBe("d:aa_bb");
      expect(JSON.stringify(sentBody)).not.toContain("selam");
      expect(sentBody.kodeKind).toBe("dm");
    } finally {
      fetchSpy.mockRestore();
    }
  });
});

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
