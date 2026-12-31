import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function directId(a: string, b: string): string {
  return a < b ? `d:${a}_${b}` : `d:${b}_${a}`;
}

const CIPHER = "c2VhbGVkLWhpc3RvcnktY2lwaGVy";

describe("encrypted chat history", () => {
  it("stores ciphertext, pages history, and catches up without exposing plaintext", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const aliceId = await identityHex(alice.publicKey);
    const bobId = await identityHex(bob.publicKey);
    const conversation = directId(aliceId, bobId);

    const sent = await signedJson(alice, "/v1/chat/send", {
      conversation,
      clientId: "msg-1",
      kind: "message",
      cipher: CIPHER,
    });
    expect(sent.status).toBe(200);
    const sentBody = (await sent.json()) as { ok: boolean; message: { id: string; cipher: string; seq: number } };
    expect(sentBody.ok).toBe(true);
    expect(sentBody.message.cipher).toBe(CIPHER);
    expect(JSON.stringify(sentBody)).not.toContain("selam");

    const dup = await signedJson(alice, "/v1/chat/send", {
      conversation,
      clientId: "msg-1",
      kind: "message",
      cipher: CIPHER,
    });
    expect(((await dup.json()) as { duplicate: boolean }).duplicate).toBe(true);

    for (let i = 2; i <= 3; i++) {
      const next = await signedJson(bob, "/v1/chat/send", {
        conversation,
        clientId: `msg-${i}`,
        kind: "message",
        cipher: CIPHER,
      });
      expect(next.status).toBe(200);
    }

    const history = await signedJson(bob, "/v1/chat/history", { conversation, limit: 2 });
    const page = (await history.json()) as { messages: Array<{ seq: number }>; hasMore: boolean };
    expect(page.messages).toHaveLength(2);
    expect(page.messages[0]!.seq).toBeGreaterThan(page.messages[1]!.seq);
    expect(page.hasMore).toBe(true);

    const catchup = await signedJson(alice, "/v1/chat/catchup", { conversation, afterSeq: 1 });
    const newer = (await catchup.json()) as { messages: Array<{ seq: number; clientId: string }> };
    expect(newer.messages.map((row) => row.clientId)).toEqual(["msg-2", "msg-3"]);

    const stranger = await makeIdentity();
    const denied = await signedJson(stranger, "/v1/chat/history", { conversation });
    expect(denied.status).toBe(403);
  });

  it("lets the author edit and delete, and keeps a tombstone", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const conversation = directId(await identityHex(alice.publicKey), await identityHex(bob.publicKey));
    const sent = await signedJson(alice, "/v1/chat/send", {
      conversation,
      clientId: "edit-1",
      kind: "message",
      cipher: CIPHER,
    });
    const id = ((await sent.json()) as { message: { id: string } }).message.id;

    const stolen = await signedJson(bob, "/v1/chat/edit", {
      conversation,
      id,
      cipher: "ZWRpdGVkLWNpcGhlci12YWx1ZQ",
    });
    expect(stolen.status).toBe(403);

    const edited = await signedJson(alice, "/v1/chat/edit", {
      conversation,
      id,
      cipher: "ZWRpdGVkLWNpcGhlci12YWx1ZQ",
    });
    expect(edited.status).toBe(200);

    const removed = await signedJson(alice, "/v1/chat/delete", { conversation, id });
    expect(removed.status).toBe(200);
    const history = await signedJson(bob, "/v1/chat/catchup", { conversation, afterSeq: 0 });
    const rows = ((await history.json()) as { messages: Array<{ id: string; deleted: boolean; cipher: string }> }).messages;
    const row = rows.find((item) => item.id === id);
    expect(row?.deleted).toBe(true);
    expect(row?.cipher).toBe("");
  });

  it("authorizes group and Alan rooms from circle membership and hides history after leave", async () => {
    const owner = await makeIdentity();
    const member = await makeIdentity();
    const outsider = await makeIdentity();
    const ownerId = await identityHex(owner.publicKey);
    const memberId = await identityHex(member.publicKey);
    const groupId = "grouphist1";
    const alanId = "alanhist01";
    const roomId = "roomhist01";

    expect(
      (
        await signedJson(owner, "/v1/circle/put", {
          id: groupId,
          kind: "group",
          owner: ownerId,
          members: [ownerId, memberId],
          slots: [],
        })
      ).status,
    ).toBe(200);
    expect(
      (
        await signedJson(owner, "/v1/circle/put", {
          id: alanId,
          kind: "alan",
          owner: ownerId,
          members: [ownerId, memberId],
          slots: [],
        })
      ).status,
    ).toBe(200);

    const groupConv = `g:${groupId}`;
    const alanConv = `a:${alanId}:${roomId}`;
    expect((await signedJson(member, "/v1/chat/send", { conversation: groupConv, clientId: "g1", kind: "message", cipher: CIPHER })).status).toBe(200);
    expect((await signedJson(member, "/v1/chat/send", { conversation: alanConv, clientId: "a1", kind: "reaction", cipher: CIPHER, targetId: "g1" })).status).toBe(200);
    expect((await signedJson(outsider, "/v1/chat/history", { conversation: groupConv })).status).toBe(403);

    const listed = await signedJson(member, "/v1/chat/conversations", {});
    const conversations = ((await listed.json()) as { conversations: string[] }).conversations;
    expect(conversations).toContain(groupConv);

    expect(
      (
        await signedJson(owner, "/v1/circle/put", {
          id: groupId,
          kind: "group",
          owner: ownerId,
          members: [ownerId],
          slots: [],
        })
      ).status,
    ).toBe(200);
    expect((await signedJson(member, "/v1/chat/history", { conversation: groupConv })).status).toBe(403);

    const pin = await signedJson(owner, "/v1/chat/pin", { conversation: alanConv, id: "missing" });
    expect(pin.status).toBe(404);
  });

  it("rejects a body that is not base64 ciphertext", async () => {
    const alice = await makeIdentity();
    const bob = await makeIdentity();
    const conversation = directId(await identityHex(alice.publicKey), await identityHex(bob.publicKey));
    const bad = await signedJson(alice, "/v1/chat/send", {
      conversation,
      clientId: "plain",
      kind: "message",
      cipher: "selam dünya",
    });
    expect(bad.status).toBe(400);
  });
});
