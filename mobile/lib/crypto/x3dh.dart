import 'dart:typed_data';
import 'bytes.dart';
import 'identity.dart';
import 'kdf.dart';
import 'pin.dart';

final _f = Uint8List.fromList(List<int>.filled(32, 0xff));

class SignedPreKey {
  SignedPreKey({
    required this.id,
    required this.secretKey,
    required this.publicKey,
    required this.signature,
  });
  final int id;
  final Uint8List secretKey;
  final Uint8List publicKey;
  final Uint8List signature;

  Map<String, dynamic> toPublicJson() => {
        'id': id,
        'pub': bytesToB64(publicKey),
        'sig': bytesToB64(signature),
      };

  Map<String, dynamic> toSecretJson() => {
        'id': id,
        'secretKey': bytesToB64(secretKey),
        'publicKey': bytesToB64(publicKey),
        'signature': bytesToB64(signature),
      };

  static SignedPreKey fromSecretJson(Map<String, dynamic> j) => SignedPreKey(
        id: j['id'] as int,
        secretKey: b64ToBytes(j['secretKey'] as String),
        publicKey: b64ToBytes(j['publicKey'] as String),
        signature: b64ToBytes(j['signature'] as String),
      );
}

class OneTimePreKey {
  OneTimePreKey({required this.id, required this.secretKey, required this.publicKey});
  final int id;
  final Uint8List secretKey;
  final Uint8List publicKey;

  Map<String, dynamic> toPublicJson() => {'id': id, 'pub': bytesToB64(publicKey)};

  Map<String, dynamic> toSecretJson() => {
        'id': id,
        'secretKey': bytesToB64(secretKey),
        'publicKey': bytesToB64(publicKey),
      };

  static OneTimePreKey fromSecretJson(Map<String, dynamic> j) => OneTimePreKey(
        id: j['id'] as int,
        secretKey: b64ToBytes(j['secretKey'] as String),
        publicKey: b64ToBytes(j['publicKey'] as String),
      );
}

class LocalPreKeys {
  LocalPreKeys({required this.signed, required this.oneTime});
  final SignedPreKey signed;
  final List<OneTimePreKey> oneTime;

  Map<String, dynamic> toJson() => {
        'signed': signed.toSecretJson(),
        'oneTime': oneTime.map((k) => k.toSecretJson()).toList(),
      };

