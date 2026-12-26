import { ed25519, x25519 } from '@noble/curves/ed25519.js';
import { sha256 } from '@noble/hashes/sha2.js';
import { bytesToB64, bytesToHex, b64ToBytes, concat, utf8 } from './bytes.js';
import { derivePin, encodeQrPayload, formatPin } from './pin.js';

export interface KeyPairX {
  secretKey: Uint8Array;
  publicKey: Uint8Array;
}

export interface Identity {
  sign: KeyPairX;
  dh: KeyPairX;
  pin: string;
}

export interface PublicIdentity {
  pin: string;
  signPub: Uint8Array;
  dhPub: Uint8Array;
}

export interface SerializedIdentity {
  signSk: string;
  signPk: string;
  dhSk: string;
  dhPk: string;
  pin: string;
}

export function generateIdentity(): Identity {
  const sign = ed25519.keygen();
  const dh = x25519.keygen();
  const pin = derivePin(sign.publicKey, dh.publicKey);
  return {
    sign: { secretKey: sign.secretKey, publicKey: sign.publicKey },
    dh: { secretKey: dh.secretKey, publicKey: dh.publicKey },
    pin,
  };
}

export function publicIdentity(id: Identity): PublicIdentity {
  return { pin: id.pin, signPub: id.sign.publicKey, dhPub: id.dh.publicKey };
}

export function serializeIdentity(id: Identity): SerializedIdentity {
  return {
    signSk: bytesToB64(id.sign.secretKey),
    signPk: bytesToB64(id.sign.publicKey),
    dhSk: bytesToB64(id.dh.secretKey),
    dhPk: bytesToB64(id.dh.publicKey),
    pin: id.pin,
  };
}

export function deserializeIdentity(s: SerializedIdentity): Identity {
  const signPk = b64ToBytes(s.signPk);
  const dhPk = b64ToBytes(s.dhPk);
  const pin = derivePin(signPk, dhPk);
  if (formatPin(s.pin) !== pin) throw new Error('stored PIN does not match identity keys');
  return {
    sign: { secretKey: b64ToBytes(s.signSk), publicKey: signPk },
    dh: { secretKey: b64ToBytes(s.dhSk), publicKey: dhPk },
    pin,
  };
}

export function identityQr(id: Identity): string {
  return encodeQrPayload(id.pin, bytesToB64(id.sign.publicKey), bytesToB64(id.dh.publicKey));
}

export function signBytes(id: Identity, message: Uint8Array): Uint8Array {
  return ed25519.sign(message, id.sign.secretKey);
}

export function verifyBytes(signPub: Uint8Array, message: Uint8Array, signature: Uint8Array): boolean {
  try {
    return ed25519.verify(signature, message, signPub);
  } catch {
    return false;
  }
}

export function signedPreKeyMessage(spkId: number, spkPub: Uint8Array): Uint8Array {
  const id = new Uint8Array(4);
  new DataView(id.buffer).setUint32(0, spkId >>> 0, false);
  return concat(utf8('ARK8-SPK-v1'), id, spkPub);
}

export function authChallengeMessage(pin: string, timestamp: number, nonceB64: string): Uint8Array {
  return utf8(`ARK8-AUTH-v2|WS|/v1/ws|${formatPin(pin)}|${timestamp}|${nonceB64}`);
}

export function aliasRegisterMessage(pin: string, aliasPin: string, timestamp: number): Uint8Array {
  return utf8(`ARK8-ALIAS-v1|${formatPin(pin)}|${formatPin(aliasPin)}|${timestamp}`);
}

export function bodyHashHex(body: string | Uint8Array): string {
  const bytes = typeof body === 'string' ? utf8(body) : body;
  return bytesToHex(sha256(bytes));
}

export function signedRequestMessage(
  method: string,
  path: string,
  timestamp: number,
  bodyHash: string,
): Uint8Array {
  return utf8(`ARK8-REQ-v1|${method.toUpperCase()}|${path}|${timestamp}|${bodyHash}`);
}
