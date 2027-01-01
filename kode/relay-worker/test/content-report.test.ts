import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

describe("user reports", () => {
  it("records user reports and rejects retired scopes", async () => {
    const author = await makeIdentity();
    const viewer = await makeIdentity();
    const target = await identityHex(author.publicKey);
    const res = await signedJson(viewer, "/v1/report", { scope: "user", id: target, reason: "diger" });
    if (res.status === 503) return;
    expect(res.status).toBe(200);
    expect((await signedJson(viewer, "/v1/report", { scope: "user", id: target, reason: "spam" })).status).toBe(409);
    expect((await signedJson(author, "/v1/report", { scope: "user", id: target, reason: "diger" })).status).toBe(403);
    expect((await signedJson(viewer, "/v1/report", { scope: "user", id: "abc", reason: "diger" })).status).toBe(400);
    expect((await signedJson(viewer, "/v1/report", { scope: "user", id: target, reason: "nope" })).status).toBe(400);
    expect((await signedJson(viewer, "/v1/report", { scope: "feed", id: target, reason: "diger" })).status).toBe(400);
    expect((await signedJson(viewer, "/v1/report", { scope: "world", id: target, reason: "diger" })).status).toBe(400);
    expect((await signedJson(viewer, "/v1/world/report", { scope: "user", id: target, reason: "diger" })).status).toBe(404);
  });
});
