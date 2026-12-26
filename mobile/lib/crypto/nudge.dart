/// Testing window: nudges are unlimited on both sender and receiver.
const nudgeLimitPerWindow = 1 << 30;
const nudgeWindowMs = 86400000;
const nudgeUnlimited = true;

class NudgeLedger {
  final Map<String, List<int>> sent = {};
  final Map<String, List<int>> received = {};

  int remaining(String chatPin, [int? nowMs]) => nudgeLimitPerWindow;

  String label(String chatPin, [int? nowMs]) => '∞';

  bool trySend(String chatPin, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    sent[chatPin] = [...(sent[chatPin] ?? const <int>[]), now];
    return true;
  }

  bool tryAccept(String chatPin, [int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    received[chatPin] = [...(received[chatPin] ?? const <int>[]), now];
    return true;
  }

  void purge([int? nowMs]) {
    sent.clear();
    received.clear();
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
