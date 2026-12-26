import 'dart:convert';
import 'dart:typed_data';
import 'aead.dart';
import 'bytes.dart';
import 'kdf.dart';

class NearbyEnvelope {
  NearbyEnvelope({required this.fromPin, required this.toPin, required this.blob});
  final String fromPin;
  final String toPin;
  final String blob;

  Map<String, dynamic> toJson() => {
        'v': 1,
        'fromPin': fromPin,
        'toPin': toPin,
        'blob': blob,
      };

  factory NearbyEnvelope.fromJson(Map<String, dynamic> j) => NearbyEnvelope(
        fromPin: j['fromPin'] as String,
        toPin: j['toPin'] as String,
        blob: j['blob'] as String,
      );
}

Future<Uint8List> nearbyWrapKey(List<int> sharedSecret) {
  return hkdfSha256(sharedSecret, null, 'ARK8-Nearby-v1', 32);
}

Future<Uint8List> sealNearby(List<int> sharedSecret, NearbyEnvelope envelope) async {
  final key = await nearbyWrapKey(sharedSecret);
  return aeadEncrypt(key, utf8Bytes(jsonEncode(envelope.toJson())), utf8Bytes('ARK8-Nearby-AAD'));
}

Future<NearbyEnvelope> openNearby(List<int> sharedSecret, List<int> frame) async {
  final key = await nearbyWrapKey(sharedSecret);
  final pt = await aeadDecrypt(key, frame, utf8Bytes('ARK8-Nearby-AAD'));
  return NearbyEnvelope.fromJson(jsonDecode(fromUtf8(pt)) as Map<String, dynamic>);
}

/// Pluggable nearby transport. Native BLE / Wi-Fi Direct / Multipeer
/// implementations are reached through platform channels.
abstract class NearbyTransport {
  String get kind;
  Future<void> start();
  Future<void> stop();
  Future<void> advertise(String pin);
  Future<List<Map<String, String>>> discover();
  Future<void> send(String peerId, Uint8List frame);
  void onFrame(void Function(String peerId, Uint8List frame) handler);
}
