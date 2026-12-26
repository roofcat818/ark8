import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { generateIdentity, inboxTokenHex, isInitiator, sharedSecret } from "../src/crypto/identity.js";
import { initializeRatchet, rootKey } from "../src/crypto/ratchet.js";
import { openPacket, sealPayload } from "../src/crypto/sealed.js";
import { generateMeetCode, meetSlotToken, normalizeMeetCode, openHandshake, sealHandshake } from "../src/crypto/meet.js";
import { convertMsn, decodeVideoNote, encodeVideoNote, maskProfile } from "../src/crypto/social.js";
import { pad, unpad } from "../src/crypto/padding.js";

describe("KODE desktop crypto", () => {
  it("derives a stable inbox token and pairwise session", () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    assert.equal(inboxTokenHex(alice.publicIdentity.agreement).length, 64);
    assert.equal(inboxTokenHex(alice.publicIdentity.agreement), inboxTokenHex(alice.publicIdentity.agreement));
    const secretA = sharedSecret(alice.agreementPrivate, bob.publicIdentity.agreement);
    const secretB = sharedSecret(bob.agreementPrivate, alice.publicIdentity.agreement);
    assert.deepEqual(Buffer.from(secretA), Buffer.from(secretB));
    assert.equal(isInitiator(alice.kodeID, bob.kodeID), alice.kodeID < bob.kodeID);
  });

  it("round-trips a sealed text payload between two ratchets", () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const secret = sharedSecret(alice.agreementPrivate, bob.publicIdentity.agreement);
    const aliceInitiator = isInitiator(alice.kodeID, bob.kodeID);
    const root = rootKey(secret, aliceInitiator ? alice.kodeID : bob.kodeID, aliceInitiator ? bob.kodeID : alice.kodeID);
    const aliceState = initializeRatchet(root, aliceInitiator);
    const bobState = initializeRatchet(root, !aliceInitiator);
    const packet = sealPayload(
      {
        kind: "text",
        senderKodeID: alice.kodeID,
        senderAgreementPub: alice.publicIdentity.agreement,
        senderSigningPub: alice.publicIdentity.signing,
        body: new TextEncoder().encode("merhaba"),
        sentAt: Date.now(),
        messageID: "m1",
      },
      aliceState,
      inboxTokenHex(bob.publicIdentity.agreement),
    );
    assert.ok([4096, 16384, 65536, 524288, 1048576, 2097152, 4194304].includes(packet.blob.length));
    const opened = openPacket(packet.blob, bobState);
    assert.equal(opened.kind, "text");
    assert.equal(new TextDecoder().decode(opened.body), "merhaba");
    assert.equal(opened.messageID, "m1");
  });

  it("pads handshake cards and masks profile privacy", () => {
    const alice = generateIdentity();
    const blob = sealHandshake({
      kodeID: alice.kodeID,
      displayName: "Ayşe",
      avatarStyle: "woman",
      agreementPub: alice.publicIdentity.agreement,
      signingPub: alice.publicIdentity.signing,
      inboxToken: inboxTokenHex(alice.publicIdentity.agreement),
      bio: "Güvenlik için KODE",
      presence: "available",
      avatarHidden: false,
      aboutHidden: false,
    });
    const opened = openHandshake(blob);
    assert.equal(opened.displayName, "Ayşe");
    assert.equal(opened.bio, "Güvenlik için KODE");
    const masked = maskProfile({
      displayName: "Ayşe",
      bio: "Güvenlik için KODE",
      presence: "available",
      avatarStyle: "woman",
      shareAvatar: false,
      shareAbout: false,
    });
    assert.equal(masked.avatarHidden, true);
    assert.equal(masked.bio, undefined);
    assert.equal(normalizeMeetCode("kode://meet/kizil-482-kurt"), "KIZIL-482-KURT");
    assert.equal(meetSlotToken("KIZIL-482-KURT").length, 64);
    assert.match(generateMeetCode(), /^[A-Z]+-\d{3}-[A-Z]+$/);
  });

  it("encodes video notes and MSN shortcuts", () => {
    const wire = encodeVideoNote(true, 4.2, Uint8Array.from([1, 2, 3, 4]));
    const decoded = decodeVideoNote(wire);
    assert.equal(decoded?.viewOnce, true);
    assert.equal(decoded?.duration, 4.2);
    assert.deepEqual(Array.from(decoded?.mp4 ?? []), [1, 2, 3, 4]);
    assert.equal(convertMsn("selam :D <3"), "selam 😃 ❤️");
    const padded = pad(new TextEncoder().encode("kode"));
    assert.equal(padded.length, 4096);
    assert.equal(new TextDecoder().decode(unpad(padded)), "kode");
  });
});
