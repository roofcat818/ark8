import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import { b64, envelopeId, makeIdentity, paddedBlob, signedJson } from "./helpers";

async function identityOf(identity: { publicKey: Uint8Array }): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", identity.publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function register(username: string, identity: string) {
  return SELF.fetch("https://kode-relay.test/v1/account/register", {
    method: "POST",
    headers: { "content-type": "application/json", "cf-ipcountry": "TR", "x-kode-client": "3" },
    body: JSON.stringify({
      username,
      auth: "a".repeat(64),
      blob: "b".repeat(80),
      identity,
      agreementPub: "YWdyZWVtZW50",
      signingPub: "c2lnbmluZw",
      displayName: username,
      inbox: "c".repeat(64),
    }),
  });
}

describe("alan kodi", () => {
  it("welcomes a join once and refuses member control", async () => {
    const owner = await makeIdentity();
    const mod = await makeIdentity();
    const member = await makeIdentity();
    const ownerId = await identityOf(owner);
    const modId = await identityOf(mod);
    const memberId = await identityOf(member);
    expect((await register(`kodiown${ownerId.slice(0, 6)}`, ownerId)).status).toBe(200);
    expect((await register(`kodimod${modId.slice(0, 6)}`, modId)).status).toBe(200);
    expect((await register(`kodimem${memberId.slice(0, 6)}`, memberId)).status).toBe(200);

    const alanID = `alan-kodi-${ownerId.slice(0, 8)}`;
    expect((await signedJson(owner, "/v1/circle/put", {
      id: alanID,
      kind: "alan",
      owner: ownerId,
      members: [ownerId, modId],
      slots: [],
      roles: { [ownerId]: "admin", [modId]: "moderator" },
    })).status).toBe(200);

    expect((await signedJson(member, "/v1/alan/kodi", { id: alanID, action: "set", on: true })).status).toBe(403);
    expect((await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "set", on: true })).status).toBe(403);
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "set", on: true })).status).toBe(200);
    expect((await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "welcome", welcome: "Selam {ad}" })).status).toBe(403);
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "welcome", welcome: "Selam {ad}" })).status).toBe(200);

    const joined = await signedJson(owner, "/v1/circle/put", {
      id: alanID,
      kind: "alan",
      owner: ownerId,
      members: [ownerId, modId, memberId],
      slots: [],
      roles: { [ownerId]: "admin", [modId]: "moderator", [memberId]: "member" },
    });
    expect(joined.status).toBe(200);

    const again = await signedJson(owner, "/v1/circle/put", {
      id: alanID,
      kind: "alan",
      owner: ownerId,
      members: [ownerId, modId, memberId],
      slots: [],
      roles: { [ownerId]: "admin", [modId]: "moderator", [memberId]: "member" },
    });
    expect(again.status).toBe(200);

    const sync = await signedJson(member, "/v1/circle/sync", {});
    expect(sync.status).toBe(200);
    const body = await sync.json() as { kodiNotices?: Array<{ alan: string; member: string; welcome: string }>; kodi?: Record<string, { on: boolean }> };
    const notices = (body.kodiNotices ?? []).filter((notice) => notice.alan === alanID && notice.member === memberId);
    expect(notices).toHaveLength(1);
    expect(notices[0]?.welcome).toBe("Selam {ad}");
    expect(body.kodi?.[alanID]?.on).toBe(true);

    expect((await signedJson(member, "/v1/alan/kodi", { id: alanID, action: "status" })).status).toBe(403);
    expect((await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "status" })).status).toBe(200);
    expect((await signedJson(member, "/v1/alan/kodi", { id: alanID, action: "set", on: false })).status).toBe(403);
    const locked = await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "set", on: false });
    expect(locked.status).toBe(409);
    const lockedBody = await locked.json() as { c?: string; on?: boolean };
    expect(lockedBody.c).toBe("kodi_locked");
    expect(lockedBody.on).toBe(true);
    const syncAfter = await signedJson(owner, "/v1/circle/sync", {});
    const after = await syncAfter.json() as { kodi?: Record<string, { on: boolean }>; circleMembers?: Record<string, string[]> };
    expect(after.kodi?.[alanID]?.on).toBe(true);
    expect(after.circleMembers?.[alanID]).toHaveLength(3);

    const box = "d".repeat(64);
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "mailboxes", mailboxes: [box] })).status).toBe(200);
    expect((await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "mute", target: memberId, seconds: 600 })).status).toBe(200);
    const mutedSend = await signedJson(member, "/v1/send", { mailbox: box, id: envelopeId(), b: b64(paddedBlob(4096)) });
    expect(mutedSend.status).toBe(403);
    expect((await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "ban", target: ownerId })).status).toBe(403);
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "ban", target: memberId })).status).toBe(200);
    const rejoin = await signedJson(owner, "/v1/circle/put", {
      id: alanID,
      kind: "alan",
      owner: ownerId,
      members: [ownerId, modId, memberId],
      slots: [],
      roles: { [ownerId]: "admin", [modId]: "moderator", [memberId]: "member" },
    });
    expect(rejoin.status).toBe(403);
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "unban", target: memberId })).status).toBe(200);

    const prize = "cHJpemU";
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "play-giveaway", cipher: prize })).status).toBe(200);
    expect((await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "play-join" })).status).toBe(200);
    const draw = await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "play-draw" });
    expect(draw.status).toBe(200);
    expect((await draw.json() as { winner?: string }).winner).toBe(modId);
    expect((await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "play-rules", on: true, cipher: "cnVsZXM" })).status).toBe(200);
    const claim = await signedJson(mod, "/v1/alan/kodi", { id: alanID, action: "claim", key: "reply:1" });
    expect((await claim.json() as { claimed?: boolean }).claimed).toBe(true);
    const againClaim = await signedJson(owner, "/v1/alan/kodi", { id: alanID, action: "claim", key: "reply:1" });
    expect((await againClaim.json() as { claimed?: boolean }).claimed).toBe(false);
  });
});
