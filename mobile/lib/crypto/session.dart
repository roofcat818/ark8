import 'dart:convert';
import 'dart:typed_data';
import 'bytes.dart';
import 'identity.dart';
import 'pin.dart';
import 'pad.dart';
import 'ratchet.dart';
import 'x3dh.dart';

class InnerPayload {
  InnerPayload({
    required this.type,
    required this.id,
    required this.sentAt,
    this.body,
    this.receipt,
    this.targetId,
    this.disappearSeconds,
    this.call,
    this.mediaMime,
    this.mediaB64,
    this.characterId,
    this.viewOnce,
    this.status,
    this.statusText,
    this.pin,
    this.identitySignPub,
    this.identityDhPub,
    this.durationMs,
  });

  final String type;
  final String id;
  final int sentAt;
  final String? body;
  final String? receipt;
  final String? targetId;
  final int? disappearSeconds;
  final Map<String, dynamic>? call;
  final String? mediaMime;
  final String? mediaB64;
  final String? characterId;
  final bool? viewOnce;
  final String? status;
  final String? statusText;
  final String? pin;
  final String? identitySignPub;
  final String? identityDhPub;
  final int? durationMs;

  Map<String, dynamic> toJson() => {
        'type': type,
        'id': id,
        'sentAt': sentAt,
        if (body != null) 'body': body,
        if (receipt != null) 'receipt': receipt,
        if (targetId != null) 'targetId': targetId,
        if (disappearSeconds != null) 'disappearSeconds': disappearSeconds,
        if (call != null) 'call': call,
        if (mediaMime != null) 'mediaMime': mediaMime,
        if (mediaB64 != null) 'mediaB64': mediaB64,
        if (characterId != null) 'characterId': characterId,
        if (viewOnce != null) 'viewOnce': viewOnce,
        if (status != null) 'status': status,
        if (statusText != null) 'statusText': statusText,
        if (pin != null) 'pin': pin,
        if (identitySignPub != null) 'identitySignPub': identitySignPub,
        if (identityDhPub != null) 'identityDhPub': identityDhPub,
        if (durationMs != null) 'durationMs': durationMs,
      };

  factory InnerPayload.fromJson(Map<String, dynamic> j) => InnerPayload(
        type: j['type'] as String,
        id: j['id'] as String,
        sentAt: j['sentAt'] as int,
        body: j['body'] as String?,
        receipt: j['receipt'] as String?,
        targetId: j['targetId'] as String?,
        disappearSeconds: j['disappearSeconds'] as int?,
        call: j['call'] == null ? null : Map<String, dynamic>.from(j['call'] as Map),
        mediaMime: j['mediaMime'] as String?,
        mediaB64: j['mediaB64'] as String?,
        characterId: j['characterId'] as String?,
        viewOnce: j['viewOnce'] as bool?,
        status: j['status'] as String?,
        statusText: j['statusText'] as String?,
        pin: j['pin'] as String?,
        identitySignPub: j['identitySignPub'] as String?,
        identityDhPub: j['identityDhPub'] as String?,
        durationMs: j['durationMs'] as int?,
      );
}

class SessionEnvelope {
  SessionEnvelope({
    required this.kind,
    required this.fromPin,
    required this.toPin,
    required this.ratchet,
    this.x3dh,
  });
  final String kind;
  final String fromPin;
  final String toPin;
  final EncryptedRatchetMessage ratchet;
  final X3dhHeader? x3dh;

  Map<String, dynamic> toJson() => {
        'v': 1,
        'kind': kind,
        'fromPin': fromPin,
        'toPin': toPin,
        if (x3dh != null) 'x3dh': x3dh!.toJson(),
        'ratchet': ratchet.toJson(),
      };