  static LocalPreKeys fromJson(Map<String, dynamic> j) => LocalPreKeys(
        signed: SignedPreKey.fromSecretJson(j['signed'] as Map<String, dynamic>),
        oneTime: (j['oneTime'] as List)
            .map((e) => OneTimePreKey.fromSecretJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class PreKeyBundlePublic {
  PreKeyBundlePublic({
    required this.pin,
    required this.identitySignPub,
    required this.identityDhPub,
    required this.signedPreKey,
    this.oneTimePreKey,
  });
  final String pin;
  final String identitySignPub;
  final String identityDhPub;
  final Map<String, dynamic> signedPreKey;
  final Map<String, dynamic>? oneTimePreKey;

  factory PreKeyBundlePublic.fromJson(Map<String, dynamic> j) => PreKeyBundlePublic(
        pin: formatPin(j['pin'] as String),
        identitySignPub: j['identitySignPub'] as String,
        identityDhPub: j['identityDhPub'] as String,
        signedPreKey: Map<String, dynamic>.from(j['signedPreKey'] as Map),
        oneTimePreKey: j['oneTimePreKey'] == null
            ? null
            : Map<String, dynamic>.from(j['oneTimePreKey'] as Map),
      );
}

class X3dhHeader {
  X3dhHeader({
    required this.identitySignPub,
    required this.identityDhPub,
    required this.ephemeralPub,
    required this.signedPreKeyId,
    this.oneTimePreKeyId,
  });
  final String identitySignPub;
  final String identityDhPub;
  final String ephemeralPub;
  final int signedPreKeyId;
  final int? oneTimePreKeyId;

  Map<String, dynamic> toJson() => {
        'identitySignPub': identitySignPub,
        'identityDhPub': identityDhPub,
        'ephemeralPub': ephemeralPub,
        'signedPreKeyId': signedPreKeyId,
        if (oneTimePreKeyId != null) 'oneTimePreKeyId': oneTimePreKeyId,
      };

  factory X3dhHeader.fromJson(Map<String, dynamic> j) => X3dhHeader(
        identitySignPub: j['identitySignPub'] as String,
        identityDhPub: j['identityDhPub'] as String,
        ephemeralPub: j['ephemeralPub'] as String,
        signedPreKeyId: j['signedPreKeyId'] as int,
        oneTimePreKeyId: j['oneTimePreKeyId'] as int?,
      );
}

Future<SignedPreKey> generateSignedPreKey(Identity identity, int id) async {
  final kp = await x25519Keygen();
  final signature = await signBytes(identity, signedPreKeyMessage(id, kp.publicKey));
  return SignedPreKey(
    id: id,
    secretKey: kp.secretKey,
    publicKey: kp.publicKey,
    signature: signature,
  );
}

Future<List<OneTimePreKey>> generateOneTimePreKeys(int startId, int count) async {
  final keys = <OneTimePreKey>[];
  for (var i = 0; i < count; i++) {
    final kp = await x25519Keygen();
    keys.add(OneTimePreKey(id: startId + i, secretKey: kp.secretKey, publicKey: kp.publicKey));
  }
  return keys;
}

Future<LocalPreKeys> generateLocalPreKeys(Identity identity, {int oneTimeCount = 20}) async {
  return LocalPreKeys(
    signed: await generateSignedPreKey(identity, 1),
    oneTime: await generateOneTimePreKeys(1, oneTimeCount),
  );
}

PreKeyBundlePublic publicBundle(Identity identity, SignedPreKey signed, [OneTimePreKey? oneTime]) {
  return PreKeyBundlePublic(
    pin: identity.pin,
    identitySignPub: bytesToB64(identity.sign.publicKey),
    identityDhPub: bytesToB64(identity.dh.publicKey),
    signedPreKey: signed.toPublicJson(),
    oneTimePreKey: oneTime?.toPublicJson(),
  );
}

Future<void> verifyBundle(PreKeyBundlePublic bundle) async {
  final signPub = b64ToBytes(bundle.identitySignPub);
  final dhPub = b64ToBytes(bundle.identityDhPub);
  final spkPub = b64ToBytes(bundle.signedPreKey['pub'] as String);
  final sig = b64ToBytes(bundle.signedPreKey['sig'] as String);
  final id = bundle.signedPreKey['id'] as int;
  final ok = await verifyBytes(signPub, signedPreKeyMessage(id, spkPub), sig);
  if (!ok) throw StateError('signed pre-key signature is invalid');
  if (formatPin(bundle.pin) != await derivePin(signPub, dhPub)) {
    throw StateError('bundle PIN does not match identity keys');
  }
}

Future<({Uint8List sharedSecret, Uint8List associatedData, X3dhHeader header})> x3dhInitiate(
  Identity alice,
  PreKeyBundlePublic bundle,
) async {
  await verifyBundle(bundle);
  final ikB = b64ToBytes(bundle.identityDhPub);
  final spkB = b64ToBytes(bundle.signedPreKey['pub'] as String);
  final eph = await x25519Keygen();
  final dh1 = await x25519Shared(alice.dh.secretKey, spkB);
  final dh2 = await x25519Shared(eph.secretKey, ikB);
  final dh3 = await x25519Shared(eph.secretKey, spkB);
  final parts = <List<int>>[_f, dh1, dh2, dh3];
  int? usedOneTimeId;
  if (bundle.oneTimePreKey != null) {
    final opk = b64ToBytes(bundle.oneTimePreKey!['pub'] as String);
    parts.add(await x25519Shared(eph.secretKey, opk));
    usedOneTimeId = bundle.oneTimePreKey!['id'] as int;
  }
  final sharedSecret = await x3dhMasterSecret(concatBytes(parts));
  final associatedData = concatBytes([alice.dh.publicKey, ikB]);
  return (
    sharedSecret: sharedSecret,
    associatedData: associatedData,
    header: X3dhHeader(
      identitySignPub: bytesToB64(alice.sign.publicKey),
      identityDhPub: bytesToB64(alice.dh.publicKey),
      ephemeralPub: bytesToB64(eph.publicKey),
      signedPreKeyId: bundle.signedPreKey['id'] as int,
      oneTimePreKeyId: usedOneTimeId,
    ),
  );
}

Future<({Uint8List sharedSecret, Uint8List associatedData, Uint8List aliceSign, Uint8List aliceDh})>
    x3dhRespond(
  Identity bob,
  SignedPreKey bobSigned,
  OneTimePreKey? bobOneTime,
  X3dhHeader header,
) async {
  if (header.signedPreKeyId != bobSigned.id) {
    throw StateError('unknown signed pre-key id');
  }
  if (header.oneTimePreKeyId != null) {
    if (bobOneTime == null || bobOneTime.id != header.oneTimePreKeyId) {
      throw StateError('unknown one-time pre-key id');
    }
  }
  final aliceDh = b64ToBytes(header.identityDhPub);
  final aliceSign = b64ToBytes(header.identitySignPub);
  final eph = b64ToBytes(header.ephemeralPub);
  final dh1 = await x25519Shared(bobSigned.secretKey, aliceDh);
  final dh2 = await x25519Shared(bob.dh.secretKey, eph);
  final dh3 = await x25519Shared(bobSigned.secretKey, eph);
  final parts = <List<int>>[_f, dh1, dh2, dh3];
  if (header.oneTimePreKeyId != null && bobOneTime != null) {
    parts.add(await x25519Shared(bobOneTime.secretKey, eph));
  }
  final sharedSecret = await x3dhMasterSecret(concatBytes(parts));
  final associatedData = concatBytes([aliceDh, bob.dh.publicKey]);
  return (
    sharedSecret: sharedSecret,
    associatedData: associatedData,
    aliceSign: aliceSign,
    aliceDh: aliceDh,
  );
}
