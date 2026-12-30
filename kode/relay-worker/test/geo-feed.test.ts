import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { allowedCountries, regionAllowed } from "../src/geo";
import type { Env } from "../src/env";
import { makeIdentity, signedJson } from "./helpers";

describe("Turkey-only access", () => {
  it("defaults to TR and treats an empty allowlist as open", () => {
    expect(allowedCountries({} as Env)).toEqual(["TR"]);
    expect(allowedCountries({ ALLOWED_COUNTRIES: "" } as Env)).toBeNull();
    expect(allowedCountries({ ALLOWED_COUNTRIES: "TR,CY" } as Env)).toEqual(["TR", "CY"]);
  });

  it("allows TR and rejects other countries", () => {
    const env = { ALLOWED_COUNTRIES: "TR" } as Env;
    const tr = new Request("https://kode-relay.test/v1/poll", { headers: { "cf-ipcountry": "TR" } });
    const us = new Request("https://kode-relay.test/v1/poll", { headers: { "cf-ipcountry": "US" } });
    expect(regionAllowed(tr, env)).toBe(true);
    expect(regionAllowed(us, env)).toBe(false);
  });

  it("returns 451 for non-TR HTTPS and WebSocket upgrades, but not /health", async () => {
    const health = await SELF.fetch("https://kode-relay.test/health", { headers: { "cf-ipcountry": "US" } });
    expect(health.status).toBe(200);

    const blocked = await SELF.fetch("https://kode-relay.test/v1/poll", { headers: { "cf-ipcountry": "US" } });
    expect(blocked.status).toBe(451);
    expect(((await blocked.json()) as { c: string }).c).toBe("region_not_allowed");

    const idn = await makeIdentity();
    const ws = await SELF.fetch("https://kode-relay.test/v1/ws", {
      headers: {
        Upgrade: "websocket",
        "cf-ipcountry": "DE",
        "cf-connecting-ip": idn.ip,
      },
    });
    expect(ws.status).toBe(451);
  });
});

describe("KODE Feed ciphertext store", () => {
  it("rejects unsigned feed writes and reports missing R2 clearly", async () => {
    const unsigned = await SELF.fetch("https://kode-relay.test/v1/feed/put", {
      method: "POST",
      headers: { "content-type": "application/json", "cf-ipcountry": "TR", "cf-connecting-ip": "198.51.100.40", "x-kode-client": "3" },
      body: JSON.stringify({ id: "abcdefghijklmnop", kind: "post", b: "YQ==" }),
    });
    expect(unsigned.status).toBe(401);

    const idn = await makeIdentity();
    const put = await signedJson(idn, "/v1/feed/put", {
      id: "abcdefghijklmnop",
      kind: "post",
      b: "Y2lwaGVydGV4dA==",
    });
    expect([200, 503]).toContain(put.status);
    if (put.status === 503) {
      expect(((await put.json()) as { c: string }).c).toBe("feed_unavailable");
    }
  });

  it("lists reaction children and counts one score per actor per item", async () => {
    const author = await makeIdentity();
    const actor = await makeIdentity();
    const parent = "parentitemid0001";
    const child = "reactitemid000001";
    const putParent = await signedJson(author, "/v1/feed/put", {
      id: parent,
      kind: "post",
      b: "Y2lwaGVydGV4dA==",
    });
    if (putParent.status === 503) {
      expect(((await putParent.json()) as { c: string }).c).toBe("feed_unavailable");
      return;
    }
    expect(putParent.status).toBe(200);
    const putChild = await signedJson(actor, "/v1/feed/put", {
      id: child,
      kind: "react",
      parent,
      b: "bGlrZQ==",
    });
    expect(putChild.status).toBe(200);
    const listed = await signedJson(author, "/v1/feed/list", { parent });
    expect(listed.status).toBe(200);
    expect(((await listed.json()) as { ids: string[] }).ids).toContain(child);

    const authorHex = await identityHex(author.publicKey);
    const first = await signedJson(actor, "/v1/score/add", { author: authorHex, item: parent, kind: "spark" });
    expect(first.status).toBe(200);
    expect(((await first.json()) as { counted: boolean }).counted).toBe(true);
    const again = await signedJson(actor, "/v1/score/add", { author: authorHex, item: parent, kind: "spark" });
    expect(again.status).toBe(409);
    expect(((await again.json()) as { c: string }).c).toBe("duplicate_spark");
    const selfScore = await signedJson(author, "/v1/score/add", { author: authorHex, item: parent, kind: "spark" });
    expect(selfScore.status).toBe(403);
    expect(((await selfScore.json()) as { c: string }).c).toBe("self_spark");
    const undo = await signedJson(actor, "/v1/score/add", { author: authorHex, item: parent, kind: "unlike" });
    expect(undo.status).toBe(400);
    const reactAgain = await signedJson(actor, "/v1/feed/put", {
      id: "reactdup1234567890",
      kind: "react",
      parent,
      reactKind: "spark",
      b: "bGlrZQ==",
    });
    expect(reactAgain.status).toBe(409);
    const selfReact = await signedJson(author, "/v1/feed/put", {
      id: "reactself123456789",
      kind: "react",
      parent,
      reactKind: "spark",
      b: "bGlrZQ==",
    });
    expect(selfReact.status).toBe(403);
    const score = await signedJson(author, "/v1/score/get", {});
    expect(score.status).toBe(200);
    const body = (await score.json()) as { points: number; sparks: number; earned: number; spent: number };
    expect(body.points).toBe(1);
    expect(body.sparks).toBe(1);
    expect(body.earned).toBe(1);
    expect(body.spent).toBe(0);
  });
});

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
