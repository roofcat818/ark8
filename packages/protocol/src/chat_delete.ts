import { sha256 } from '@noble/hashes/sha2.js';
import { bytesToHex, utf8 } from './bytes.js';
import { formatPin, normalizePin } from './pin.js';
import { MAX_RETENTION_MS } from './retention.js';

export interface ChatDeleteState {
  localDeleted: boolean;
  remoteDeleted: boolean;
}

export interface ChatDeleteOutcome {
  state: ChatDeleteState;
  wipeLocalMessages: boolean;
  sendDeleteRequest: boolean;
  fullWipe: boolean;
}

export function pairId(pinA: string, pinB: string): string {
  const [a, b] = [normalizePin(pinA), normalizePin(pinB)].sort();
  return `${a}:${b}`;
}

export function pairHash(pinA: string, pinB: string): string {
  return bytesToHex(sha256(utf8(`ARK8-Pair-v1|${pairId(pinA, pinB)}`)));
}

export function tombstoneHash(pinA: string, pinB: string): string {
  return bytesToHex(sha256(utf8(`ARK8-Tombstone-v1|${pairHash(pinA, pinB)}`)));
}

export function emptyDeleteState(): ChatDeleteState {
  return { localDeleted: false, remoteDeleted: false };
}

/** One participant deletes: wipe local messages immediately and notify the peer. */
export function applyLocalDelete(state: ChatDeleteState): ChatDeleteOutcome {
  const next = { localDeleted: true, remoteDeleted: state.remoteDeleted };
  return {
    state: next,
    wipeLocalMessages: true,
    sendDeleteRequest: true,
    fullWipe: next.localDeleted && next.remoteDeleted,
  };
}

/** Peer requested deletion. If we already deleted, this is a mutual wipe. */
export function applyRemoteDelete(state: ChatDeleteState): ChatDeleteOutcome {
  const next = { localDeleted: state.localDeleted, remoteDeleted: true };
  return {
    state: next,
    wipeLocalMessages: next.localDeleted,
    sendDeleteRequest: false,
    fullWipe: next.localDeleted && next.remoteDeleted,
  };
}

export function tombstoneExpired(createdAt: number, now = Date.now()): boolean {
  return now - createdAt >= MAX_RETENTION_MS;
}

export function formatPairPins(pinA: string, pinB: string): { a: string; b: string } {
  const [a, b] = [formatPin(pinA), formatPin(pinB)].sort();
  return { a: a!, b: b! };
}
