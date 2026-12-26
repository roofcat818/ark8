import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';

Future<Uint8List> hkdfSha256(
  List<int> ikm,
  List<int>? salt,
  String info,
  int length,
) async {
  final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: length);
  final key = await hkdf.deriveKey(
    secretKey: SecretKey(ikm),
    nonce: salt ?? List<int>.filled(32, 0),
    info: utf8Bytes(info),
  );
  return Uint8List.fromList(await key.extractBytes());
}

Future<({Uint8List nextChainKey, Uint8List messageKey})> kdfChain(
  List<int> chainKey,
) async {
  final hmac = Hmac.sha256();
  final mk = await hmac.calculateMac(
    [0x01],
    secretKey: SecretKey(chainKey),
  );
  final ck = await hmac.calculateMac(
    [0x02],
    secretKey: SecretKey(chainKey),
  );
  return (
    nextChainKey: Uint8List.fromList(ck.bytes),
    messageKey: Uint8List.fromList(mk.bytes),
  );
}

Future<({Uint8List rootKey, Uint8List chainKey})> kdfRoot(
  List<int> rootKey,
  List<int> dhOut,
) async {
  final okm = await hkdfSha256(dhOut, rootKey, 'ARK8-Root-v1', 64);
  return (rootKey: okm.sublist(0, 32), chainKey: okm.sublist(32, 64));
}

Future<Uint8List> deriveAeadKey(List<int> messageKey) {
  return hkdfSha256(messageKey, null, 'ARK8-AEAD-v1', 32);
}

Future<Uint8List> x3dhMasterSecret(List<int> dhConcat) {
  return hkdfSha256(dhConcat, List<int>.filled(32, 0), 'ARK8-X3DH-v1', 32);
}
