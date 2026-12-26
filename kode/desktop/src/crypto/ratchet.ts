import { hkdf } from "@noble/hashes/hkdf";
import { hmac } from "@noble/hashes/hmac";
import { sha256 } from "@noble/hashes/sha256";
import { utf8 } from "./bytes.js";

export interface RatchetState {
  rootKey: Uint8Array;
  sendChain: Uint8Array;
  recvChain: Uint8Array;
  sendCount: number;
  recvCount: number;
  previousSendCount: number;
}

export function rootKey(shared: Uint8Array, initiatorID: string, responderID: string): Uint8Array {
  const ordered = [initiatorID, responderID].sort().join("|");
  return hkdf(sha256, shared, utf8("kode-root-salt-v1"), utf8(`kode-pairwise-root|${ordered}`), 32);
}

function kdf(key: Uint8Array, info: string): Uint8Array {
  return hmac(sha256, key, utf8(info));
}

export function initializeRatchet(root: Uint8Array, initiator: boolean): RatchetState {
  const sendInfo = initiator ? "kode-chain-a2b" : "kode-chain-b2a";
  const recvInfo = initiator ? "kode-chain-b2a" : "kode-chain-a2b";
  return {
    rootKey: root,
    sendChain: kdf(root, sendInfo),
    recvChain: kdf(root, recvInfo),
    sendCount: 0,
    recvCount: 0,
    previousSendCount: 0,
  };
}

export function nextSend(state: RatchetState): { n: number; pn: number; key: Uint8Array } {
  const key = kdf(state.sendChain, "kode-msg-key");
  state.sendChain = kdf(state.sendChain, "kode-chain-step");
  const header = { n: state.sendCount, pn: state.previousSendCount, key };
  state.sendCount += 1;
  return header;
}

export function nextRecv(state: RatchetState, n: number): Uint8Array {
  if (n < state.recvCount) throw new Error("ratchetDesync");
  let skipped = 0;
  while (state.recvCount < n) {
    state.recvChain = kdf(state.recvChain, "kode-chain-step");
    state.recvCount += 1;
    skipped += 1;
    if (skipped > 64) throw new Error("ratchetDesync");
  }
  const key = kdf(state.recvChain, "kode-msg-key");
  state.recvChain = kdf(state.recvChain, "kode-chain-step");
  state.recvCount += 1;
  return key;
}
