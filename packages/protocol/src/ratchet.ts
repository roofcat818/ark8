import { x25519 } from '@noble/curves/ed25519.js';
import { aeadDecrypt, aeadEncrypt } from './aead.js';
import { bytesToB64, bytesToHex, b64ToBytes, concat, utf8, wipe } from './bytes.js';
import { deriveAeadKey, kdfChain, kdfRoot } from './kdf.js';

const MAX_SKIP = 1000;
const MAX_SKIPPED_KEYS = 2000;

export interface RatchetHeader {
  dh: string;
  pn: number;
  n: number;
}

export interface RatchetState {
  dhsSk: Uint8Array;
  dhsPk: Uint8Array;
  dhrPk: Uint8Array | null;
  rk: Uint8Array;
  cks: Uint8Array | null;
  ckr: Uint8Array | null;
  ns: number;
  nr: number;
  pn: number;
  skipped: Record<string, string>;
}

export interface EncryptedRatchetMessage {
  header: RatchetHeader;
  ciphertext: string;
}

function skipKey(dhPub: Uint8Array, n: number): string {
  return `${bytesToHex(dhPub)}:${n}`;
}

function headerAad(header: RatchetHeader, associatedData: Uint8Array): Uint8Array {
  return concat(associatedData, utf8(JSON.stringify({ dh: header.dh, pn: header.pn, n: header.n })));
}

export function initAlice(sharedSecret: Uint8Array, bobRatchetPub: Uint8Array): RatchetState {
  const dhs = x25519.keygen();
  const dhOut = x25519.getSharedSecret(dhs.secretKey, bobRatchetPub);
  const { rootKey, chainKey } = kdfRoot(sharedSecret, dhOut);
  return {
    dhsSk: dhs.secretKey,
    dhsPk: dhs.publicKey,
    dhrPk: bobRatchetPub,
    rk: rootKey,
    cks: chainKey,
    ckr: null,
    ns: 0,
    nr: 0,
    pn: 0,
    skipped: {},
  };
}

export function initBob(sharedSecret: Uint8Array, bobSignedSecret: Uint8Array, bobSignedPub: Uint8Array): RatchetState {
  return {
    dhsSk: bobSignedSecret,
    dhsPk: bobSignedPub,
    dhrPk: null,
    rk: sharedSecret,
    cks: null,
    ckr: null,
    ns: 0,
    nr: 0,
    pn: 0,
    skipped: {},
  };
}

function skipMessageKeys(state: RatchetState, until: number): void {
  if (state.ckr === null || state.dhrPk === null) return;
  if (until - state.nr > MAX_SKIP) throw new Error('too many skipped messages');
  if (Object.keys(state.skipped).length + (until - state.nr) > MAX_SKIPPED_KEYS) {
    throw new Error('skipped message key map is full');
  }
  while (state.nr < until) {
    const prev = state.ckr;
    const { nextChainKey, messageKey } = kdfChain(state.ckr);
    state.skipped[skipKey(state.dhrPk, state.nr)] = bytesToB64(messageKey);
    wipe(messageKey);
    wipe(prev);
    state.ckr = nextChainKey;
    state.nr += 1;
  }
}

function dhRatchet(state: RatchetState, header: RatchetHeader): void {
  state.pn = state.ns;
  state.ns = 0;
  state.nr = 0;
  state.dhrPk = b64ToBytes(header.dh);
  const oldDhs = state.dhsSk;
  const oldRk = state.rk;
  const dhRecv = x25519.getSharedSecret(state.dhsSk, state.dhrPk);
  const recv = kdfRoot(state.rk, dhRecv);
  wipe(dhRecv);
  state.rk = recv.rootKey;
  state.ckr = recv.chainKey;
  const newDhs = x25519.keygen();
  state.dhsSk = newDhs.secretKey;
  state.dhsPk = newDhs.publicKey;
  wipe(oldDhs);
  const dhSend = x25519.getSharedSecret(state.dhsSk, state.dhrPk);
  const send = kdfRoot(state.rk, dhSend);
  wipe(dhSend);
  wipe(oldRk);
  state.rk = send.rootKey;
  state.cks = send.chainKey;
}

