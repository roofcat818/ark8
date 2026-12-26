import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, it } from "node:test";
import { hexDecode } from "../src/crypto/bytes.js";
import { identityFromPrivate, inboxTokenHex, isInitiator, sharedSecret } from "../src/crypto/identity.js";
import { initializeRatchet, rootKey } from "../src/crypto/ratchet.js";
import { openPacket, sealPayload } from "../src/crypto/sealed.js";

interface Vector {
  aliceAgreementPriv: string;
  aliceSigningPriv: string;
  bobAgreementPriv: string;
  bobSigningPriv: string;
  sender: string;
  kind: string;
  body: string;
  blob: string;
  mailbox: string;
}

const fixtureDir = new URL("./fixtures/", import.meta.url);
const swiftFixture = new URL("./fixtures/swift-sealed.json", import.meta.url);

function openVector(vector: Vector) {
  const alice = identityFromPrivate(hexDecode(vector.aliceAgreementPriv), hexDecode(vector.aliceSigningPriv));
  const bob = identityFromPrivate(hexDecode(vector.bobAgreementPriv), hexDecode(vector.bobSigningPriv));
  const sender = vector.sender === "alice" ? alice : bob;
  const receiver = vector.sender === "alice" ? bob : alice;
  const secret = sharedSecret(receiver.agreementPrivate, sender.publicIdentity.agreement);
  const receiverInitiator = isInitiator(receiver.kodeID, sender.kodeID);
  const root = rootKey(
    secret,
    receiverInitiator ? receiver.kodeID : sender.kodeID,
    receiverInitiator ? sender.kodeID : receiver.kodeID,
  );
  const state = initializeRatchet(root, receiverInitiator);
  const opened = openPacket(Buffer.from(vector.blob, "base64"), state);
  assert.equal(opened.kind, vector.kind);
  assert.equal(Buffer.from(opened.body).toString("base64"), vector.body);
  assert.equal(opened.senderKodeID, sender.kodeID);
  assert.equal(inboxTokenHex(receiver.publicIdentity.agreement), vector.mailbox);
}

function swiftAvailable(): boolean {
  const probe = spawnSync("swift", ["--version"], { encoding: "utf8" });
  return probe.status === 0;
}

function runSwift(args: string[]) {
  const result = spawnSync("swift", ["run", "--package-path", "swift-interop", "kode-interop", ...args], {
    cwd: new URL("..", import.meta.url).pathname,
    encoding: "utf8",
    timeout: 180_000,
  });
  if (result.status !== 0) {
    throw new Error(result.stderr || result.stdout || "swift interop failed");
  }
  return result.stdout;
}

describe("Swift ↔ TypeScript sealed-sender interop", () => {
  it("decrypts a Swift KODECore envelope in TypeScript", () => {
    const vector = JSON.parse(readFileSync(swiftFixture, "utf8")) as Vector;
    openVector(vector);
  });

  it("round-trips live Swift and TypeScript envelopes when Swift is available", { skip: !swiftAvailable() }, () => {
    const dir = mkdtempSync(join(tmpdir(), "kode-interop-"));
    const swiftPath = join(dir, "swift.json");
    runSwift(["seal", swiftPath]);
    const swiftVector = JSON.parse(readFileSync(swiftPath, "utf8")) as Vector;
    openVector(swiftVector);

    const alice = identityFromPrivate(hexDecode(swiftVector.aliceAgreementPriv), hexDecode(swiftVector.aliceSigningPriv));
    const bob = identityFromPrivate(hexDecode(swiftVector.bobAgreementPriv), hexDecode(swiftVector.bobSigningPriv));
    const secret = sharedSecret(bob.agreementPrivate, alice.publicIdentity.agreement);
    const bobInitiator = isInitiator(bob.kodeID, alice.kodeID);
    const root = rootKey(
      secret,
      bobInitiator ? bob.kodeID : alice.kodeID,
      bobInitiator ? alice.kodeID : bob.kodeID,
    );
    const bobState = initializeRatchet(root, bobInitiator);
    const body = Buffer.from("ts-interop");
    const packet = sealPayload(
      {
        kind: "text",
        senderKodeID: bob.kodeID,
        senderAgreementPub: bob.publicIdentity.agreement,
        senderSigningPub: bob.publicIdentity.signing,
        body,
        sentAt: 1_700_000_000_000,
        messageID: "ts-1",
      },
      bobState,
      inboxTokenHex(alice.publicIdentity.agreement),
    );
    const tsVector: Vector = {
      ...swiftVector,
      sender: "bob",
      kind: "text",
      body: body.toString("base64"),
      blob: Buffer.from(packet.blob).toString("base64"),
      mailbox: inboxTokenHex(alice.publicIdentity.agreement),
    };
    const tsPath = join(dir, "ts.json");
    writeFileSync(tsPath, JSON.stringify(tsVector));
    const opened = runSwift(["open", tsPath]);
    assert.match(opened, /opened text/);
    assert.equal(existsSync(join(fixtureDir.pathname, "swift-sealed.json")), true);
  });
});
