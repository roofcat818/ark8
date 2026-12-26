import '../models.dart';
import 'chat_delete.dart';
import 'nudge.dart';
import 'retention.dart';
import 'session.dart';

/// Encrypted-local-database semantics: 24h ceiling, disappearing timers, mutual wipe.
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
      chat.messages.removeWhere(
        (m) => isExpired(m.expiresAt, now) || isOlderThanMaxRetention(m.sentAt, now),
      );
    }
    chats.removeWhere((pin, chat) {
      final delete = deletes[pin];
      if (delete?.localDeleted == true) return chat.messages.isEmpty;
      return chat.messages.isEmpty && isOlderThanMaxRetention(chat.createdAt, now);
    });
    callLogs.removeWhere((c) => isOlderThanMaxRetention(c.createdAt, now));
    nudges.purge(now);
    sessionCreatedAt.removeWhere((pin, created) {
      if (isOlderThanMaxRetention(created, now)) {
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
