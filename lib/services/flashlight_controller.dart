import 'dart:io';
import 'package:flutter/services.dart';

/// Uses the already-tested iOS MethodChannel. On Android it simulates strength
/// for emulator demonstrations; no ambient-light sensor or plugin is needed.
class FlashlightController {
  static const MethodChannel _channel = MethodChannel('sensle/flashlight');

  static bool get isSimulation => !Platform.isIOS;

  Future<void> setBrightness(double percentage) async {
    if (isSimulation) return;
    final normalized = percentage.clamp(1.0, 100.0) / 100.0;
    await _channel.invokeMethod<void>('setBrightness', {'level': normalized});
  }

  Future<void> turnOff() async {
    if (isSimulation) return;
    await _channel.invokeMethod<void>('turnOff');
  }
}
