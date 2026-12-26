class Contact {
  Contact({
    required this.pin,
    required this.signPub,
    required this.dhPub,
    this.displayName,
    this.verified = false,
    this.avatarKind,
    this.avatarGlyph,
    this.avatarImageB64,
    this.avatarMime,
  });

  final String pin;
  final String signPub;
  final String dhPub;
  String? displayName;
  bool verified;
  String? avatarKind;
  String? avatarGlyph;
  String? avatarImageB64;
  String? avatarMime;

  String get label => (displayName != null && displayName!.trim().isNotEmpty) ? displayName! : pin;

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'signPub': signPub,
        'dhPub': dhPub,
        'displayName': displayName,
        'verified': verified,
        if (avatarKind != null) 'avatarKind': avatarKind,
        if (avatarGlyph != null) 'avatarGlyph': avatarGlyph,
        if (avatarImageB64 != null) 'avatarImageB64': avatarImageB64,
        if (avatarMime != null) 'avatarMime': avatarMime,
      };

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        pin: j['pin'] as String,
        signPub: j['signPub'] as String,
        dhPub: j['dhPub'] as String,
        displayName: j['displayName'] as String?,
        verified: j['verified'] as bool? ?? false,
        avatarKind: j['avatarKind'] as String?,
        avatarGlyph: j['avatarGlyph'] as String?,
        avatarImageB64: j['avatarImageB64'] as String?,
        avatarMime: j['avatarMime'] as String?,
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
    this.avatarKind,
    this.avatarGlyph,
    int? expiresAt,
  }) : expiresAt = expiresAt ?? (sentAt + 86400000);

  final String id;
  final String chatPin;
  final bool outgoing;
  final String body;
  final int sentAt;
  String status; // sending | sent | delivered | read
  final String kind; // text | ping | system | screenshot | nudge | wink | sticker | gif
  final String? mediaB64;
  final String? mediaMime;
  final String? avatarKind;
  final String? avatarGlyph;
  int expiresAt;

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
        if (avatarKind != null) 'avatarKind': avatarKind,
        if (avatarGlyph != null) 'avatarGlyph': avatarGlyph,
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
        avatarKind: j['avatarKind'] as String?,
        avatarGlyph: j['avatarGlyph'] as String?,
      );
}

class ChatThread {
  ChatThread({
    required this.pin,
    this.disappearSeconds = 86400,
    List<ChatMessage>? messages,
    int? createdAt,
  })  : messages = messages ?? [],
        createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  final String pin;
  int disappearSeconds;
  final int createdAt;
  final List<ChatMessage> messages;

  ChatMessage? get last => messages.isEmpty ? null : messages.last;

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'disappearSeconds': disappearSeconds,
        'createdAt': createdAt,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatThread.fromJson(Map<String, dynamic> j) => ChatThread(
        pin: j['pin'] as String,
        disappearSeconds: j['disappearSeconds'] as int? ?? 86400,
        createdAt: j['createdAt'] as int?,
        messages: (j['messages'] as List? ?? [])
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
