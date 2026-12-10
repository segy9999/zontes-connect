import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// على iOS: عداد وسرعة السكوتر/GPS وخريطة شوارع للشاشة، متشفّرة H.264. الوجهة بتيجي من خرائط Google على الموبايل.
const _channel = MethodChannel('zontes_connect/capture');

Future<bool> prepareCarbitCapture() async {
  if (!Platform.isIOS) return false;
  try {
    return await _channel.invokeMethod<bool>('prepare') ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> presentDashAirPlay() async {
  if (!Platform.isIOS) return;
  try {
    await _channel.invokeMethod<void>('airplay');
  } catch (_) {}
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

/// سرعة ولفات وضغط كاوتش من باكتة السكوتر، وصورة العداد، ووجهة من خرائط Google.
Future<void> setCarbitMeter({
  required int speedKmh,
  int rpm = 0,
  double? frontBar,
  double? rearBar,
  String? backgroundPath,
  double? latitude,
  double? longitude,
  double? destinationLat,
  double? destinationLng,
  String? destinationName,
  String layout = 'split',
  String theme = 'vice',
  int accent = 0xFF4FA3,
  int fill = 0x1A0A14,
  String panel = 'home',
  String detail = '',
  List<double> route = const [],
  String banner = '',
}) async {
  if (!Platform.isIOS) return;
  final mode = layout == 'map' || layout == 'gauge' || layout == 'carplay' ? layout : 'split';
  try {
    await _channel.invokeMethod<void>('meter', {
      'speedKmh': speedKmh,
      'rpm': rpm,
      'frontBar': frontBar,
      'rearBar': rearBar,
      'backgroundPath': backgroundPath,
      'latitude': latitude,
      'longitude': longitude,
      'destinationLat': destinationLat,
      'destinationLng': destinationLng,
      'destinationName': destinationName,
      'layout': mode,
      'theme': theme,
      'accent': accent,
      'fill': fill,
      'panel': panel,
      'detail': detail,
      'route': route,
      'banner': banner,
    });
  } catch (_) {}
}

class NowPlaying {
  const NowPlaying({required this.title, required this.artist, required this.playing, required this.allowed});

  final String title;
  final String artist;
  final bool playing;
  final bool allowed;

  static const empty = NowPlaying(title: '', artist: '', playing: false, allowed: true);
}

Future<NowPlaying> carPlayMusic(String command) async {
  if (!Platform.isIOS) return NowPlaying.empty;
  try {
    final raw = await _channel.invokeMethod<Object?>('music', {'command': command});
    if (raw is! Map) return NowPlaying.empty;
    return NowPlaying(
      title: raw['title'] as String? ?? '',
      artist: raw['artist'] as String? ?? '',
      playing: raw['playing'] == true,
      allowed: raw['allowed'] != false,
    );
  } catch (_) {
    return NowPlaying.empty;
  }
}

class DashPlace {
  const DashPlace(this.name, this.latitude, this.longitude);

  final String name;
  final double latitude;
  final double longitude;
}

Future<List<DashPlace>> searchDashPlaces(String query) async {
  if (!Platform.isIOS) return const [];
  try {
    final raw = await _channel.invokeMethod<List<Object?>>('searchPlaces', {'query': query});
    if (raw == null) return const [];
    final places = <DashPlace>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final name = item['name'] as String?;
      final lat = item['lat'];
      final lng = item['lng'];
      if (name == null || name.isEmpty || lat is! num || lng is! num) continue;
      places.add(DashPlace(name, lat.toDouble(), lng.toDouble()));
    }
    return places;
  } catch (_) {
    return const [];
  }
}