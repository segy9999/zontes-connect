import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:zontes_connect/core/maps/google_maps_link.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';

const _share = MethodChannel('zontes_connect/share');

/// يسمع مشاركة خرائط Google (أندرويد) ويظبط الوجهة على الشاشة مباشرة زي NConnect.
Future<void> listenSharedGoogleMaps() async {
  if (!Platform.isAndroid) return;
  _share.setMethodCallHandler((call) async {
    if (call.method != 'maps') return null;
    final text = call.arguments?.toString();
    if (text == null || text.isEmpty) return null;
    await _apply(text);
    return null;
  });
  try {
    final pending = await _share.invokeMethod<String>('take');
    if (pending != null && pending.isNotEmpty) await _apply(pending);
  } catch (_) {}
}

Future<void> _apply(String raw) async {
  final place = parseGoogleMapsLink(raw);
  if (place == null) return;
  final name = place.name?.trim().isNotEmpty == true
      ? place.name!.trim()
      : '${place.latitude.toStringAsFixed(5)}, ${place.longitude.toStringAsFixed(5)}';
  await setDashLayout('map');
  await setDashDestination(DashDestination(name, place.latitude, place.longitude));
}
