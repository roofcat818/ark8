import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import { makeIdentity, signedJson } from "./helpers";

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

describe("alan moderator roles", () => {
  it("lets a moderator kick a member and refuses role changes and admin kicks", async () => {
    const owner = await makeIdentity();
    const mod = await makeIdentity();
    const member = await makeIdentity();
    const ownerId = await identityOf(owner);
    const modId = await identityOf(mod);
    const memberId = await identityOf(member);
    expect((await register(`modown${ownerId.slice(0, 6)}`, ownerId)).status).toBe(200);
    expect((await register(`modmod${modId.slice(0, 6)}`, modId)).status).toBe(200);
    expect((await register(`modmem${memberId.slice(0, 6)}`, memberId)).status).toBe(200);

    const alanID = `alan-mod-${ownerId.slice(0, 8)}`;
    expect((await signedJson(owner, "/v1/circle/put", {
      id: alanID,
      kind: "alan",
      owner: ownerId,
      members: [ownerId, modId, memberId],
      slots: [],
      roles: { [ownerId]: "admin", [modId]: "moderator", [memberId]: "member" },
    })).status).toBe(200);

    expect((await signedJson(mod, "/v1/circle/moderate", {
      id: alanID,
      action: "role",
      target: memberId,
      role: "moderator",
    })).status).toBe(403);

    expect((await signedJson(mod, "/v1/circle/moderate", {
      id: alanID,
      action: "kick",
      target: ownerId,
    })).status).toBe(403);

    expect((await signedJson(mod, "/v1/circle/moderate", {
      id: alanID,
      action: "kick",
      target: memberId,
    })).status).toBe(200);

    const sync = await signedJson(owner, "/v1/circle/sync", {});
    const body = (await sync.json()) as { circleMembers: Record<string, string[]> };
    expect(body.circleMembers[alanID]).toEqual(expect.arrayContaining([ownerId, modId]));
    expect(body.circleMembers[alanID]).not.toContain(memberId);
  });

  it("treats a Build 36 circle without roles as members under the owner", async () => {
    const owner = await makeIdentity();
    const member = await makeIdentity();
    const ownerId = await identityOf(owner);
    const memberId = await identityOf(member);
    expect((await register(`legown${ownerId.slice(0, 6)}`, ownerId)).status).toBe(200);
    expect((await register(`legmem${memberId.slice(0, 6)}`, memberId)).status).toBe(200);
    const alanID = `alan-legacy-${ownerId.slice(0, 8)}`;
    expect((await signedJson(owner, "/v1/circle/put", {
      id: alanID,
      kind: "alan",
      owner: ownerId,
      members: [ownerId, memberId],
      slots: [],
    })).status).toBe(200);
    expect((await signedJson(member, "/v1/circle/moderate", {
      id: alanID,
      action: "kick",
      target: ownerId,
    })).status).toBe(403);
  });
});
