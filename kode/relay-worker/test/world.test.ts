import { describe, expect, it } from "vitest";
import { WORLD_DAILY_LIMIT } from "../src/world";
import { makeIdentity, signedJson } from "./helpers";

const JPEG = "/9j/2w==";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function storyId(n: number): string {
  return `worldstoryid${String(n).padStart(6, "0")}`;
}

describe("KODE World stories", () => {
  it("requires rules, stores public stories, paginates, and lets the owner delete", async () => {
    const author = await makeIdentity();
    const viewer = await makeIdentity();
    const denied = await signedJson(author, "/v1/world/put", {
      id: storyId(1),
      name: "Ada",
      caption: "merhaba",
      b: JPEG,
    });
    if (denied.status === 503) {
      expect(((await denied.json()) as { c: string }).c).toBe("feed_unavailable");
      return;
    }
    expect(denied.status).toBe(403);
    expect(((await denied.json()) as { c: string }).c).toBe("world_rules_required");

    const put = await signedJson(author, "/v1/world/put", {
      id: storyId(1),
      name: "Ada",
      caption: "merhaba",
      b: JPEG,
      acceptRules: true,
    });
    expect(put.status).toBe(200);

    const listed = await signedJson(viewer, "/v1/world/list", { limit: 8 });
    expect(listed.status).toBe(200);
    const page = (await listed.json()) as { items: { id: string; caption: string }[] };
    expect(page.items.some((item) => item.id === storyId(1) && item.caption === "merhaba")).toBe(true);

    const got = await signedJson(viewer, "/v1/world/get", { id: storyId(1) });
    expect(got.status).toBe(200);
    expect(((await got.json()) as { b: string }).b).toBe(JPEG);

    const stolen = await signedJson(viewer, "/v1/world/delete", { id: storyId(1) });
    expect(stolen.status).toBe(403);

    const removed = await signedJson(author, "/v1/world/delete", { id: storyId(1) });
    expect(removed.status).toBe(200);
    const missing = await signedJson(viewer, "/v1/world/get", { id: storyId(1) });
    expect(missing.status).toBe(404);
  });

  it("enforces daily limit, unique reports, auto-hide, and blocks", async () => {
    const author = await makeIdentity();
    const first = await signedJson(author, "/v1/world/put", {
      id: storyId(20),
      name: "Ada",
      caption: "bir",
      b: JPEG,
      acceptRules: true,
    });
    if (first.status === 503) return;
    expect(first.status).toBe(200);

    for (let i = 1; i < WORLD_DAILY_LIMIT; i += 1) {
      const put = await signedJson(author, "/v1/world/put", {
        id: storyId(20 + i),
        name: "Ada",
        caption: "n",
        b: JPEG,
      });
      expect(put.status).toBe(200);
    }
    const overflow = await signedJson(author, "/v1/world/put", {
      id: storyId(40),
      name: "Ada",
      caption: "fazla",
      b: JPEG,
    });
    expect(overflow.status).toBe(429);

    const reporters = [await makeIdentity(), await makeIdentity(), await makeIdentity()];
    const target = storyId(20);
    const selfReport = await signedJson(author, "/v1/world/report", { id: target, reason: "spam" });
    expect(selfReport.status).toBe(403);
    const once = await signedJson(reporters[0]!, "/v1/world/report", { id: target, reason: "spam" });
    expect(once.status).toBe(200);
    const twice = await signedJson(reporters[0]!, "/v1/world/report", { id: target, reason: "taciz" });
    expect(twice.status).toBe(409);
    expect((await signedJson(reporters[1]!, "/v1/world/report", { id: target, reason: "uygunsuz" })).status).toBe(200);
    const third = await signedJson(reporters[2]!, "/v1/world/report", { id: target, reason: "diger" });
    expect(third.status).toBe(200);
    expect(((await third.json()) as { hidden: boolean }).hidden).toBe(true);
    const hidden = await signedJson(reporters[0]!, "/v1/world/get", { id: target });
    expect(hidden.status).toBe(404);

    const blocker = reporters[0]!;
    const authorHex = await identityHex(author.publicKey);
    const blocked = await signedJson(blocker, "/v1/world/block", { target: authorHex });
    expect(blocked.status).toBe(200);
    const listed = await signedJson(blocker, "/v1/world/blocks", {});
    expect(((await listed.json()) as { blocked: string[] }).blocked).toContain(authorHex);
    const visible = storyId(21);
    const seen = await signedJson(blocker, "/v1/world/get", { id: visible });
    expect(seen.status).toBe(404);
    const unblocked = await signedJson(blocker, "/v1/world/unblock", { target: authorHex });
    expect(unblocked.status).toBe(200);
    const restored = await signedJson(blocker, "/v1/world/get", { id: visible });
    expect(restored.status).toBe(200);
  });
});
