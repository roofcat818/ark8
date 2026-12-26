class OutboxItem {
  OutboxItem({
    required this.id,
    required this.toPin,
    required this.blob,
    required this.createdAt,
    this.attempts = 0,
    this.status = 'queued',
    this.lastError,
  });

  final String id;
  final String toPin;
  final String blob;
  final int createdAt;
  int attempts;
  String status;
  String? lastError;

  Map<String, dynamic> toJson() => {
        'id': id,
        'toPin': toPin,
        'blob': blob,
        'createdAt': createdAt,
        'attempts': attempts,
        'status': status,
        'lastError': lastError,
      };

  factory OutboxItem.fromJson(Map<String, dynamic> j) => OutboxItem(
        id: j['id'] as String,
        toPin: j['toPin'] as String,
        blob: j['blob'] as String,
        createdAt: j['createdAt'] as int,
        attempts: j['attempts'] as int? ?? 0,
        status: j['status'] as String? ?? 'queued',
        lastError: j['lastError'] as String?,
      );
}

class OfflineOutbox {
  OfflineOutbox(this._items);
  final List<OutboxItem> _items;

  List<OutboxItem> get items => List.unmodifiable(_items);

  void enqueue(OutboxItem item) => _items.add(item);

  int purgeExpired([int? nowMs, int maxAgeMs = 8 * 86400000]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final before = _items.length;
    _items.removeWhere((i) => now - i.createdAt >= maxAgeMs);
    return before - _items.length;
  }

  List<OutboxItem> pending() =>
      _items.where((i) => i.status == 'queued' || i.status == 'failed' || i.status == 'sending').toList();

  void markSent(String id) => _items.removeWhere((i) => i.id == id);

  void markFailed(String id, String error) {
    for (final i in _items) {
      if (i.id == id) {
        i.status = 'failed';
        i.attempts += 1;
        i.lastError = error;
      }
    }
  }

  Future<({int sent, int failed})> flush(Future<void> Function(OutboxItem item) send) async {
    var sent = 0;
    var failed = 0;
    for (final item in List<OutboxItem>.from(pending())) {
      try {
        await send(item);
        markSent(item.id);
        sent += 1;
      } catch (e) {
        markFailed(item.id, e.toString());
        failed += 1;
      }
    }
    return (sent: sent, failed: failed);
  }

  List<Map<String, dynamic>> toJson() => _items.map((e) => e.toJson()).toList();

  factory OfflineOutbox.fromJson(List<dynamic> raw) =>
      OfflineOutbox(raw.map((e) => OutboxItem.fromJson(e as Map<String, dynamic>)).toList());
}
