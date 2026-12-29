import { SELF } from "cloudflare:test";
import { GIF_PROXY_TTL_SEC } from "../src/constants";
import { describe, expect, it } from "vitest";
import {
  giphyApiKey,
  giphyStableURL,
  parseGiphyRoute,
  rewriteGifItems,
  searchGifs,
  serveGiphyMedia,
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

describe("stable GIPHY route", () => {
  const gif = new Uint8Array([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
  const route = (id: string, r = "200.gif") => new URL(`https://kode-relay.test/v1/gif/giphy/${id}/${r}`);

  it("validates ids and renditions", () => {
    expect(parseGiphyRoute("/v1/gif/giphy/abc123/200.gif")).toEqual({ id: "abc123", rendition: "200.gif" });
    expect(parseGiphyRoute("/v1/gif/giphy/abc123/200.webp")).not.toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy/abc123/200.mp4")).not.toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy/abc123/giphy.gif")).toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy/abc123/toString")).toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy/a%2Fb/200.gif")).toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy/a-b/200.gif")).toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy//200.gif")).toBeNull();
    expect(parseGiphyRoute("/v1/gif/giphy/abc/200.gif/x")).toBeNull();
    expect(parseGiphyRoute(`/v1/gif/giphy/${"a".repeat(65)}/200.gif`)).toBeNull();
  });

  it("fetches from media.giphy.com once and serves repeats from cache", async () => {
    let calls = 0;
    const upstream = async (input: RequestInfo | URL) => {
      calls++;
      expect(String(input)).toBe("https://media.giphy.com/media/cacheMe1/200.gif");
      return new Response(gif, { status: 200, headers: { "content-type": "image/gif" } });
    };
    const first = await serveGiphyMedia(route("cacheMe1"), upstream as typeof fetch);
    expect(first.status).toBe(200);
    expect(first.headers.get("content-type")).toBe("image/gif");
    expect(first.headers.get("cache-control")).toContain("public");
    expect(new Uint8Array(await first.arrayBuffer())).toEqual(gif);
    const second = await serveGiphyMedia(route("cacheMe1"), upstream as typeof fetch);
    expect(second.status).toBe(200);
    expect(calls).toBe(1);
  });

  it("maps upstream failures and rejects bad content", async () => {
    const reply = (body: BodyInit | null, status: number, headers: Record<string, string> = {}) =>
      (async () => new Response(body, { status, headers })) as unknown as typeof fetch;
    expect((await serveGiphyMedia(route("missing1"), reply(null, 404))).status).toBe(404);
    expect((await serveGiphyMedia(route("redir1"), reply(null, 302, { location: "https://evil.example/" }))).status).toBe(502);
    expect((await serveGiphyMedia(route("html1"), reply("<html>", 200, { "content-type": "text/html" }))).status).toBe(415);
    expect(
      (await serveGiphyMedia(route("huge1"), reply(gif, 200, { "content-type": "image/gif", "content-length": "7000000" }))).status,
    ).toBe(413);
  });

  it("is publicly reachable through the worker router", async () => {
    const res = await SELF.fetch("https://kode-relay.test/v1/gif/giphy/abc/evil.exe", {
      headers: { "cf-ipcountry": "TR", "cf-connecting-ip": "10.9.8.7" },
    });
    expect(res.status).toBe(400);
    expect(((await res.json()) as { c: string }).c).toBe("gif_route");
  });

  it("returns stable URLs for GIPHY search results and keeps KLIPY signed", async () => {
    const base = "https://kode-relay.test";
    const [g] = await rewriteGifItems(env, base, [
      { id: "Xy12", previewUrl: "https://media2.giphy.com/media/v1.abc/Xy12/200.gif", mp4Url: "https://media2.giphy.com/media/Xy12/giphy.mp4", title: "t" },
    ]);
    expect(g!.giphyId).toBe("Xy12");
    expect(g!.previewUrl).toBe(giphyStableURL(base, "Xy12"));
    expect(g!.stableUrl).toBe(`${base}/v1/gif/giphy/Xy12/200.gif`);
    expect(g!.mp4Url).toBe(`${base}/v1/gif/giphy/Xy12/200.mp4`);
    expect(g!.thumbUrl).toBe(`${base}/v1/gif/giphy/Xy12/100.webp`);

    const [k] = await rewriteGifItems(env, base, [
      { id: "123", previewUrl: "https://static.klipy.com/a.gif", mp4Url: "", title: "" },
    ]);
    expect(k!.previewUrl.startsWith(`${base}/v1/gif?`)).toBe(true);
    expect(k!.giphyId).toBeUndefined();
  });

  it("uses the GIPHY_API_KEY secret with a fallback", async () => {
    expect(giphyApiKey({ GIPHY_API_KEY: " secret-key " } as Env)).toBe("secret-key");
    expect(giphyApiKey({} as Env).length).toBeGreaterThan(0);
    let seen = "";
    await searchGifs({ GIPHY_API_KEY: "secret-key" } as Env, "kedi", (async (input: RequestInfo | URL) => {
      seen = String(input);
      return new Response(JSON.stringify({ data: [] }), { status: 200 });
    }) as typeof fetch);
    expect(new URL(seen).searchParams.get("api_key")).toBe("secret-key");
  });

  it("keeps legacy signed URLs valid for a week", () => {
    expect(GIF_PROXY_TTL_SEC).toBe(7 * 24 * 60 * 60);
  });
});
