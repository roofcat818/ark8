import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';
import 'pin.dart';

class KeyPairX {
  KeyPairX({required this.secretKey, required this.publicKey});
  final Uint8List secretKey;
  final Uint8List publicKey;
}

class Identity {
  Identity({required this.sign, required this.dh, required this.pin});
  final KeyPairX sign;
  final KeyPairX dh;
  final String pin;
}

class PublicIdentity {
  PublicIdentity({required this.pin, required this.signPub, required this.dhPub});
  final String pin;
  final Uint8List signPub;
  final Uint8List dhPub;
}

Future<Identity> generateIdentity() async {
  final signKp = await Ed25519().newKeyPair();
  final signData = await signKp.extract();
  final dhKp = await X25519().newKeyPair();
  final dhData = await dhKp.extract();
  final sign = KeyPairX(
    secretKey: Uint8List.fromList(signData.bytes),
    publicKey: Uint8List.fromList(signData.publicKey.bytes),
  );
  final dh = KeyPairX(
    secretKey: Uint8List.fromList(dhData.bytes),
    publicKey: Uint8List.fromList(dhData.publicKey.bytes),
  );
  final pin = await derivePin(sign.publicKey, dh.publicKey);
  return Identity(sign: sign, dh: dh, pin: pin);
}

Map<String, String> serializeIdentity(Identity id) => {
      'signSk': bytesToB64(id.sign.secretKey),
      'signPk': bytesToB64(id.sign.publicKey),
      'dhSk': bytesToB64(id.dh.secretKey),
      'dhPk': bytesToB64(id.dh.publicKey),
      'pin': id.pin,
    };

Future<Identity> deserializeIdentity(Map<String, dynamic> s) async {
  final signPk = b64ToBytes(s['signPk'] as String);
  final dhPk = b64ToBytes(s['dhPk'] as String);
  final pin = await derivePin(signPk, dhPk);
  if (formatPin(s['pin'] as String) != pin) {
    throw StateError('stored PIN does not match identity keys');
  }
  return Identity(
    sign: KeyPairX(secretKey: b64ToBytes(s['signSk'] as String), publicKey: signPk),
    dh: KeyPairX(secretKey: b64ToBytes(s['dhSk'] as String), publicKey: dhPk),
    pin: pin,
  );
}

String identityQr(Identity id) =>
    encodeQrPayload(id.pin, bytesToB64(id.sign.publicKey), bytesToB64(id.dh.publicKey));

SimpleKeyPairData _edKeyPair(Identity id) => SimpleKeyPairData(
      id.sign.secretKey,
      publicKey: SimplePublicKey(id.sign.publicKey, type: KeyPairType.ed25519),
      type: KeyPairType.ed25519,
    );

Future<Uint8List> signBytes(Identity id, List<int> message) async {
  final sig = await Ed25519().sign(message, keyPair: _edKeyPair(id));
  return Uint8List.fromList(sig.bytes);
}

Future<bool> verifyBytes(List<int> signPub, List<int> message, List<int> signature) async {
  try {
    return await Ed25519().verify(
      message,
      signature: Signature(
        signature,
        publicKey: SimplePublicKey(signPub, type: KeyPairType.ed25519),
      ),
    );
  } catch (_) {
    return false;
  }
}

Uint8List signedPreKeyMessage(int spkId, List<int> spkPub) {
  return concatBytes([utf8Bytes('ARK8-SPK-v1'), u32be(spkId), spkPub]);
}

Uint8List authChallengeMessage(String pin, int timestamp, String nonceB64) {
  return utf8Bytes('ARK8-AUTH-v2|WS|/v1/ws|${formatPin(pin)}|$timestamp|$nonceB64');
}

Uint8List aliasRegisterMessage(String pin, String aliasPin, int timestamp) {
  return utf8Bytes('ARK8-ALIAS-v1|${formatPin(pin)}|${formatPin(aliasPin)}|$timestamp');
}

Future<String> bodyHashHex(String body) async {
  final digest = await Sha256().hash(utf8Bytes(body));
  return bytesToHex(digest.bytes);
}

Uint8List signedRequestMessage(String method, String path, int timestamp, String bodyHash) {
  return utf8Bytes('ARK8-REQ-v1|${method.toUpperCase()}|$path|$timestamp|$bodyHash');
}

Future<Uint8List> x25519Shared(List<int> secretKey, List<int> publicKey) async {
  final kp = SimpleKeyPairData(
    secretKey,
    publicKey: SimplePublicKey(
      (await (await X25519().newKeyPairFromSeed(secretKey)).extractPublicKey()).bytes,
      type: KeyPairType.x25519,
    ),
    type: KeyPairType.x25519,
  );
  final shared = await X25519().sharedSecretKey(
    keyPair: kp,
    remotePublicKey: SimplePublicKey(publicKey, type: KeyPairType.x25519),
  );
  return Uint8List.fromList(await shared.extractBytes());
}

Future<KeyPairX> x25519Keygen() async {
  final kp = await X25519().newKeyPair();
  final data = await kp.extract();
  return KeyPairX(
    secretKey: Uint8List.fromList(data.bytes),
    publicKey: Uint8List.fromList(data.publicKey.bytes),
  );
}
