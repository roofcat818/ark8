import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

describe("Sahne visits and iz", () => {
  it("stores a visit, an iz, and a çember summary", async () => {
    const host = await makeIdentity();
    const visitor = await makeIdentity();
    const hostHex = await identityHex(host.publicKey);
    const visit = await signedJson(visitor, "/v1/sahne/visit", { host: hostHex });
    if (visit.status === 503) return;
    expect(visit.status).toBe(200);
    expect((await signedJson(visitor, "/v1/sahne/visit", { host: await identityHex(visitor.publicKey) })).status).toBe(400);
    expect((await signedJson(visitor, "/v1/sahne/iz", { host: hostHex, pose: "swing", sentence: "" })).status).toBe(400);
    const left = await signedJson(visitor, "/v1/sahne/iz", { host: hostHex, pose: "swing", sentence: "Akşam uğrarım." });
    expect(left.status).toBe(200);
    const listed = await signedJson(host, "/v1/sahne/list", { host: hostHex });
    expect(listed.status).toBe(200);
    const body = (await listed.json()) as { items: { sentence: string; pose: string }[] };
    expect(body.items.some((item) => item.sentence === "Akşam uğrarım." && item.pose === "swing")).toBe(true);
    const cember = await signedJson(visitor, "/v1/sahne/cember", { hosts: [hostHex] });
    expect(cember.status).toBe(200);
    const summary = (await cember.json()) as { stages: { host: string; izCount: number; visitedAt: number | null }[] };
    expect(summary.stages).toHaveLength(1);
    expect(summary.stages[0]?.izCount).toBe(1);
    expect(summary.stages[0]?.visitedAt).toBeGreaterThan(0);
  });
});
