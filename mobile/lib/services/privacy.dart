import 'dart:async';
import 'package:flutter/services.dart';

class PrivacyBridge {
  static const _methods = MethodChannel('app.ark8.messenger/privacy');
  static const _events = EventChannel('app.ark8.messenger/privacy_events');

  Stream<String> get events async* {
    try {
      await for (final event in _events.receiveBroadcastStream()) {
        yield event.toString();
      }
    } catch (_) {}
  }

  Future<void> enableSecureFlag() async {
    try {
      await _methods.invokeMethod('enableSecureFlag');
    } catch (_) {}
  }

  Future<void> disableSecureFlag() async {
    try {
      await _methods.invokeMethod('disableSecureFlag');
    } catch (_) {}
  }

  Future<void> setBlurShield(bool enabled) async {
    try {
      await _methods.invokeMethod('setBlurShield', {'enabled': enabled});
    } catch (_) {}
  }
}
