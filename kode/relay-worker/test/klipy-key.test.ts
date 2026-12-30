import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

describe("KLIPY client key", () => {
  it("rejects unsigned requests and returns the key only to a signed client", async () => {
    const unsigned = await SELF.fetch("https://kode-relay.test/v1/klipy/key", {
      method: "POST",
      headers: { "cf-connecting-ip": "198.51.100.20", "cf-ipcountry": "TR", "x-kode-client": "3" },
    });
    expect(unsigned.status).toBe(401);

    const idn = await makeIdentity();
    const signed = await signedJson(idn, "/v1/klipy/key", {});
    expect(signed.status).toBe(200);
    expect(signed.headers.get("cache-control")).toBe("no-store");
    const body = (await signed.json()) as { ok?: boolean; key?: string; ttl?: number };
    expect(body.ok).toBe(true);
    expect(body.key).toBe("test-klipy-key");
    expect(body.ttl).toBe(43_200);
  });
});
