import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// على iOS: عداد وسرعة GPS وخرائط أبل، متشفّرة H.264. مش تسجيل الشاشة ومش خرائط جوجل.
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

/// السرعة بالكيلومتر، صورة خلف العداد، ومكان الخريطة. السرعة 0 من غير إشارة GPS.
Future<void> setCarbitMeter({
  required int speedKmh,
  String? backgroundPath,
  double? latitude,
  double? longitude,
  String layout = 'split',
  String theme = 'vice',
  int accent = 0xFF4FA3,
  int fill = 0x1A0A14,
}) async {
  if (!Platform.isIOS) return;
  try {
    await _channel.invokeMethod<void>('meter', {
      'speedKmh': speedKmh,
      'backgroundPath': backgroundPath,
      'latitude': latitude,
      'longitude': longitude,
      'layout': layout == 'map' ? 'map' : 'split',
      'theme': theme,
      'accent': accent,
      'fill': fill,
    });
  } catch (_) {}
}