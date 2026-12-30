import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import { b64, makeIdentity, signedJson } from "./helpers";

describe("alan cover objects", () => {
  it("stores, reads, and deletes an encrypted cover without a 24-hour expiry", async () => {
    const idn = await makeIdentity();
    const id = "alancoverobject0001";
    const blob = new Uint8Array(2048);
    blob[0] = 7;
    const put = await signedJson(idn, "/v1/alan/cover/put", { id, b: b64(blob) });
    expect(put.status).toBe(200);

    const got = await signedJson(idn, "/v1/alan/cover/get", { id });
    expect(got.status).toBe(200);
    const body = (await got.json()) as { ok: boolean; b: string; expiresAt?: number };
    expect(body.ok).toBe(true);
    expect(body.expiresAt).toBeUndefined();
    expect(body.b.length).toBeGreaterThan(10);

    const drop = await signedJson(idn, "/v1/alan/cover/drop", { id });
    expect(drop.status).toBe(200);
    const missing = await signedJson(idn, "/v1/alan/cover/get", { id });
    expect(missing.status).toBe(404);
  });

  it("rejects oversized covers and unsigned writes", async () => {
    const idn = await makeIdentity();
    const huge = new Uint8Array(900_001);
    const tooBig = await signedJson(idn, "/v1/alan/cover/put", { id: "alancoverobject0002", b: b64(huge) });
    expect(tooBig.status).toBe(413);

    const unsigned = await SELF.fetch("https://kode-relay.test/v1/alan/cover/put", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-client": "3", "cf-ipcountry": "TR" },
      body: JSON.stringify({ id: "alancoverobject0002", b: "YQ==" }),
    });
    expect(unsigned.status).toBe(401);
  });
});
