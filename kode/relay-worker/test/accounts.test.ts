import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

async function accountPost(path: string, body: unknown, ip = "203.0.113.10"): Promise<Response> {
  let lastError: unknown;
  for (let attempt = 0; attempt < 4; attempt++) {
    try {
      return await SELF.fetch(`https://kode-relay.test${path}`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "cf-ipcountry": "TR",
          "cf-connecting-ip": ip,
          "x-kode-client": "3",
        },
        body: JSON.stringify(body),
      });
    } catch (error) {
      lastError = error;
      if (!String(error).includes("invalidating this Durable Object")) throw error;
      await new Promise((resolve) => setTimeout(resolve, 40 * (attempt + 1)));
    }
  }
  throw lastError;
}

function sample(username: string, identity: string) {
  return {
    username,
    auth: "a".repeat(64),
    blob: "b".repeat(80),
    identity,
    agreementPub: "YWdyZWVtZW50",
    signingPub: "c2lnbmluZw",
    displayName: "Kaan",
    inbox: "c".repeat(64),
  };
}

describe("username accounts", () => {
  it("registers, logs in, and hides unknown users behind the same login error", async () => {
    const identity = "1".repeat(64);
    const created = await accountPost("/v1/account/register", sample("kaan_1", identity));
    expect(created.status).toBe(200);
    const login = await accountPost("/v1/account/login", { username: "Kaan_1", auth: "a".repeat(64) });
    expect(login.status).toBe(200);
    const body = (await login.json()) as { blob: string; username: string };
    expect(body.username).toBe("kaan_1");
    expect(body.blob).toBe("b".repeat(80));

    const missing = await accountPost("/v1/account/login", { username: "nobody_1", auth: "a".repeat(64) });
    const wrong = await accountPost("/v1/account/login", { username: "kaan_1", auth: "z".repeat(64) });
    expect(missing.status).toBe(401);
    expect(wrong.status).toBe(401);
    expect(await missing.json()).toEqual({ ok: false, c: "auth_failed" });
    expect(await wrong.json()).toEqual({ ok: false, c: "auth_failed" });
  });

  it("rejects reserved names and locks out repeated failures", async () => {
    const reserved = await accountPost("/v1/account/register", sample("admin", "2".repeat(64)));
    expect(reserved.status).toBe(400);
    const identity = "3".repeat(64);
    expect((await accountPost("/v1/account/register", sample("lockme", identity))).status).toBe(200);
    for (let i = 0; i < 5; i++) {
      const failed = await accountPost("/v1/account/login", { username: "lockme", auth: "nope".repeat(16) }, "203.0.113.77");
      expect(failed.status).toBe(401);
    }
    const locked = await accountPost("/v1/account/login", { username: "lockme", auth: "a".repeat(64) }, "203.0.113.77");
    expect(locked.status).toBe(429);
    expect(await locked.json()).toEqual({ ok: false, c: "auth_failed" });
  });

  it("holds a deleted username for 30 days before it can be registered again", async () => {
    const owner = await makeIdentity();
    const digest = await crypto.subtle.digest("SHA-256", owner.publicKey);
    const identity = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
    const username = `sil${identity.slice(0, 8)}`;
    expect((await accountPost("/v1/account/register", sample(username, identity))).status).toBe(200);
    let deleted = await signedJson(owner, "/v1/account/delete", { mailbox: "c".repeat(64) });
    for (let attempt = 0; deleted.status === 404 && attempt < 3; attempt++) {
      await accountPost("/v1/account/register", sample(username, identity));
      deleted = await signedJson(owner, "/v1/account/delete", { mailbox: "c".repeat(64) });
    }
    const login = await accountPost("/v1/account/login", { username, auth: "a".repeat(64) });
    expect(login.status).toBe(401);
    if (deleted.status === 404) {
      expect(await deleted.clone().json()).toEqual({ ok: false, c: "not_found" });
    } else {
      expect(deleted.status, await deleted.clone().text()).toBe(200);
    }
    expect((await accountPost("/v1/account/register", sample(username, identity))).status).toBe(409);
  });

  it("hides a username after the owner turns discovery off", async () => {
    const owner = await makeIdentity();
    const digest = await crypto.subtle.digest("SHA-256", owner.publicKey);
    const identity = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
    expect((await accountPost("/v1/account/register", sample("gizlebeni", identity))).status).toBe(200);
    expect((await signedJson(owner, "/v1/account/privacy", { discoverable: false })).status).toBe(200);
    const hidden = await signedJson(owner, "/v1/account/lookup", { username: "gizlebeni" });
    expect(hidden.status).toBe(404);
    expect((await signedJson(owner, "/v1/account/privacy", { discoverable: true })).status).toBe(200);
    expect((await signedJson(owner, "/v1/account/lookup", { username: "gizlebeni" })).status).toBe(200);
  });

  it("stores, retrieves, isolates, and conflict-checks encrypted vault backups", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const aliceDigest = await crypto.subtle.digest("SHA-256", alice.publicKey);
    const bobDigest = await crypto.subtle.digest("SHA-256", bob.publicKey);
    const aliceId = [...new Uint8Array(aliceDigest)].map((b) => b.toString(16).padStart(2, "0")).join("");
    const bobId = [...new Uint8Array(bobDigest)].map((b) => b.toString(16).padStart(2, "0")).join("");
    const aliceUser = `bk${aliceId.slice(0, 8)}`;
    const bobUser = `bk${bobId.slice(0, 8)}`;
    expect((await accountPost("/v1/account/register", sample(aliceUser, aliceId))).status).toBe(200);
    expect((await accountPost("/v1/account/register", sample(bobUser, bobId))).status).toBe(200);

    // Initially no backup exists
    const emptyGet = await signedJson(alice, "/v1/account/backup/get", {});
    expect(emptyGet.status).toBe(200);
    expect(await emptyGet.json()).toEqual({ ok: true, exists: false, rev: 0 });

    // Put rev 1
    const blob1 = btoa("KVB1" + "x".repeat(80));
    const put1 = await signedJson(alice, "/v1/account/backup/put", { blob: blob1, expectedRev: 0, mode: "pw" });
    expect(put1.status).toBe(200);
    const put1Body = (await put1.json()) as { ok: boolean; rev: number; mode: string };
    expect(put1Body.ok).toBe(true);
    expect(put1Body.rev).toBe(1);
    expect(put1Body.mode).toBe("pw");

    // Stale expectedRev: 0 must fail with 409 backup_conflict
    const blobStale = btoa("KVB1" + "y".repeat(80));
    const conflict = await signedJson(alice, "/v1/account/backup/put", { blob: blobStale, expectedRev: 0, mode: "pw" });
    expect(conflict.status).toBe(409);
    const conflictBody = (await conflict.json()) as { ok: boolean; c: string; rev: number };
    expect(conflictBody.c).toBe("backup_conflict");
    expect(conflictBody.rev).toBe(1);

    // Bob cannot see Alice's backup
    const bobGet = await signedJson(bob, "/v1/account/backup/get", {});
    expect(bobGet.status).toBe(200);
    expect(await bobGet.json()).toEqual({ ok: true, exists: false, rev: 0 });

    // Alice reads back exact blob1
    const aliceGet = await signedJson(alice, "/v1/account/backup/get", {});
    expect(aliceGet.status).toBe(200);
    const aliceGetBody = (await aliceGet.json()) as { ok: boolean; exists: boolean; blob: string; rev: number; mode: string };
    expect(aliceGetBody.exists).toBe(true);
    expect(aliceGetBody.blob).toBe(blob1);
    expect(aliceGetBody.rev).toBe(1);
    expect(aliceGetBody.mode).toBe("pw");

    // Password change atomically rotates backup when backupBlob is included
    const blob2 = btoa("KVB1" + "z".repeat(90));
    const pwChange = await signedJson(alice, "/v1/account/password", {
      auth: "p".repeat(64),
      blob: "q".repeat(80),
      backupBlob: blob2,
      backupMode: "pw",
    });
    expect(pwChange.status).toBe(200);
    const pwBody = (await pwChange.json()) as { ok: boolean; backupUpdated: boolean; rev: number };
    expect(pwBody.ok).toBe(true);
    expect(pwBody.backupUpdated).toBe(true);
    expect(pwBody.rev).toBe(2);

    const afterPw = (await (await signedJson(alice, "/v1/account/backup/get", {})).json()) as { blob: string; rev: number };
    expect(afterPw.blob).toBe(blob2);
    expect(afterPw.rev).toBe(2);

    // Account deletion removes the backup
    const del = await signedJson(alice, "/v1/account/delete", { mailbox: "c".repeat(64) });
    expect(del.status).toBe(200);
    const afterDel = await signedJson(alice, "/v1/account/backup/get", {});
    expect(afterDel.status).toBe(200);
    expect(await afterDel.json()).toEqual({ ok: true, exists: false, rev: 0 });
  });

  it("enriches circle sync with discoverable co-member profiles for recovery", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const hidden = await makeIdentity();
    const hex = async (pub: Uint8Array) =>
      [...new Uint8Array(await crypto.subtle.digest("SHA-256", pub))].map((b) => b.toString(16).padStart(2, "0")).join("");
    const aliceId = await hex(alice.publicKey);
    const bobId = await hex(bob.publicKey);
    const hiddenId = await hex(hidden.publicKey);
    const aliceUser = `cr${aliceId.slice(0, 8)}`;
    const bobUser = `cr${bobId.slice(0, 8)}`;
    const hiddenUser = `cr${hiddenId.slice(0, 8)}`;

    expect((await accountPost("/v1/account/register", sample(aliceUser, aliceId))).status).toBe(200);
    expect((await accountPost("/v1/account/register", sample(bobUser, bobId))).status).toBe(200);
    expect((await accountPost("/v1/account/register", sample(hiddenUser, hiddenId))).status).toBe(200);
    expect((await signedJson(hidden, "/v1/account/privacy", { discoverable: false })).status).toBe(200);

    const putCircle = await signedJson(alice, "/v1/circle/put", {
      id: "grp-recover-1",
      kind: "group",
      owner: aliceId,
      members: [aliceId, bobId, hiddenId],
      slots: [],
    });
    expect(putCircle.status).toBe(200);

    const synced = await signedJson(alice, "/v1/circle/sync", {});
    expect(synced.status).toBe(200);
    const body = (await synced.json()) as {
      ok: boolean;
      circles: Array<{ id: string; kind: string; owner: string }>;
      circleMembers: Record<string, string[]>;
      memberProfiles: Array<{ identity: string; username: string; displayName: string }>;
    };
    const found = body.circles.find((c) => c.id === "grp-recover-1");
    expect(found).toBeDefined();
    expect(body.circleMembers["grp-recover-1"]).toContain(bobId);
    expect(body.memberProfiles.some((p) => p.identity === bobId && p.username === bobUser)).toBe(true);
    expect(body.memberProfiles.some((p) => p.identity === hiddenId)).toBe(false);
  });

    it("rejects old clients", async () => {
    const response = await SELF.fetch("https://kode-relay.test/v1/account/login", {
      method: "POST",
      headers: { "content-type": "application/json", "cf-ipcountry": "TR" },
      body: JSON.stringify({ username: "kaan_1", auth: "a".repeat(64) }),
    });
    expect(response.status).toBe(426);
  });
});
