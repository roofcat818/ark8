import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

describe("feed and user reports", () => {
  it("records feed post and story reports once per reporter", async () => {
    const author = await makeIdentity();
    const viewer = await makeIdentity();
    const id = "feedreportpost0001";
    const put = await signedJson(author, "/v1/feed/put", { id, kind: "post", b: "Y2lwaGVydGV4dA==" });
    if (put.status === 503) return;
    expect(put.status).toBe(200);
    expect((await signedJson(author, "/v1/world/report", { scope: "feed", id, reason: "spam" })).status).toBe(403);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "feed", id, reason: "nope" })).status).toBe(400);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "feed", id, reason: "taciz" })).status).toBe(200);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "feed", id, reason: "spam" })).status).toBe(409);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "feed", id: "feedreportmissing01", reason: "spam" })).status).toBe(404);

    const story = "feedreportstory001";
    expect((await signedJson(author, "/v1/feed/put", { id: story, kind: "story", b: "Y2lwaGVydGV4dA==" })).status).toBe(200);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "feed", id: story, reason: "uygunsuz" })).status).toBe(200);
  });

  it("records user reports and rejects unknown scopes", async () => {
    const author = await makeIdentity();
    const viewer = await makeIdentity();
    const target = await identityHex(author.publicKey);
    const res = await signedJson(viewer, "/v1/world/report", { scope: "user", id: target, reason: "diger" });
    if (res.status === 503) return;
    expect(res.status).toBe(200);
    expect((await signedJson(author, "/v1/world/report", { scope: "user", id: target, reason: "diger" })).status).toBe(403);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "user", id: "abc", reason: "diger" })).status).toBe(400);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "other", id: target, reason: "diger" })).status).toBe(400);
  });
});