  factory SessionEnvelope.fromJson(Map<String, dynamic> j) => SessionEnvelope(
        kind: j['kind'] as String,
        fromPin: j['fromPin'] as String,
        toPin: j['toPin'] as String,
        ratchet: EncryptedRatchetMessage.fromJson(j['ratchet'] as Map<String, dynamic>),
        x3dh: j['x3dh'] == null ? null : X3dhHeader.fromJson(j['x3dh'] as Map<String, dynamic>),
      );

  String encodeBlob() => bytesToB64(utf8.encode(jsonEncode(toJson())));

  static SessionEnvelope decodeBlob(String blob) =>
      SessionEnvelope.fromJson(jsonDecode(fromUtf8(b64ToBytes(blob))) as Map<String, dynamic>);
}

class SessionState {
  SessionState({
    required this.peerPin,
    required this.associatedData,
    required this.ratchet,
    required this.established,
  });
  final String peerPin;
  final Uint8List associatedData;
  final RatchetState ratchet;
  bool established;

  Map<String, dynamic> toJson() => {
        'peerPin': peerPin,
        'associatedData': bytesToB64(associatedData),
        'ratchet': ratchet.toJson(),
        'established': established,
      };

  factory SessionState.fromJson(Map<String, dynamic> j) => SessionState(
        peerPin: j['peerPin'] as String,
        associatedData: b64ToBytes(j['associatedData'] as String),
        ratchet: RatchetState.fromJson(j['ratchet'] as Map<String, dynamic>),
        established: j['established'] as bool,
      );
}

Future<({SessionState session, X3dhHeader x3dh})> startSessionAlice(
  Identity alice,
  PreKeyBundlePublic bundle,
) async {
  final init = await x3dhInitiate(alice, bundle);
  final bobSpk = b64ToBytes(bundle.signedPreKey['pub'] as String);
  final ratchet = await initAlice(init.sharedSecret, bobSpk);
  return (
    session: SessionState(
      peerPin: bundle.pin,
      associatedData: init.associatedData,
      ratchet: ratchet,
      established: true,
    ),
    x3dh: init.header,
  );
}

Future<SessionState> startSessionBob(
  Identity bob,
  LocalPreKeys local,
  SessionEnvelope envelope,
) async {
  if (envelope.x3dh == null) throw StateError('prekey envelope missing X3DH header');
  OneTimePreKey? opk;
  if (envelope.x3dh!.oneTimePreKeyId != null) {
    opk = local.oneTime.cast<OneTimePreKey?>().firstWhere(
          (k) => k!.id == envelope.x3dh!.oneTimePreKeyId,
          orElse: () => null,
        );
  }
  final resp = await x3dhRespond(bob, local.signed, opk, envelope.x3dh!);
  final pin = await derivePin(resp.aliceSign, resp.aliceDh);
  if (envelope.fromPin.isNotEmpty && envelope.fromPin != pin) {
    throw StateError('sender PIN does not match identity keys');
  }
  return SessionState(
    peerPin: pin,
    associatedData: resp.associatedData,
    ratchet: initBob(resp.sharedSecret, local.signed.secretKey, local.signed.publicKey),
    established: true,
  );
}

Future<SessionEnvelope> encryptPayload(
  Identity from,
  String toPin,
  SessionState session,
  InnerPayload payload, {
  X3dhHeader? x3dh,
}) async {
  final ratchet = await ratchetEncrypt(
    session.ratchet,
    padPayload(utf8Bytes(jsonEncode(payload.toJson()))),
    session.associatedData,
  );
  return SessionEnvelope(
    kind: x3dh != null ? 'prekey' : 'msg',
    fromPin: from.pin,
    toPin: toPin,
    x3dh: x3dh,
    ratchet: ratchet,
  );
}

Future<InnerPayload> decryptPayload(SessionState session, SessionEnvelope envelope) async {
  final pt = await ratchetDecrypt(session.ratchet, envelope.ratchet, session.associatedData);
  return InnerPayload.fromJson(jsonDecode(fromUtf8(unpadPayload(pt))) as Map<String, dynamic>);
}
