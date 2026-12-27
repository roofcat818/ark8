import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";
import { SELF } from "cloudflare:test";

async function identityOf(identity: { publicKey: Uint8Array }): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", identity.publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function register(username: string, identity: string) {
  let last: Response | null = null;
  for (let attempt = 0; attempt < 4; attempt++) {
    try {
      last = await registerOnce(username, identity);
      if (last.status !== 500) return last;
    } catch (error) {
      if (attempt === 3) throw error;
    }
    await new Promise((resolve) => setTimeout(resolve, 50 * (attempt + 1)));
  }
  return last!;
}

async function registerOnce(username: string, identity: string) {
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

describe("circle destroy cascade", () => {
  it("removes an owned group and Alan when the owner account is destroyed", async () => {
    const owner = await makeIdentity();
    const member = await makeIdentity();
    const ownerId = await identityOf(owner);
    const memberId = await identityOf(member);
    expect((await register("circleown", ownerId)).status).toBe(200);
    expect((await register("circlemem", memberId)).status).toBe(200);

    expect((await signedJson(owner, "/v1/circle/put", {
      id: "group-1",
      kind: "group",
      owner: ownerId,
      members: [ownerId, memberId],
      slots: [],
    })).status).toBe(200);
    expect((await signedJson(owner, "/v1/circle/put", {
      id: "alan-1",
      kind: "alan",
      owner: ownerId,
      members: [ownerId, memberId],
      slots: [],
    })).status).toBe(200);

    expect((await signedJson(owner, "/v1/account/delete", { mailbox: "c".repeat(64) })).status).toBe(200);

    const sync = await signedJson(member, "/v1/circle/sync", {});
    expect(sync.status).toBe(200);
    const body = (await sync.json()) as { circles: Array<{ id: string }>; gone: Array<{ id: string; kind: string }> };
    expect(body.circles.map((circle) => circle.id)).toEqual([]);
    expect(body.gone.map((item) => item.id).sort()).toEqual(["alan-1", "group-1"]);
  });

  it("removes a destroyed member from a circle they only joined", async () => {
    const owner = await makeIdentity();
    const member = await makeIdentity();
    const ownerId = await identityOf(owner);
    const memberId = await identityOf(member);
    expect((await register("stayown", ownerId)).status).toBe(200);
    expect((await register("leavemem", memberId)).status).toBe(200);
    expect((await signedJson(owner, "/v1/circle/put", {
      id: "group-2",
      kind: "group",
      owner: ownerId,
      members: [ownerId, memberId],
      slots: [],
    })).status).toBe(200);

    expect((await signedJson(member, "/v1/account/delete", { mailbox: "d".repeat(64) })).status).toBe(200);

    const sync = await signedJson(owner, "/v1/circle/sync", {});
    const body = (await sync.json()) as { circles: Array<{ id: string; owner: string }> };
    expect(body.circles).toEqual([{ id: "group-2", kind: "group", owner: ownerId }]);
    const again = await signedJson(owner, "/v1/circle/put", {
      id: "group-2",
      kind: "group",
      owner: ownerId,
      members: [ownerId],
      slots: [],
    });
    expect(again.status).toBe(200);
  });
});
