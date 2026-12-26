import {
  DEFAULT_DISAPPEAR_SECONDS,
  MAX_RETENTION_MS,
  MAX_UNREAD_RETENTION_MS,
  clampDisappearSeconds,
  expiresAtMs,
  isExpired,
  isLateOpen,
  isOlderThanMaxRetention,
  isOlderThanUnreadRetention,
  lateOpenWipeAtMs,
  unreadExpiresAtMs,
} from './retention.js';
import {
  applyLocalDelete,
  applyRemoteDelete,
  emptyDeleteState,
  type ChatDeleteState,
} from './chat_delete.js';
import { NudgeLedger } from './nudge.js';
import { isWinkId, winkLabel } from './wink.js';
import { isStickerId, stickerLabel } from './sticker.js';

export interface VaultMessage {
  id: string;
  chatPin: string;
  body: string;
  createdAt: number;
  expiresAt: number;
  unread: boolean;
  readAt?: number;
}

export interface VaultCallLog {
  id: string;
  chatPin: string;
  createdAt: number;
  expiresAt: number;
}

export interface VaultChat {
  pin: string;
  disappearSeconds: number;
  createdAt: number;
  lateOpenWipeAt?: number;
}

export interface VaultSession {
  peerPin: string;
  createdAt: number;
  state: Record<string, unknown>;
}

export interface VaultSnapshot {
  chats: VaultChat[];
  messages: VaultMessage[];
  sessions: VaultSession[];
  callLogs: VaultCallLog[];
  deletes: Record<string, ChatDeleteState>;
}

/**
 * In-memory model of the encrypted local database.
 * Enforces unread 8-day retention, 24h read retention, late-open 8-minute wipe, and mutual chat wipe.
 */
export class ClientVault {
  chats = new Map<string, VaultChat>();
  messages: VaultMessage[] = [];
  sessions = new Map<string, VaultSession>();
  callLogs: VaultCallLog[] = [];
  deletes = new Map<string, ChatDeleteState>();
  nudges = new NudgeLedger();

  ensureChat(pin: string, now = Date.now()): VaultChat {
    const existing = this.chats.get(pin);
    if (existing) return existing;
    const chat: VaultChat = { pin, disappearSeconds: DEFAULT_DISAPPEAR_SECONDS, createdAt: now };
    this.chats.set(pin, chat);
    if (!this.deletes.has(pin)) this.deletes.set(pin, emptyDeleteState());
    return chat;
  }

  setDisappear(pin: string, seconds: number): number {
    const chat = this.ensureChat(pin);
    chat.disappearSeconds = clampDisappearSeconds(seconds);
    return chat.disappearSeconds;
  }

  putSession(peerPin: string, state: Record<string, unknown>, now = Date.now()): void {
    this.sessions.set(peerPin, { peerPin, createdAt: now, state });
  }

  addMessage(chatPin: string, id: string, body: string, now = Date.now(), unread = false): VaultMessage {
    this.purge(now);
    const chat = this.ensureChat(chatPin, now);
    const msg: VaultMessage = {
      id,
      chatPin,
      body,
      createdAt: now,
      expiresAt: unread ? unreadExpiresAtMs(now) : expiresAtMs(now, chat.disappearSeconds),
      unread,
    };
    this.messages.push(msg);
    return msg;
  }

  markChatRead(chatPin: string, now = Date.now()): { lateOpen: boolean; wipeAt?: number } {
    this.purge(now);
    const chat = this.ensureChat(chatPin, now);
    let lateOpen = false;
    for (const msg of this.messages) {
      if (msg.chatPin !== chatPin || !msg.unread) continue;
      msg.unread = false;
      msg.readAt = now;
      if (isLateOpen(msg.createdAt, now)) {
        lateOpen = true;
      } else {
        msg.expiresAt = expiresAtMs(msg.createdAt, chat.disappearSeconds);
      }
    }
    if (lateOpen) {
      chat.lateOpenWipeAt = chat.lateOpenWipeAt ?? lateOpenWipeAtMs(now);
      for (const msg of this.messages) {
        if (msg.chatPin === chatPin) msg.expiresAt = Math.min(msg.expiresAt, chat.lateOpenWipeAt);
      }
    }
    this.purge(now);
    return { lateOpen, wipeAt: chat.lateOpenWipeAt };
  }

