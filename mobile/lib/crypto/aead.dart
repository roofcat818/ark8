import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';

const nonceLen = 24;
const keyLen = 32;

final _xchacha = Xchacha20.poly1305Aead();

Future<Uint8List> aeadEncrypt(
  List<int> key,
  List<int> plaintext,
  List<int> aad,
) async {
  if (key.length != keyLen) {
    throw StateError('AEAD key must be 32 bytes');
  }
  final nonce = randomBytes(nonceLen);
  final box = await _xchacha.encrypt(
    plaintext,
    secretKey: SecretKey(key),
    nonce: nonce,
    aad: aad,
  );
  return concatBytes([nonce, box.cipherText, box.mac.bytes]);
}

Future<Uint8List> aeadDecrypt(
  List<int> key,
  List<int> packed,
  List<int> aad,
) async {
  if (key.length != keyLen) {
    throw StateError('AEAD key must be 32 bytes');
  }
  if (packed.length < nonceLen + 16) {
    throw StateError('ciphertext too short');
  }
  final nonce = packed.sublist(0, nonceLen);
  final rest = packed.sublist(nonceLen);
  final cipherText = rest.sublist(0, rest.length - 16);
  final mac = Mac(rest.sublist(rest.length - 16));
  final clear = await _xchacha.decrypt(
    SecretBox(cipherText, nonce: nonce, mac: mac),
    secretKey: SecretKey(key),
    aad: aad,
  );
  return Uint8List.fromList(clear);
}
