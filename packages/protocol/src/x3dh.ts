import { x25519 } from '@noble/curves/ed25519.js';
import { bytesToB64, b64ToBytes, concat } from './bytes.js';
import {
  type Identity,
  type PublicIdentity,
  signedPreKeyMessage,
  signBytes,
  verifyBytes,
} from './identity.js';
import { x3dhMasterSecret } from './kdf.js';
import { derivePin, formatPin } from './pin.js';

const F = new Uint8Array(32).fill(0xff);

export interface SignedPreKey {
  id: number;
  secretKey: Uint8Array;
  publicKey: Uint8Array;
  signature: Uint8Array;
}

export interface OneTimePreKey {
  id: number;
  secretKey: Uint8Array;
  publicKey: Uint8Array;
}

export interface PreKeyBundlePublic {
  pin: string;
  identitySignPub: string;
  identityDhPub: string;
  signedPreKey: { id: number; pub: string; sig: string };
  oneTimePreKey?: { id: number; pub: string };
}

export interface LocalPreKeys {
  signed: SignedPreKey;
  oneTime: OneTimePreKey[];
}

export interface X3dhInitResult {
  sharedSecret: Uint8Array;
  associatedData: Uint8Array;
  ephemeralPub: Uint8Array;
  usedOneTimeId?: number;
  signedPreKeyId: number;
}

export interface X3dhHeader {
  identitySignPub: string;
  identityDhPub: string;
  ephemeralPub: string;
  signedPreKeyId: number;
  oneTimePreKeyId?: number;
}

export function generateSignedPreKey(identity: Identity, id: number): SignedPreKey {
  const kp = x25519.keygen();
  const signature = signBytes(identity, signedPreKeyMessage(id, kp.publicKey));
  return { id, secretKey: kp.secretKey, publicKey: kp.publicKey, signature };
}

export function generateOneTimePreKeys(startId: number, count: number): OneTimePreKey[] {
  const keys: OneTimePreKey[] = [];
  for (let i = 0; i < count; i++) {
    const kp = x25519.keygen();
    keys.push({ id: startId + i, secretKey: kp.secretKey, publicKey: kp.publicKey });
  }
  return keys;
}

export function generateLocalPreKeys(identity: Identity, oneTimeCount = 20): LocalPreKeys {
  return {
    signed: generateSignedPreKey(identity, 1),
    oneTime: generateOneTimePreKeys(1, oneTimeCount),
  };
}

export function publicBundle(
  identity: Identity,
  signed: SignedPreKey,
  oneTime?: OneTimePreKey,
): PreKeyBundlePublic {
  return {
    pin: identity.pin,
    identitySignPub: bytesToB64(identity.sign.publicKey),
    identityDhPub: bytesToB64(identity.dh.publicKey),
    signedPreKey: {
      id: signed.id,
      pub: bytesToB64(signed.publicKey),
      sig: bytesToB64(signed.signature),
    },
    oneTimePreKey: oneTime
      ? { id: oneTime.id, pub: bytesToB64(oneTime.publicKey) }
      : undefined,
  };
}

export function verifyBundle(bundle: PreKeyBundlePublic): void {
  const signPub = b64ToBytes(bundle.identitySignPub);
  const dhPub = b64ToBytes(bundle.identityDhPub);
  const spkPub = b64ToBytes(bundle.signedPreKey.pub);
  const sig = b64ToBytes(bundle.signedPreKey.sig);
  const ok = verifyBytes(signPub, signedPreKeyMessage(bundle.signedPreKey.id, spkPub), sig);
  if (!ok) throw new Error('signed pre-key signature is invalid');
  if (formatPin(bundle.pin) !== derivePin(signPub, dhPub)) {
    throw new Error('bundle PIN does not match identity keys');
  }
}

export function x3dhInitiate(alice: Identity, bundle: PreKeyBundlePublic): X3dhInitResult {
  verifyBundle(bundle);
  const ikB = b64ToBytes(bundle.identityDhPub);
  const spkB = b64ToBytes(bundle.signedPreKey.pub);
  const eph = x25519.keygen();

  const dh1 = x25519.getSharedSecret(alice.dh.secretKey, spkB);
  const dh2 = x25519.getSharedSecret(eph.secretKey, ikB);
  const dh3 = x25519.getSharedSecret(eph.secretKey, spkB);
  const parts = [F, dh1, dh2, dh3];
  let usedOneTimeId: number | undefined;
  if (bundle.oneTimePreKey) {
    const opk = b64ToBytes(bundle.oneTimePreKey.pub);
    parts.push(x25519.getSharedSecret(eph.secretKey, opk));
    usedOneTimeId = bundle.oneTimePreKey.id;
  }
  const sharedSecret = x3dhMasterSecret(concat(...parts));
  const associatedData = concat(alice.dh.publicKey, ikB);
  return {
    sharedSecret,
    associatedData,
    ephemeralPub: eph.publicKey,
    usedOneTimeId,
    signedPreKeyId: bundle.signedPreKey.id,
  };
}

export function x3dhRespond(
  bob: Identity,
  bobSigned: SignedPreKey,
  bobOneTime: OneTimePreKey | undefined,
  header: X3dhHeader,
): { sharedSecret: Uint8Array; associatedData: Uint8Array; alice: PublicIdentity } {
  if (header.signedPreKeyId !== bobSigned.id) {
    throw new Error('unknown signed pre-key id');
  }
  if (header.oneTimePreKeyId !== undefined) {
    if (!bobOneTime || bobOneTime.id !== header.oneTimePreKeyId) {
      throw new Error('unknown one-time pre-key id');
    }
  }
  const aliceDh = b64ToBytes(header.identityDhPub);
  const aliceSign = b64ToBytes(header.identitySignPub);
  const eph = b64ToBytes(header.ephemeralPub);

  const dh1 = x25519.getSharedSecret(bobSigned.secretKey, aliceDh);
  const dh2 = x25519.getSharedSecret(bob.dh.secretKey, eph);
  const dh3 = x25519.getSharedSecret(bobSigned.secretKey, eph);
  const parts = [F, dh1, dh2, dh3];
  if (header.oneTimePreKeyId !== undefined && bobOneTime) {
    parts.push(x25519.getSharedSecret(bobOneTime.secretKey, eph));
  }
  const sharedSecret = x3dhMasterSecret(concat(...parts));
  const associatedData = concat(aliceDh, bob.dh.publicKey);
  return {
    sharedSecret,
    associatedData,
    alice: {
      pin: '',
      signPub: aliceSign,
      dhPub: aliceDh,
    },
  };
}

export function x3dhHeaderFromInit(
  alice: Identity,
  init: X3dhInitResult,
): X3dhHeader {
  return {
    identitySignPub: bytesToB64(alice.sign.publicKey),
    identityDhPub: bytesToB64(alice.dh.publicKey),
    ephemeralPub: bytesToB64(init.ephemeralPub),
    signedPreKeyId: init.signedPreKeyId,
    oneTimePreKeyId: init.usedOneTimeId,
  };
}
