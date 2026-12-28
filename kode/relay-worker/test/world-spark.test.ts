import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

const JPEG = "/9j/2w==";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

type Id = Awaited<ReturnType<typeof makeIdentity>>;

async function putWorld(author: Id, id: string): Promise<number> {
  const put = await signedJson(author, "/v1/world/put", { id, name: "Ada", caption: "w", b: JPEG, acceptRules: true });
  return put.status;
}

async function score(author: Id) {
  const res = await signedJson(author, "/v1/score/get", {});
  expect(res.status).toBe(200);
  return (await res.json()) as { points: number; earned: number; fifths: number; earnedFifths: number; worldSparks: number };
}

describe("KODE World story Sparks", () => {
  it("counts 5 World Sparks as 1 point, keeps remainders after story deletion, and enforces Spark rules", async () => {
    const author = await makeIdentity();
    const authorHex = await identityHex(author.publicKey);
    const first = await putWorld(author, "worldsparkstory0001");
    if (first === 503) return;
    expect(first).toBe(200);
    expect(await putWorld(author, "worldsparkstory0002")).toBe(200);

    const self = await signedJson(author, "/v1/world/spark", { id: "worldsparkstory0001" });
    expect(self.status).toBe(403);
    expect(((await self.json()) as { c: string }).c).toBe("self_spark");

    const fans: Id[] = [];
    for (let i = 0; i < 7; i += 1) fans.push(await makeIdentity());
    // 3 Sparks on story 1, 4 on story 2 = 7 World Sparks.
    for (let i = 0; i < 3; i += 1) {
      const r = await signedJson(fans[i]!, "/v1/world/spark", { id: "worldsparkstory0001" });
      expect(r.status).toBe(200);
    }
    const dup = await signedJson(fans[0]!, "/v1/world/spark", { id: "worldsparkstory0001" });
    expect(dup.status).toBe(409);
    expect(((await dup.json()) as { c: string }).c).toBe("duplicate_spark");
    for (let i = 3; i < 7; i += 1) {
      expect((await signedJson(fans[i]!, "/v1/world/spark", { id: "worldsparkstory0002" })).status).toBe(200);
    }
    // Same fan may Spark a different story once.
    expect((await signedJson(fans[0]!, "/v1/world/spark", { id: "worldsparkstory0002" })).status).toBe(200);

    let s = await score(author);
    expect(s.worldSparks).toBe(8);
    expect(s.earnedFifths).toBe(8);
    expect(s.earned).toBe(1);
    expect(Number.isInteger(s.points)).toBe(true);

    const listed = await signedJson(fans[1]!, "/v1/world/list", { limit: 20 });
    const page = (await listed.json()) as { items: { id: string; sparkCount: number; sparkedByMe: boolean; isOwn?: boolean }[] };
    const row = page.items.find((item) => item.id === "worldsparkstory0001");
    expect(row?.sparkCount).toBe(3);
    expect(row?.sparkedByMe).toBe(true);
    expect(row?.isOwn).toBe(false);

    const authorListed = await signedJson(author, "/v1/world/list", { limit: 20 });
    const authorPage = (await authorListed.json()) as { items: { id: string; isOwn?: boolean }[] };
    const authorRow = authorPage.items.find((item) => item.id === "worldsparkstory0001");
    expect(authorRow?.isOwn).toBe(true);

    // Deleting the stories must not remove earned World Sparks.
    expect((await signedJson(author, "/v1/world/delete", { id: "worldsparkstory0001" })).status).toBe(200);
    expect((await signedJson(author, "/v1/world/delete", { id: "worldsparkstory0002" })).status).toBe(200);
    s = await score(author);
    expect(s.worldSparks).toBe(8);
    const gone = await signedJson(fans[2]!, "/v1/world/spark", { id: "worldsparkstory0001" });
    expect(gone.status).toBe(404);

    // Friends-feed Spark stays a full point: 1 feed + 8 world fifths = 13 fifths = 2 points + 3/5.
    expect((await signedJson(author, "/v1/feed/put", { id: "worldsparkfeedpost01", kind: "post", b: "Y2lwaGVydGV4dA==" })).status).toBe(200);
    expect((await signedJson(fans[0]!, "/v1/score/add", { author: authorHex, item: "worldsparkfeedpost01", kind: "spark" })).status).toBe(200);
    s = await score(author);
    expect(s.earnedFifths).toBe(13);
    expect(s.earned).toBe(2);

    // Store: balance reports whole points, fifths carry the remainder.
    const inv = await signedJson(author, "/v1/store/inventory", {});
    const store = (await inv.json()) as { balance: number; balanceFifths: number };
    expect(store.balance).toBe(2);
    expect(store.balanceFifths).toBe(13);
  });

  it("respects blocks and does not let fractional points be spent", async () => {
    const author = await makeIdentity();
    const authorHex = await identityHex(author.publicKey);
    const first = await putWorld(author, "worldsparkstory0101");
    if (first === 503) return;
    expect(first).toBe(200);
    const fan = await makeIdentity();
    const fanHex = await identityHex(fan.publicKey);
    expect((await signedJson(author, "/v1/world/block", { target: fanHex })).status).toBe(200);
    expect((await signedJson(fan, "/v1/world/spark", { id: "worldsparkstory0101" })).status).toBe(404);
    expect((await signedJson(author, "/v1/world/unblock", { target: fanHex })).status).toBe(200);
    expect((await signedJson(fan, "/v1/world/block", { target: authorHex })).status).toBe(200);
    expect((await signedJson(fan, "/v1/world/spark", { id: "worldsparkstory0101" })).status).toBe(404);
    expect((await signedJson(fan, "/v1/world/unblock", { target: authorHex })).status).toBe(200);

    for (let i = 0; i < 4; i += 1) {
      const f = i === 0 ? fan : await makeIdentity();
      expect((await signedJson(f, "/v1/world/spark", { id: "worldsparkstory0101" })).status).toBe(200);
    }
    const s = await score(author);
    expect(s.earnedFifths).toBe(4);
    expect(s.earned).toBe(0);
    const buy = await signedJson(author, "/v1/store/purchase", { item: "spark_avatar", requestId: "worldsparkreq01" });
    expect(buy.status).toBe(402);
    expect(((await buy.json()) as { c: string }).c).toBe("insufficient_sparks");
  });
});