export function ratchetEncrypt(
  state: RatchetState,
  plaintext: Uint8Array,
  associatedData: Uint8Array,
): EncryptedRatchetMessage {
  if (!state.cks) throw new Error('sending chain is not initialized');
  const prev = state.cks;
  const { nextChainKey, messageKey } = kdfChain(state.cks);
  wipe(prev);
  state.cks = nextChainKey;
  const header: RatchetHeader = { dh: bytesToB64(state.dhsPk), pn: state.pn, n: state.ns };
  state.ns += 1;
  const aeadKey = deriveAeadKey(messageKey);
  const packed = aeadEncrypt(aeadKey, plaintext, headerAad(header, associatedData));
  wipe(messageKey);
  wipe(aeadKey);
  return { header, ciphertext: bytesToB64(packed) };
}

export function ratchetDecrypt(
  state: RatchetState,
  message: EncryptedRatchetMessage,
  associatedData: Uint8Array,
): Uint8Array {
  const headerDh = b64ToBytes(message.header.dh);
  const skippedId = skipKey(headerDh, message.header.n);
  const skipped = state.skipped[skippedId];
  if (skipped) {
    const mk = b64ToBytes(skipped);
    delete state.skipped[skippedId];
    const pt = aeadDecrypt(deriveAeadKey(mk), b64ToBytes(message.ciphertext), headerAad(message.header, associatedData));
    return pt;
  }

  if (state.dhrPk === null || !equalDh(state.dhrPk, headerDh)) {
    if (state.ckr !== null && state.dhrPk !== null) {
      skipMessageKeys(state, message.header.pn);
    }
    dhRatchet(state, message.header);
  }

  skipMessageKeys(state, message.header.n);
  if (!state.ckr) throw new Error('receiving chain is not initialized');
  const { nextChainKey, messageKey } = kdfChain(state.ckr);
  state.ckr = nextChainKey;
  state.nr += 1;
  return aeadDecrypt(
    deriveAeadKey(messageKey),
    b64ToBytes(message.ciphertext),
    headerAad(message.header, associatedData),
  );
}

function equalDh(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i]! ^ b[i]!;
  return d === 0;
}

export function serializeRatchet(state: RatchetState): Record<string, unknown> {
  return {
    dhsSk: bytesToB64(state.dhsSk),
    dhsPk: bytesToB64(state.dhsPk),
    dhrPk: state.dhrPk ? bytesToB64(state.dhrPk) : null,
    rk: bytesToB64(state.rk),
    cks: state.cks ? bytesToB64(state.cks) : null,
    ckr: state.ckr ? bytesToB64(state.ckr) : null,
    ns: state.ns,
    nr: state.nr,
    pn: state.pn,
    skipped: state.skipped,
  };
}

export function deserializeRatchet(raw: Record<string, unknown>): RatchetState {
  return {
    dhsSk: b64ToBytes(String(raw.dhsSk)),
    dhsPk: b64ToBytes(String(raw.dhsPk)),
    dhrPk: raw.dhrPk ? b64ToBytes(String(raw.dhrPk)) : null,
    rk: b64ToBytes(String(raw.rk)),
    cks: raw.cks ? b64ToBytes(String(raw.cks)) : null,
    ckr: raw.ckr ? b64ToBytes(String(raw.ckr)) : null,
    ns: Number(raw.ns),
    nr: Number(raw.nr),
    pn: Number(raw.pn),
    skipped: (raw.skipped as Record<string, string>) ?? {},
  };
}

export function cloneRatchet(state: RatchetState): RatchetState {
  return deserializeRatchet(serializeRatchet(state));
}
