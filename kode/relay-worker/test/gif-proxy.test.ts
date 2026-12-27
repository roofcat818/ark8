import { describe, expect, it } from "vitest";
import {
  isAllowedGifHost,
  isAllowedGifURL,
  proxiedGifURL,
  proxyGifFile,
  signGifSource,
  verifyGifSignature,
} from "../src/gif";
import type { Env } from "../src/env";

const env = { GIF_PROXY_SECRET: "gif-test-secret" } as Env;

describe("GIF proxy allowlist and signatures", () => {
  it("allows only GIPHY and KLIPY CDN hosts", () => {
    expect(isAllowedGifHost("media.giphy.com")).toBe(true);
    expect(isAllowedGifHost("media3.giphy.com")).toBe(true);
    expect(isAllowedGifHost("i.giphy.com")).toBe(true);
    expect(isAllowedGifHost("static.klipy.com")).toBe(true);
    expect(isAllowedGifHost("static2.klipy.com")).toBe(true);
    expect(isAllowedGifHost("giphy.com")).toBe(false);
    expect(isAllowedGifHost("evil.example")).toBe(false);
    expect(isAllowedGifHost("media.giphy.com.attacker.test")).toBe(false);
    expect(isAllowedGifURL("https://media.giphy.com/media/abc/giphy.gif")).not.toBeNull();
    expect(isAllowedGifURL("http://media.giphy.com/media/abc/giphy.gif")).toBeNull();
    expect(isAllowedGifURL("https://media.giphy.com:8443/media/abc/giphy.gif")).toBeNull();
    expect(isAllowedGifURL("https://user:pass@media.giphy.com/x.gif")).toBeNull();
  });

  it("rejects unsigned or foreign GIF proxy requests", async () => {
    const deniedHost = await proxyGifFile(
      env,
      new URL("https://kode-relay.test/v1/gif?src=https%3A%2F%2Fevil.example%2Fx.gif&exp=9999999999&sig=" + "ab".repeat(32)),
    );
    expect(deniedHost.status).toBe(400);

    const source = "https://media.giphy.com/media/abc/giphy.gif";
    const exp = Math.floor(Date.now() / 1000) + 60;
    const badSig = await proxyGifFile(
      env,
      new URL(`https://kode-relay.test/v1/gif?src=${encodeURIComponent(source)}&exp=${exp}&sig=${"00".repeat(32)}`),
    );
    expect(badSig.status).toBe(403);
  });

  it("streams an allowlisted GIF and enforces the size cap", async () => {
    const source = "https://media.giphy.com/media/abc/giphy.gif";
    const proxied = await proxiedGifURL(env, "https://kode-relay.test", source);
    expect(proxied.startsWith("https://kode-relay.test/v1/gif?")).toBe(true);
    const url = new URL(proxied);
    const bytes = new Uint8Array([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
    const ok = await proxyGifFile(env, url, async (input) => {
      expect(String(input)).toBe(source);
      return new Response(bytes, { status: 200, headers: { "content-type": "image/gif" } });
    });
    expect(ok.status).toBe(200);
    expect(ok.headers.get("content-type")).toBe("image/gif");
    expect(new Uint8Array(await ok.arrayBuffer())).toEqual(bytes);

    const hugeSource = "https://media.giphy.com/media/abc/huge.gif";
    const hugeURL = new URL(await proxiedGifURL(env, "https://kode-relay.test", hugeSource));
    const huge = await proxyGifFile(env, hugeURL, async () => {
      return new Response(new Uint8Array(8), {
        status: 200,
        headers: { "content-type": "image/gif", "content-length": String(7_000_000) },
      });
    });
    expect(huge.status).toBe(413);
  });

  it("verifies HMAC signatures for proxy URLs", async () => {
    const source = "https://i.giphy.com/abc.gif";
    const exp = Math.floor(Date.now() / 1000) + 30;
    const sig = await signGifSource("gif-test-secret", source, exp);
    expect(await verifyGifSignature("gif-test-secret", source, exp, sig)).toBe(true);
    expect(await verifyGifSignature("other", source, exp, sig)).toBe(false);
  });
});
