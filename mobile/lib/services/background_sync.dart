import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class BackgroundSyncBridge {
  BackgroundSyncBridge();

  static const _methods = MethodChannel('app.ark8.messenger/background');
  static const _events = EventChannel('app.ark8.messenger/background_events');

  Stream<String> get events async* {
    try {
      await for (final event in _events.receiveBroadcastStream()) {
        yield event.toString();
      }
    } catch (_) {}
  }

  Future<void> startSync() async {
    try {
      await _methods.invokeMethod('startSync');
    } catch (_) {}
  }

  Future<void> stopSync() async {
    try {
      await _methods.invokeMethod('stopSync');
    } catch (_) {}
  }

  Future<void> beginBackgroundTask() async {
    try {
      await _methods.invokeMethod('beginBackgroundTask');
    } catch (_) {}
  }

  Future<void> endBackgroundTask() async {
    try {
      await _methods.invokeMethod('endBackgroundTask');
    } catch (_) {}
  }

  bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
}
