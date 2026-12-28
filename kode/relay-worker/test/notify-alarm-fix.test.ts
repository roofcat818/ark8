import { describe, expect, it } from "vitest";
import { env, runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import type { Env } from "../src/env";
import { makeIdentity, signedJson } from "./helpers";

const testEnv = env as unknown as Env;

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

describe("durable server-side push dedup", () => {
  it("deduplicates repeated invite/dm eventIds in AccountDirectoryV2 while allowing new eventIds", async () => {
    const recipient = await makeIdentity();
    const sender = await makeIdentity();
    const recipientHex = await identityHex(recipient.publicKey);
    const senderHex = await identityHex(sender.publicKey);

    const reg = await signedJson(recipient, "/v1/push/register", {
      token: "ab".repeat(32),
      prefs: {
        enabled: true,
        quietHours: false,
        notifyLikes: true,
        notifyMentions: true,
        nudgeEnabled: true,
        blockedSenders: [],
        mutedSenders: {},
        nudgeMutedSenders: [],
        mutedThreads: {},
      },
    });
    expect(reg.status).toBe(200);

    const stub = testEnv.ACCOUNTS.get(testEnv.ACCOUNTS.idFromName("accounts"));
    const callTargets = async (kind: string, eventId: string) => {
      const res = await stub.fetch("https://accounts/apns/targets", {
        method: "POST",
        headers: { "content-type": "application/json", "x-kode-identity": senderHex },
        body: JSON.stringify({
          identities: [recipientHex],
          sender: senderHex,
          kind,
          eventId,
        }),
      });
      expect(res.status).toBe(200);
      return (await res.json()) as { targets: Array<{ identity: string; token: string; deduped?: boolean }> };
    };

    const first = await callTargets("invite", "invite-repeat-1");
    expect(first.targets[0]?.deduped).toBeUndefined();

    const repeat = await callTargets("invite", "invite-repeat-1");
    expect(repeat.targets[0]?.deduped).toBe(true);

    const freshInvite = await callTargets("invite", "invite-repeat-2");
    expect(freshInvite.targets[0]?.deduped).toBeUndefined();

    const freshDm = await callTargets("dm", "dm-1");
    expect(freshDm.targets[0]?.deduped).toBeUndefined();

    const repeatDm = await callTargets("dm", "dm-1");
    expect(repeatDm.targets[0]?.deduped).toBe(true);
  });

  it("does not burn dedup when delivery is suppressed by user prefs", async () => {
    const recipient = await makeIdentity();
    const sender = await makeIdentity();
    const recipientHex = await identityHex(recipient.publicKey);
    const senderHex = await identityHex(sender.publicKey);

    expect(
      (
        await signedJson(recipient, "/v1/push/register", {
          token: "cd".repeat(32),
          prefs: {
            enabled: false,
            quietHours: false,
            notifyLikes: true,
            notifyMentions: true,
            nudgeEnabled: true,
            blockedSenders: [],
            mutedSenders: {},
            nudgeMutedSenders: [],
            mutedThreads: {},
          },
        })
      ).status,
    ).toBe(200);

    const stub = testEnv.ACCOUNTS.get(testEnv.ACCOUNTS.idFromName("accounts"));
    const res1 = await stub.fetch("https://accounts/apns/targets", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-identity": senderHex },
      body: JSON.stringify({ identities: [recipientHex], sender: senderHex, kind: "dm", eventId: "suppressed-1" }),
    });
    const b1 = (await res1.json()) as { targets: Array<{ deduped?: boolean }> };
    expect(b1.targets[0]?.deduped).toBeUndefined();

    // Re-enable notifications and ensure the eventId can still be claimed once.
    expect(
      (
        await signedJson(recipient, "/v1/push/prefs", {
          prefs: {
            enabled: true,
            quietHours: false,
            notifyLikes: true,
            notifyMentions: true,
            nudgeEnabled: true,
            blockedSenders: [],
            mutedSenders: {},
            nudgeMutedSenders: [],
            mutedThreads: {},
          },
        })
      ).status,
    ).toBe(200);

    const res2 = await stub.fetch("https://accounts/apns/targets", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-identity": senderHex },
      body: JSON.stringify({ identities: [recipientHex], sender: senderHex, kind: "dm", eventId: "suppressed-1" }),
    });
    const b2 = (await res2.json()) as { targets: Array<{ deduped?: boolean }> };
    expect(b2.targets[0]?.deduped).toBeUndefined();
  });
});

describe("RelayHubV4 ephemeral sweep and alarm cleanup", () => {
  it("sweeps expired ephemeral envelopes during alarm so nextExpiryAt becomes null", async () => {
    const stub = testEnv.RELAY_HUB.get(testEnv.RELAY_HUB.idFromName("alarm-ephemeral-test"));
    const afterSweep = await runInDurableObject(stub, async (instance, state) => {
      const hub = instance as unknown as {
        ephemeral: Map<string, Array<{ id: string; blob: Uint8Array; expiresAt: number }>>;
        sweepAll(): void;
        nextExpiryAt(): number | null;
      };
      // Seed an already-expired ephemeral envelope (simulating >5s after holdEphemeral)
      hub.ephemeral.set("a".repeat(64), [
        { id: "eph-1", blob: new Uint8Array([1, 2, 3]), expiresAt: Date.now() - 1000 },
      ]);
      expect(hub.nextExpiryAt()).not.toBeNull();
      await state.storage.setAlarm(Date.now() + 100);
      return true;
    });
    expect(afterSweep).toBe(true);

    const ran = await runDurableObjectAlarm(stub);
    expect(ran).toBe(true);

    const remaining = await runInDurableObject(stub, async (instance, state) => {
      const hub = instance as unknown as {
        ephemeral: Map<string, Array<{ id: string; blob: Uint8Array; expiresAt: number }>>;
        nextExpiryAt(): number | null;
      };
      return {
        ephemeralSize: hub.ephemeral.size,
        nextExpiry: hub.nextExpiryAt(),
        alarm: await state.storage.getAlarm(),
      };
    });
    expect(remaining.ephemeralSize).toBe(0);
    expect(remaining.nextExpiry).toBeNull();
    expect(remaining.alarm).toBeNull();
  });
});
