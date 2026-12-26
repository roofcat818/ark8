class Contact {
  Contact({
    required this.pin,
    required this.signPub,
    required this.dhPub,
    this.displayName,
    this.verified = false,
    this.characterId,
    this.photoB64,
    this.status,
    this.statusText,
    this.linkStatus = 'accepted',
    this.nameCustomized = false,
    this.chatTheme,
  });

  final String pin;
  final String signPub;
  final String dhPub;
  String? displayName;
  bool verified;
  String? characterId;
  String? photoB64;
  String? status;
  String? statusText;
  String linkStatus; // accepted | pending_outgoing | pending_incoming
  bool nameCustomized;
  String? chatTheme;

  bool get accepted => linkStatus == 'accepted';
  bool get pendingOutgoing => linkStatus == 'pending_outgoing';
  bool get pendingIncoming => linkStatus == 'pending_incoming';

  String get label => (displayName != null && displayName!.trim().isNotEmpty) ? displayName! : pin;

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'signPub': signPub,
        'dhPub': dhPub,
        'displayName': displayName,
        'verified': verified,
        'linkStatus': linkStatus,
        'nameCustomized': nameCustomized,
        if (chatTheme != null) 'chatTheme': chatTheme,
        if (characterId != null) 'characterId': characterId,
        if (photoB64 != null) 'photoB64': photoB64,
        if (status != null) 'status': status,
        if (statusText != null) 'statusText': statusText,
      };

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        pin: j['pin'] as String,
        signPub: j['signPub'] as String,
        dhPub: j['dhPub'] as String,
        displayName: j['displayName'] as String?,
        verified: j['verified'] as bool? ?? false,
        characterId: j['characterId'] as String?,
        photoB64: j['photoB64'] as String?,
        status: j['status'] as String?,
        statusText: j['statusText'] as String?,
        linkStatus: j['linkStatus'] as String? ?? 'accepted',
        nameCustomized: j['nameCustomized'] as bool? ?? false,
        chatTheme: j['chatTheme'] as String?,
      );
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.chatPin,
    required this.outgoing,
    required this.body,
    required this.sentAt,
    this.status = 'sending',
    this.kind = 'text',
    this.mediaB64,
    this.mediaMime,
    this.characterId,
    this.readAt,
    this.consumedAt,
    this.viewOnce = false,
    this.durationMs,
    int? expiresAt,
  }) : expiresAt = expiresAt ?? (sentAt + 86400000);

  final String id;
  final String chatPin;
  final bool outgoing;
  final String body;
  final int sentAt;
  String status; // sending | sent | delivered | read | failed
  final String kind; // text | ping | system | screenshot | nudge | wink | sticker | gif | voice_note | photo | video
  String? mediaB64;
  final String? mediaMime;
  final String? characterId;
  int? readAt;
  int? consumedAt;
  bool viewOnce;
  int? durationMs;
  int expiresAt;

  bool get unread => !outgoing && status != 'read';
  bool get viewOnceSpent => viewOnce && consumedAt != null;
  bool get mediaCountingDown => consumedAt != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'chatPin': chatPin,
        'outgoing': outgoing,
        'body': body,
        'sentAt': sentAt,
        'status': status,
        'kind': kind,
        'expiresAt': expiresAt,
        if (mediaB64 != null) 'mediaB64': mediaB64,
        if (mediaMime != null) 'mediaMime': mediaMime,
        if (characterId != null) 'characterId': characterId,
        if (readAt != null) 'readAt': readAt,
        if (consumedAt != null) 'consumedAt': consumedAt,
        if (viewOnce) 'viewOnce': true,
        if (durationMs != null) 'durationMs': durationMs,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] as String,
        chatPin: j['chatPin'] as String,
        outgoing: j['outgoing'] as bool,
        body: j['body'] as String,
        sentAt: j['sentAt'] as int,
        status: j['status'] as String? ?? 'sent',
        kind: j['kind'] as String? ?? 'text',
        expiresAt: j['expiresAt'] as int?,
        mediaB64: j['mediaB64'] as String?,
        mediaMime: j['mediaMime'] as String?,
        characterId: j['characterId'] as String?,
        readAt: j['readAt'] as int?,
        consumedAt: j['consumedAt'] as int?,
        viewOnce: j['viewOnce'] as bool? ?? (j['kind'] == 'photo' || j['kind'] == 'video'),
        durationMs: j['durationMs'] as int?,
      );
}

class ChatThread {
  ChatThread({
    required this.pin,
    this.disappearSeconds = 86400,
    List<ChatMessage>? messages,
    int? createdAt,
    this.lateOpenWipeAt,
  })  : messages = messages ?? [],
        createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  final String pin;
  int disappearSeconds;
  final int createdAt;
  int? lateOpenWipeAt;
  final List<ChatMessage> messages;

  ChatMessage? get last => messages.isEmpty ? null : messages.last;

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'disappearSeconds': disappearSeconds,
        'createdAt': createdAt,
        if (lateOpenWipeAt != null) 'lateOpenWipeAt': lateOpenWipeAt,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatThread.fromJson(Map<String, dynamic> j) => ChatThread(
        pin: j['pin'] as String,
        disappearSeconds: j['disappearSeconds'] as int? ?? 86400,
        createdAt: j['createdAt'] as int?,
        lateOpenWipeAt: j['lateOpenWipeAt'] as int?,
        messages: (j['messages'] as List? ?? [])
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