  addWink(chatPin: string, id: string, winkId: string, now = Date.now()): VaultMessage {
    if (!isWinkId(winkId)) throw new Error('unknown wink');
    return this.addMessage(chatPin, id, winkLabel(winkId), now);
  }

  addSticker(chatPin: string, id: string, stickerId: string, now = Date.now()): VaultMessage {
    if (!isStickerId(stickerId)) throw new Error('unknown sticker');
    return this.addMessage(chatPin, id, stickerLabel(stickerId), now);
  }

  addGif(chatPin: string, id: string, now = Date.now()): VaultMessage {
    return this.addMessage(chatPin, id, 'GIF', now);
  }

  addCallLog(chatPin: string, id: string, now = Date.now()): VaultCallLog {
    this.purge(now);
    const log: VaultCallLog = {
      id,
      chatPin,
      createdAt: now,
      expiresAt: now + MAX_RETENTION_MS,
    };
    this.callLogs.push(log);
    return log;
  }

  /** On-query expiry filtering plus a full sweep of every retained record. */
  purge(now = Date.now()): void {
    for (const chat of this.chats.values()) {
      if (chat.lateOpenWipeAt !== undefined && now >= chat.lateOpenWipeAt) {
        this.messages = this.messages.filter((m) => m.chatPin !== chat.pin);
        chat.lateOpenWipeAt = undefined;
      }
    }
    this.messages = this.messages.filter((m) => !isExpired(m.expiresAt, now));
    this.callLogs = this.callLogs.filter((c) => !isExpired(c.expiresAt, now) && !isOlderThanMaxRetention(c.createdAt, now));
    this.nudges.purge(now);
    for (const [pin, session] of [...this.sessions.entries()]) {
      if (now - session.createdAt >= MAX_UNREAD_RETENTION_MS) this.sessions.delete(pin);
    }
    for (const [pin, chat] of [...this.chats.entries()]) {
      const remaining = this.messages.some((m) => m.chatPin === pin);
      if (!remaining && isOlderThanUnreadRetention(chat.createdAt, now)) {
        this.chats.delete(pin);
      }
    }
  }

  readMessages(chatPin: string, now = Date.now()): VaultMessage[] {
    this.purge(now);
    return this.messages.filter((m) => m.chatPin === chatPin);
  }

  readMessage(id: string, now = Date.now()): VaultMessage | undefined {
    this.purge(now);
    return this.messages.find((m) => m.id === id);
  }

  readCallLogs(now = Date.now()): VaultCallLog[] {
    this.purge(now);
    return [...this.callLogs];
  }

  localDelete(chatPin: string): { sendDeleteRequest: boolean; fullWipe: boolean } {
    const state = this.deletes.get(chatPin) ?? emptyDeleteState();
    const outcome = applyLocalDelete(state);
    this.deletes.set(chatPin, outcome.state);
    this.messages = this.messages.filter((m) => m.chatPin !== chatPin);
    this.callLogs = this.callLogs.filter((c) => c.chatPin !== chatPin);
    this.chats.delete(chatPin);
    if (outcome.fullWipe) this.fullWipe(chatPin);
    return { sendDeleteRequest: outcome.sendDeleteRequest, fullWipe: outcome.fullWipe };
  }

  remoteDelete(chatPin: string): { fullWipe: boolean } {
    const state = this.deletes.get(chatPin) ?? emptyDeleteState();
    const outcome = applyRemoteDelete(state);
    this.deletes.set(chatPin, outcome.state);
    if (outcome.fullWipe) this.fullWipe(chatPin);
    return { fullWipe: outcome.fullWipe };
  }

  fullWipe(chatPin: string): void {
    this.messages = this.messages.filter((m) => m.chatPin !== chatPin);
    this.callLogs = this.callLogs.filter((c) => c.chatPin !== chatPin);
    this.chats.delete(chatPin);
    this.sessions.delete(chatPin);
    this.deletes.delete(chatPin);
    this.nudges.wipe(chatPin);
  }

  snapshot(): VaultSnapshot {
    return {
      chats: [...this.chats.values()],
      messages: [...this.messages],
      sessions: [...this.sessions.values()],
      callLogs: [...this.callLogs],
      deletes: Object.fromEntries(this.deletes),
    };
  }
}
