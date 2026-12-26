import { ed25519, x25519 } from "@noble/curves/ed25519";
import { sha256 } from "@noble/hashes/sha256";
import { concatBytes, hexEncode, randomBytes, utf8 } from "./bytes.js";

export interface IdentityPublic {
  agreement: Uint8Array;
  signing: Uint8Array;
}

export interface LocalIdentity {
  agreementPrivate: Uint8Array;
  signingPrivate: Uint8Array;
  publicIdentity: IdentityPublic;
  kodeID: string;
}

export function generateIdentity(): LocalIdentity {
  return identityFromPrivate(randomBytes(32), randomBytes(32));
}

export function identityFromPrivate(agreementPrivate: Uint8Array, signingPrivate: Uint8Array): LocalIdentity {
  const publicIdentity = {
    agreement: x25519.getPublicKey(agreementPrivate),
    signing: ed25519.getPublicKey(signingPrivate),
  };
  return {
    agreementPrivate,
    signingPrivate,
    publicIdentity,
    kodeID: deriveKodeID(publicIdentity),
  };
}

export function deriveKodeID(identity: IdentityPublic): string {
  const digest = sha256(concatBytes(identity.agreement, identity.signing));
  const hex = hexEncode(digest).toUpperCase();
  return `KODE-${hex.slice(0, 4)}-${hex.slice(4, 8)}`;
}

export function inboxToken(agreementPublic: Uint8Array): Uint8Array {
  return sha256(concatBytes(utf8("kode-inbox-v2:"), agreementPublic));
}

export function inboxTokenHex(agreementPublic: Uint8Array): string {
  return hexEncode(inboxToken(agreementPublic));
}

export function sharedSecret(myAgreementPrivate: Uint8Array, theirAgreementPublic: Uint8Array): Uint8Array {
  return x25519.getSharedSecret(myAgreementPrivate, theirAgreementPublic);
}

export function isInitiator(localID: string, remoteID: string): boolean {
  return localID < remoteID;
}
