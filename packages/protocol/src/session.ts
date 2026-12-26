import { bytesToB64, b64ToBytes, fromUtf8, utf8 } from './bytes.js';
import { padPayload, unpadPayload } from './pad.js';
import { type Identity } from './identity.js';
import { derivePin } from './pin.js';
import {
  initAlice,
  initBob,
  ratchetDecrypt,
  ratchetEncrypt,
  type EncryptedRatchetMessage,
  type RatchetState,
  serializeRatchet,
  deserializeRatchet,
} from './ratchet.js';
import {
  type LocalPreKeys,
  type PreKeyBundlePublic,
  type X3dhHeader,
  publicBundle,
  x3dhHeaderFromInit,
  x3dhInitiate,
  x3dhRespond,
} from './x3dh.js';

export type PayloadType =
  | 'text'
  | 'receipt'
  | 'ping'
  | 'screenshot'
  | 'disappear'
  | 'call_signal'
  | 'nearby_hello'
  | 'chat_delete_request'
  | 'nudge'
  | 'wink'
  | 'sticker'
  | 'gif'
  | 'voice_note'
  | 'photo'
  | 'video'
  | 'profile'
  | 'typing'
  | 'contact_request'
  | 'contact_accept'
  | 'contact_decline';

export interface InnerPayload {
  type: PayloadType;
  id: string;
  sentAt: number;
  body?: string;
  receipt?: 'delivered' | 'read';
  targetId?: string;
  disappearSeconds?: number | null;
  call?: Record<string, unknown>;
  mediaMime?: string;
  mediaB64?: string;
  characterId?: string;
  status?: string;
  statusText?: string;
  pin?: string;
  identitySignPub?: string;
  identityDhPub?: string;
  durationMs?: number;
  viewOnce?: boolean;
}

export interface SessionEnvelope {
  v: 1;
  kind: 'prekey' | 'msg';
  fromPin: string;
  toPin: string;
  x3dh?: X3dhHeader;
  ratchet: EncryptedRatchetMessage;
}

export interface SessionState {
  peerPin: string;
  associatedData: Uint8Array;
  ratchet: RatchetState;
  established: boolean;
}

export function startSessionAlice(
  alice: Identity,
  bundle: PreKeyBundlePublic,
): { session: SessionState; bobRatchetPub: Uint8Array; x3dh: X3dhHeader } {
  const init = x3dhInitiate(alice, bundle);
  const bobSpk = b64ToBytes(bundle.signedPreKey.pub);
  const ratchet = initAlice(init.sharedSecret, bobSpk);
  return {
    session: {
      peerPin: bundle.pin,
      associatedData: init.associatedData,
      ratchet,
      established: true,
    },
    bobRatchetPub: bobSpk,
    x3dh: x3dhHeaderFromInit(alice, init),
  };
}

export function startSessionBob(
  bob: Identity,
  local: LocalPreKeys,
  envelope: SessionEnvelope,
): SessionState {
  if (!envelope.x3dh) throw new Error('prekey envelope missing X3DH header');
  const opk = envelope.x3dh.oneTimePreKeyId !== undefined
    ? local.oneTime.find((k) => k.id === envelope.x3dh!.oneTimePreKeyId)
    : undefined;
  const resp = x3dhRespond(bob, local.signed, opk, envelope.x3dh);
  const pin = derivePin(resp.alice.signPub, resp.alice.dhPub);
  if (envelope.fromPin && envelope.fromPin !== pin) {
    throw new Error('sender PIN does not match identity keys');
  }
  return {
    peerPin: pin,
    associatedData: resp.associatedData,
    ratchet: initBob(resp.sharedSecret, local.signed.secretKey, local.signed.publicKey),
    established: true,
  };
}

export function encryptPayload(
  from: Identity,
  toPin: string,
  session: SessionState,
  payload: InnerPayload,
  x3dh?: X3dhHeader,
): SessionEnvelope {
  const ratchet = ratchetEncrypt(session.ratchet, padPayload(utf8(JSON.stringify(payload))), session.associatedData);
  return {
    v: 1,
    kind: x3dh ? 'prekey' : 'msg',
    fromPin: from.pin,
    toPin,
    x3dh,
    ratchet,
  };
}

export function decryptPayload(session: SessionState, envelope: SessionEnvelope): InnerPayload {
  const pt = unpadPayload(ratchetDecrypt(session.ratchet, envelope.ratchet, session.associatedData));
  return JSON.parse(fromUtf8(pt)) as InnerPayload;
}

export function serializeSession(session: SessionState): Record<string, unknown> {
  return {
    peerPin: session.peerPin,
    associatedData: bytesToB64(session.associatedData),
    ratchet: serializeRatchet(session.ratchet),
    established: session.established,
  };
}

export function deserializeSession(raw: Record<string, unknown>): SessionState {
  return {
    peerPin: String(raw.peerPin),
    associatedData: b64ToBytes(String(raw.associatedData)),
    ratchet: deserializeRatchet(raw.ratchet as Record<string, unknown>),
    established: Boolean(raw.established),
  };
}

export function bundleForPublish(identity: Identity, local: LocalPreKeys): {
  bundle: PreKeyBundlePublic;
  oneTimePublic: { id: number; pub: string }[];
} {
  return {
    bundle: publicBundle(identity, local.signed, local.oneTime[0]),
    oneTimePublic: local.oneTime.map((k) => ({ id: k.id, pub: bytesToB64(k.publicKey) })),
  };
}
