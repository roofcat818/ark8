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

  it("rejects old clients", async () => {
    const response = await SELF.fetch("https://kode-relay.test/v1/account/login", {
      method: "POST",
      headers: { "content-type": "application/json", "cf-ipcountry": "TR" },
      body: JSON.stringify({ username: "kaan_1", auth: "a".repeat(64) }),
    });
    expect(response.status).toBe(426);
  });
});
