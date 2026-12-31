import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import { b64, makeIdentity, signedJson } from "./helpers";

describe("alan cover objects", () => {
  it("lets only the stored author overwrite or drop a cover", async () => {
    const author = await makeIdentity();
    const stranger = await makeIdentity();
    const id = "a".repeat(32);
    const blob = new Uint8Array(2048);
    blob[0] = 7;
    expect((await signedJson(author, "/v1/alan/cover/put", { id, b: b64(blob) })).status).toBe(200);

    const stolen = new Uint8Array(2048);
    stolen[0] = 9;
    expect((await signedJson(stranger, "/v1/alan/cover/put", { id, b: b64(stolen) })).status).toBe(403);
    expect((await signedJson(stranger, "/v1/alan/cover/drop", { id })).status).toBe(403);

    const got = await signedJson(author, "/v1/alan/cover/get", { id });
    expect(got.status).toBe(200);
    const body = (await got.json()) as { ok: boolean; b: string; expiresAt?: number };
    expect(body.ok).toBe(true);
    expect(body.expiresAt).toBeUndefined();

    const replacement = new Uint8Array(2048);
    replacement[0] = 3;
    expect((await signedJson(author, "/v1/alan/cover/put", { id, b: b64(replacement) })).status).toBe(200);
    expect((await signedJson(author, "/v1/alan/cover/drop", { id })).status).toBe(200);
    expect((await signedJson(author, "/v1/alan/cover/get", { id })).status).toBe(404);
  });

  it("rejects short ids, oversized covers, and unsigned writes", async () => {
    const idn = await makeIdentity();
    const short = await signedJson(idn, "/v1/alan/cover/put", { id: "alancoverobject0001", b: b64(new Uint8Array(32)) });
    expect(short.status).toBe(400);

    const paddedBucket = new Uint8Array(1_048_604);
    paddedBucket[0] = 11;
    expect((await signedJson(idn, "/v1/alan/cover/put", { id: "c".repeat(32), b: b64(paddedBucket) })).status).toBe(200);

    const huge = new Uint8Array(1_200_001);
    const tooBig = await signedJson(idn, "/v1/alan/cover/put", { id: "b".repeat(32), b: b64(huge) });
    expect(tooBig.status).toBe(413);

    const unsigned = await SELF.fetch("https://kode-relay.test/v1/alan/cover/put", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-client": "3", "cf-ipcountry": "TR" },
      body: JSON.stringify({ id: "b".repeat(32), b: "YQ==" }),
    });
    expect(unsigned.status).toBe(401);
  });
});
