import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import { b64, makeIdentity, paddedBlob, signedJson } from "./helpers";

describe("public short-link compatibility", () => {
  it("keeps old /l/ hosts and AASA working", async () => {
    const page = await SELF.fetch("https://kode-relay.test/l/alan/ABCD1234");
    expect(page.status).toBe(200);
    expect(await page.text()).toContain("kode://alan/ABCD1234");
    const aasa = await SELF.fetch("https://kode-relay.test/.well-known/apple-app-site-association");
    expect(aasa.status).toBe(200);
    const body = await aasa.json() as { applinks: { details: Array<{ paths: string[] }> } };
    expect(body.applinks.details[0]?.paths).toContain("/l/*");
  });

  it("peeks Alan invite existence without consuming the card", async () => {
    const owner = await makeIdentity();
    const slotBytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("ABCD1234"));
    const slot = [...new Uint8Array(slotBytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
    const put = await signedJson(owner, "/v1/alan/put", { s: slot, b: b64(paddedBlob(4096)) });
    expect(put.status).toBe(200);
    const peek = await SELF.fetch("https://kode-relay.test/v1/public/alan/ABCD1234");
    expect(peek.status).toBe(200);
    expect(await peek.json()).toEqual({ ok: true, exists: true });
    const take = await signedJson(owner, "/v1/alan/take", { s: slot });
    expect(take.status).toBe(200);
  });

  it("peeks a 6-character Alan invite code", async () => {
    const owner = await makeIdentity();
    const slotBytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("MBY2QQ"));
    const slot = [...new Uint8Array(slotBytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
    const put = await signedJson(owner, "/v1/alan/put", { s: slot, b: b64(paddedBlob(4096)) });
    expect(put.status).toBe(200);
    const peek = await SELF.fetch("https://kode-relay.test/v1/public/alan/MBY2QQ");
    expect(peek.status).toBe(200);
    expect(await peek.json()).toEqual({ ok: true, exists: true });
    const tooShort = await SELF.fetch("https://kode-relay.test/v1/public/alan/ABC");
    expect(tooShort.status).toBe(400);
  });
});
