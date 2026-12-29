import { describe, expect, it, vi } from "vitest";
import worker, { parsePath } from "../src/index";

const env = {
  KODE_RELAY_BASE: "https://relay.test",
  KODE_LINK_BASE: "https://k.test",
};

describe("KODE short-link worker", () => {
  it("parses profile, Alan, and AASA paths", () => {
    expect(parsePath("/kaan_1")).toEqual({ kind: "profile", username: "kaan_1" });
    expect(parsePath("/a/ABCD1234")).toEqual({ kind: "alan", slug: "ABCD1234" });
    expect(parsePath("/a/MBY2QQ")).toEqual({ kind: "alan", slug: "MBY2QQ" });
    expect(parsePath("/.well-known/apple-app-site-association")).toEqual({ kind: "aasa" });
    expect(parsePath("/a/bad")).toBeNull();
  });

  it("serves AASA for the TestFlight app id", async () => {
    const res = await worker.fetch(new Request("https://k.test/.well-known/apple-app-site-association"), env);
    expect(res.status).toBe(200);
    const body = await res.json() as { applinks: { details: Array<{ appID: string; paths: string[] }> } };
    expect(body.applinks.details[0]?.appID).toBe("R2LHCCP78B.app.kode.messenger.R2LHCCP78B");
    expect(body.applinks.details[0]?.paths).toEqual(["NOT /gizlilik", "NOT /kvkk", "NOT /kosullar", "NOT /en/*", "/*", "/a/*"]);
  });

  it("renders a profile landing page with KODE’de aç", async () => {
    const res = await worker.fetch(new Request("https://k.test/kaan_1"), env);
    const html = await res.text();
    expect(res.status).toBe(200);
    expect(html).toContain("KODE’de aç");
    expect(html).toContain("kode://u/kaan_1");
    expect(html).toContain("#0B111C");
    expect(html).toContain("#22C55E");
  });

  it("resolves Alan invites through the relay peek route", async () => {
    const fetchMock = vi.fn(async () => new Response(JSON.stringify({ ok: true, exists: true }), { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);
    const res = await worker.fetch(new Request("https://k.test/a/ABCD1234"), env);
    expect(fetchMock).toHaveBeenCalledWith("https://relay.test/v1/public/alan/ABCD1234");
    expect(res.status).toBe(200);
    expect(await res.text()).toContain("kode://alan/ABCD1234");
    const short = await worker.fetch(new Request("https://k.test/a/MBY2QQ"), env);
    expect(fetchMock).toHaveBeenCalledWith("https://relay.test/v1/public/alan/MBY2QQ");
    expect(short.status).toBe(200);
    expect(await short.text()).toContain("kode://alan/MBY2QQ");
    vi.unstubAllGlobals();
  });
});
