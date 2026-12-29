import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { isRetiredGifRoute } from "../src/gif";

describe("retired GIF proxy", () => {
  it("matches only the legacy GIF routes", () => {
    expect(isRetiredGifRoute("/v1/gifs")).toBe(true);
    expect(isRetiredGifRoute("/v1/gif")).toBe(true);
    expect(isRetiredGifRoute("/v1/gif/giphy/abc123/200.gif")).toBe(true);
    expect(isRetiredGifRoute("/v1/gift")).toBe(false);
    expect(isRetiredGifRoute("/health")).toBe(false);
  });

  it("answers 410 without proxying or redirecting", async () => {
    for (const path of ["/v1/gifs?q=cat", "/v1/gif?src=https%3A%2F%2Fmedia.giphy.com%2Fmedia%2Fabc%2F200.gif", "/v1/gif/giphy/abc123/200.gif"]) {
      const res = await SELF.fetch(`https://kode-relay.test${path}`, { headers: { "cf-ipcountry": "TR" }, redirect: "manual" });
      expect(res.status).toBe(410);
      expect(res.headers.get("location")).toBeNull();
      expect(((await res.json()) as { c: string }).c).toBe("gif_proxy_retired");
    }
  });
});
