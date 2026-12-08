import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// على iOS: عداد مترسم داخل التطبيق ويتشفّر H.264 بـ VideoToolbox، مش تسجيل الشاشة.
const _channel = MethodChannel('zontes_connect/capture');

Future<bool> prepareCarbitCapture() async {
  if (!Platform.isIOS) return false;
  try {
    return await _channel.invokeMethod<bool>('prepare') ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> startCarbitCapture(int width, int height) async {
  if (!Platform.isIOS) return;
  try {
    await _channel.invokeMethod<void>('start', {'width': width, 'height': height});
  } catch (_) {}
}

Future<Uint8List?> pollCarbitFrame({int timeoutMs = 250}) async {
  if (!Platform.isIOS) return null;
  try {
    final bytes = await _channel.invokeMethod<Uint8List>('poll', {'timeoutMs': timeoutMs});
    return bytes;
  } catch (_) {
    return null;
  }
}

Future<void> syncCarbitCapture() async {
  if (!Platform.isIOS) return;
  try {
    await _channel.invokeMethod<void>('sync');
  } catch (_) {}
}

Future<void> stopCarbitCapture() async {
  if (!Platform.isIOS) return;
  try {
    await _channel.invokeMethod<void>('stop');
  } catch (_) {}
}