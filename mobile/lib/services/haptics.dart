import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

/// Native Nudge vibration. Other POV effects stay silent.
class HapticsBridge {
  static const _methods = MethodChannel('app.ark8.messenger/haptics');

  Future<void> nudge() async {
    try {
      final ok = await _methods.invokeMethod<bool>('play', {'pattern': 'nudge'});
      if (ok == true) return;
    } catch (_) {}
    try {
      if (await Vibration.hasVibrator()) {
        await Vibration.vibrate(pattern: [80, 90, 40, 130, 40, 170, 50, 230, 80, 110, 40, 150, 40, 190, 50, 250]);
        return;
      }
    } catch (_) {}
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}
  }
}
