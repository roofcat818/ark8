import '../models.dart';
import 'chat_delete.dart';
import 'media.dart';
import 'nudge.dart';
import 'retention.dart';
import 'session.dart';

/// Encrypted-local-database semantics: 8-day unread, 24h read, 8-minute late-open wipe, mutual wipe.
class ClientVault {
  final Map<String, ChatThread> chats = {};
  final Map<String, Contact> contacts = {};
  final Map<String, SessionState> sessions = {};
  final Map<String, ChatDeleteState> deletes = {};
  final List<CallLog> callLogs = [];
  final Map<String, int> sessionCreatedAt = {};
  final NudgeLedger nudges = NudgeLedger();

  void purge([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    for (final chat in chats.values) {
      if (chat.lateOpenWipeAt != null && now >= chat.lateOpenWipeAt!) {
        chat.messages.clear();
        chat.lateOpenWipeAt = null;
      }
      for (final m in chat.messages) {
        if (isExpired(m.expiresAt, now) && isEphemeralMediaKind(m.kind)) {
          m.mediaB64 = null;
        }
      }
      chat.messages.removeWhere((m) => isExpired(m.expiresAt, now));
    }
    chats.removeWhere((pin, chat) {
      final delete = deletes[pin];
      if (delete?.localDeleted == true) return chat.messages.isEmpty;
      return chat.messages.isEmpty && isOlderThanUnreadRetention(chat.createdAt, now);
    });
    callLogs.removeWhere((c) => isOlderThanMaxRetention(c.createdAt, now));
    nudges.purge(now);
    sessionCreatedAt.removeWhere((pin, created) {
      if (now - created >= maxUnreadRetentionMs) {
        sessions.remove(pin);
        return true;
      }
      return false;
    });
  }

  List<ChatMessage> readMessages(String pin, [int? nowMs]) {
    purge(nowMs);
    return List<ChatMessage>.from(chats[pin]?.messages ?? const []);
  }

  /// Marks unread inbound messages read and applies the 24h / late-open rules.
  bool markChatRead(String pin, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    purge(now);
    final chat = chats[pin];
    if (chat == null) return false;
    var lateOpen = false;
    for (final m in chat.messages.where((m) => m.unread)) {
      m.status = 'read';
      m.readAt = now;
      if (isLateOpen(m.sentAt, now)) {
        lateOpen = true;
      } else {
        m.expiresAt = expiresAtMs(m.sentAt, chat.disappearSeconds);
      }
    }
    if (lateOpen) {
      chat.lateOpenWipeAt ??= lateOpenWipeAtMs(now);
      for (final m in chat.messages) {
        if (m.expiresAt > chat.lateOpenWipeAt!) m.expiresAt = chat.lateOpenWipeAt!;
      }
    }
    purge(now);
    return lateOpen;
  }

  ChatMessage? markVoiceListened(String pin, String id, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    purge(now);
    final chat = chats[pin];
    if (chat == null) return null;
    for (final m in chat.messages) {
      if (m.id != id || !isVoiceNoteKind(m.kind)) continue;
      if (m.consumedAt == null) {
        m.consumedAt = now;
        final wipeAt = now + lateOpenTtlMs;
        if (m.expiresAt > wipeAt) m.expiresAt = wipeAt;
      }
      return m;
    }
    return null;
  }

  /// Opens a view-once photo/video once. Media bytes are dropped immediately.
  ChatMessage? openViewOnce(String pin, String id, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    purge(now);
    final chat = chats[pin];
    if (chat == null) return null;
    for (final m in chat.messages) {
      if (m.id != id || !isViewOnceKind(m.kind)) continue;
      if (m.consumedAt != null || m.mediaB64 == null) return null;
      m.consumedAt = now;
      m.mediaB64 = null;
      m.viewOnce = true;
      final wipeAt = now + lateOpenTtlMs;
      if (m.expiresAt > wipeAt) m.expiresAt = wipeAt;
      return m;
    }
    return null;
  }

  ChatDeleteOutcome localDelete(String pin) {
    final state = deletes[pin] ?? ChatDeleteState();
    final outcome = applyLocalDelete(state);
    deletes[pin] = outcome.state;
    chats.remove(pin);
    callLogs.removeWhere((c) => c.chatPin == pin);
    if (outcome.fullWipe) fullWipe(pin);
    return outcome;
  }

  ChatDeleteOutcome remoteDelete(String pin) {
    final state = deletes[pin] ?? ChatDeleteState();
    final outcome = applyRemoteDelete(state);
    deletes[pin] = outcome.state;
    if (outcome.fullWipe) fullWipe(pin);
    return outcome;
  }

  void fullWipe(String pin) {
    chats.remove(pin);
    sessions.remove(pin);
    sessionCreatedAt.remove(pin);
    deletes.remove(pin);
    callLogs.removeWhere((c) => c.chatPin == pin);
    nudges.wipe(pin);
  }
}

class CallLog {
  CallLog({
    required this.id,
    required this.chatPin,
    required this.createdAt,
    required this.video,
    required this.outgoing,
  });
  final String id;
  final String chatPin;
  final int createdAt;
  final bool video;
  final bool outgoing;

  Map<String, dynamic> toJson() => {
        'id': id,
        'chatPin': chatPin,
        'createdAt': createdAt,
        'video': video,
        'outgoing': outgoing,
      };

  factory CallLog.fromJson(Map<String, dynamic> j) => CallLog(
        id: j['id'] as String,
        chatPin: j['chatPin'] as String,
        createdAt: j['createdAt'] as int,
        video: j['video'] as bool? ?? false,
        outgoing: j['outgoing'] as bool? ?? true,
      );
}
