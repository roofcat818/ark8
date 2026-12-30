import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";

describe("retired GIF proxy", () => {
  it("no longer serves the old GIF routes", async () => {
    for (const path of ["/v1/gifs?q=cat", "/v1/gif?src=https%3A%2F%2Fmedia.giphy.com%2Fmedia%2Fabc%2F200.gif", "/v1/gif/giphy/abc123/200.gif"]) {
      const res = await SELF.fetch(`https://kode-relay.test${path}`, { headers: { "cf-ipcountry": "TR" }, redirect: "manual" });
      expect(res.status).not.toBe(200);
      expect(res.status).not.toBe(410);
    }
  });
});
