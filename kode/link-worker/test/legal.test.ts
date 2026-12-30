import { describe, expect, it } from "vitest";
import worker, { parsePath } from "../src/index";
import { LEGAL_DOCS, legalPath } from "../src/legal";

describe("legal pages", () => {
  it("serves every Turkish and English legal page", async () => {
    for (const path of ["/gizlilik", "/kvkk", "/kosullar", "/en/privacy", "/en/kvkk", "/en/terms"]) {
      const res = await worker.fetch(new Request(`https://k.test${path}`), {});
      expect(res.status).toBe(200);
      expect(res.headers.get("content-type")).toContain("text/html");
      const html = await res.text();
      expect(html).toContain(LEGAL_DOCS[path]!.title);
      expect(html).not.toContain("{{");
      expect(html).not.toContain("kode://u/");
    }
  });

  it("keeps legal roots out of profile links", async () => {
    expect(parsePath("/gizlilik")).toBeNull();
    expect(legalPath("/kvkk/")).toBe("/kvkk");
    expect(legalPath("/toString")).toBeNull();
    const head = await worker.fetch(new Request("https://k.test/kosullar", { method: "HEAD" }), {});
    expect(head.status).toBe(200);
    expect(await head.text()).toBe("");
  });

  it("states zero tolerance and the KLIPY disclosure", async () => {
    const terms = await (await worker.fetch(new Request("https://k.test/en/terms"), {})).text();
    expect(terms).toContain("zero tolerance for objectionable content and abusive users");
    const privacy = await (await worker.fetch(new Request("https://k.test/gizlilik"), {})).text();
    expect(privacy).toContain("KLIPY");
    expect(privacy).not.toContain("GIPHY");
  });
});
