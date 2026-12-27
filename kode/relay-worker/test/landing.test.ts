import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";

describe("invite landing and AASA", () => {
  it("serves the team apple-app-site-association", async () => {
    const response = await SELF.fetch("https://kode-relay.test/.well-known/apple-app-site-association");
    expect(response.status).toBe(200);
    const body = (await response.json()) as { applinks: { details: Array<{ appID: string }> } };
    expect(body.applinks.details[0]?.appID).toBe("R2LHCCP78B.app.kode.messenger.R2LHCCP78B");
  });

  it("serves a branded profile landing page", async () => {
    let response: Response | undefined;
    for (let attempt = 0; attempt < 4; attempt++) {
      try {
        response = await SELF.fetch("https://kode-relay.test/ali");
        if (response.status === 200) break;
      } catch (error) {
        if (!String(error).includes("invalidating this Durable Object") || attempt === 3) throw error;
      }
    }
    expect(response?.status).toBe(200);
    const html = await response!.text();
    expect(html).toContain("KODE’de aç");
    expect(html).toContain("Uygulama yüklü değil mi?");
    expect(html).toContain("kode://u/ali");
  });

  it("serves a branded invite landing page", async () => {
    const response = await SELF.fetch("https://kode-relay.test/a/ab12cd");
    expect(response.status).toBe(200);
    const html = await response.text();
    expect(html).toContain("KODE’de aç");
    expect(html).toContain("kode://a/ab12cd");
  });
});
