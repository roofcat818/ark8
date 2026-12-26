import 'dart:async';
import 'package:flutter/services.dart';
import '../crypto/crypto.dart';

class NativeNearbyTransport implements NearbyTransport {
  NativeNearbyTransport(this.kind);

  @override
  final String kind;

  static const _methods = MethodChannel('app.ark8.messenger/nearby');
  static const _events = EventChannel('app.ark8.messenger/nearby_events');
  void Function(String peerId, Uint8List frame)? _handler;
  StreamSubscription? _sub;

  @override
  Future<void> start() async {
    _sub ??= _events.receiveBroadcastStream().listen((event) {
      final map = Map<String, dynamic>.from(event as Map);
      final peer = map['peerId'] as String? ?? '';
      final frame = Uint8List.fromList(List<int>.from(map['frame'] as List));
      _handler?.call(peer, frame);
    });
    await _methods.invokeMethod('start', {'kind': kind});
  }

  @override
  Future<void> stop() async {
    await _methods.invokeMethod('stop', {'kind': kind});
  }

  @override
  Future<void> advertise(String pin) async {
    await _methods.invokeMethod('advertise', {'kind': kind, 'pin': pin});
  }

  @override
  Future<List<Map<String, String>>> discover() async {
    final raw = await _methods.invokeMethod<List<dynamic>>('discover', {'kind': kind});
    return (raw ?? [])
        .map((e) => Map<String, String>.from(e as Map))
        .toList();
  }

  @override
  Future<void> send(String peerId, Uint8List frame) async {
    await _methods.invokeMethod('send', {
      'kind': kind,
      'peerId': peerId,
      'frame': frame,
    });
  }

  @override
  void onFrame(void Function(String peerId, Uint8List frame) handler) {
    _handler = handler;
  }
}
