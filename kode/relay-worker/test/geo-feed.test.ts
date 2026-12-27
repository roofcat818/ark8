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
    const tr = new Request("https://kode-relay.test/v1/gifs", { headers: { "cf-ipcountry": "TR" } });
    const us = new Request("https://kode-relay.test/v1/gifs", { headers: { "cf-ipcountry": "US" } });
    expect(regionAllowed(tr, env)).toBe(true);
    expect(regionAllowed(us, env)).toBe(false);
  });

  it("returns 451 for non-TR HTTPS and WebSocket upgrades, but not /health", async () => {
    const health = await SELF.fetch("https://kode-relay.test/health", { headers: { "cf-ipcountry": "US" } });
    expect(health.status).toBe(200);

    const gif = await SELF.fetch("https://kode-relay.test/v1/gifs", { headers: { "cf-ipcountry": "US" } });
    expect(gif.status).toBe(451);
    expect(((await gif.json()) as { c: string }).c).toBe("region_not_allowed");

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
});
