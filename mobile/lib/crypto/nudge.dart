import 'retention.dart';

/// Classic MSN-style nudge: at most 2 per chat in any rolling 24-hour window.
const nudgeLimitPerWindow = 2;
const nudgeWindowMs = maxRetentionMs;

class NudgeLedger {
  final Map<String, List<int>> sent = {};
  final Map<String, List<int>> received = {};

  List<int> _prune(List<int> stamps, int now) =>
      stamps.where((t) => now - t < nudgeWindowMs).toList();

  int remaining(String chatPin, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final used = _prune(sent[chatPin] ?? const [], now);
    sent[chatPin] = used;
    return (nudgeLimitPerWindow - used.length).clamp(0, nudgeLimitPerWindow);
  }

  String label(String chatPin, [int? nowMs]) => '${remaining(chatPin, nowMs)}/$nudgeLimitPerWindow';

  bool trySend(String chatPin, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if (remaining(chatPin, now) <= 0) return false;
    sent[chatPin] = [...(sent[chatPin] ?? const <int>[]), now];
    return true;
  }

  bool tryAccept(String chatPin, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final used = _prune(received[chatPin] ?? const [], now);
    if (used.length >= nudgeLimitPerWindow) {
      received[chatPin] = used;
      return false;
    }
    used.add(now);
    received[chatPin] = used;
    return true;
  }

  void purge([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    sent.removeWhere((pin, stamps) {
      final next = _prune(stamps, now);
      if (next.isEmpty) return true;
      sent[pin] = next;
      return false;
    });
    received.removeWhere((pin, stamps) {
      final next = _prune(stamps, now);
      if (next.isEmpty) return true;
      received[pin] = next;
      return false;
    });
  }

  void wipe(String chatPin) {
    sent.remove(chatPin);
    received.remove(chatPin);
  }

  Map<String, dynamic> toJson() => {
        'sent': sent,
        'received': received,
      };

  void loadJson(Map<String, dynamic>? raw) {
    sent
      ..clear()
      ..addAll(((raw?['sent'] as Map?) ?? {}).map(
            (k, v) => MapEntry(k as String, (v as List).map((e) => e as int).toList()),
          ));
    received
      ..clear()
      ..addAll(((raw?['received'] as Map?) ?? {}).map(
            (k, v) => MapEntry(k as String, (v as List).map((e) => e as int).toList()),
          ));
  }
}
