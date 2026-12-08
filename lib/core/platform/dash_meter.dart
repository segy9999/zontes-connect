import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';

/// نفس مفتاح صورة العداد في ScooterRemote.
const dashPhotoKey = 'zc_remote_photo';
const dashLayoutKey = 'zc_dash_layout';

int _speedKmh = 0;
String? _photoPath;
double? _lat;
double? _lng;
double? _sentLat;
double? _sentLng;
String _layout = 'split';
StreamSubscription<Position>? _speedSub;
var _meterEpoch = 0;

/// `map` للخريطة لوحدها، وغير كده العداد والخريطة جنب بعض.
String dashLayoutName(String? raw) => raw == 'map' ? 'map' : 'split';

/// سرعة GPS بالكيلومتر، أو 0 لو القراءة مش صالحة. مفيش رقم متتحرك وهمي.
int kmhFromPosition(Position pos) {
  final raw = pos.speed;
  if (!raw.isFinite || raw < 0) return 0;
  final kmh = (raw * 3.6).round();
  if (kmh < 0) return 0;
  if (kmh > 220) return 220;
  return kmh;
}

Future<String?> loadDashPhoto() async {
  final path = (await SharedPreferences.getInstance()).getString(dashPhotoKey);
  if (path == null || path.isEmpty) return null;
  if (await File(path).exists()) return path;
  return null;
}

Future<void> setDashPhotoFile(String? path) async {
  _photoPath = path;
  await _pushMeter();
}

Future<String> loadDashLayout() async {
  final saved = (await SharedPreferences.getInstance()).getString(dashLayoutKey);
  return dashLayoutName(saved);
}

Future<void> setDashLayout(String layout) async {
  _layout = dashLayoutName(layout);
  await (await SharedPreferences.getInstance()).setString(dashLayoutKey, _layout);
  await _pushMeter();
}

/// يبعت الصورة المحفوظة فورًا، ثم يتابع GPS من غير ما يتعطّل رد الفيديو.
Future<void> startDashMeter() async {
  final epoch = _meterEpoch;
  _photoPath = await loadDashPhoto();
  _layout = await loadDashLayout();
  if (epoch != _meterEpoch) return;
  await _pushMeter();
  if (_speedSub != null || epoch != _meterEpoch) return;
  unawaited(_watchSpeed(epoch));
}

Future<void> _watchSpeed(int epoch) async {
  try {
    final permission = await Geolocator.checkPermission();
    if (epoch != _meterEpoch) return;
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
    if (!await Geolocator.isLocationServiceEnabled()) return;
    final last = await Geolocator.getLastKnownPosition();
    if (epoch != _meterEpoch) return;
    if (last != null) {
      _remember(last, force: true);
      await _pushMeter();
    }
    if (epoch != _meterEpoch || _speedSub != null) return;
    _speedSub = Geolocator.getPositionStream(
      locationSettings: AppleSettings(
        accuracy: LocationAccuracy.best,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
      ),
    ).listen((pos) {
      if (epoch != _meterEpoch) return;
      final next = kmhFromPosition(pos);
      final moved = _shifted(pos);
      if (next == _speedKmh && !moved) return;
      _remember(pos, force: moved);
      _speedKmh = next;
      unawaited(_pushMeter());
    }, onError: (Object _) {});
    if (epoch != _meterEpoch) {
      await _speedSub?.cancel();
      _speedSub = null;
    }
  } catch (_) {}
}

Future<void> stopDashMeter() async {
  _meterEpoch++;
  await _speedSub?.cancel();
  _speedSub = null;
}

void _remember(Position pos, {required bool force}) {
  _lat = pos.latitude;
  _lng = pos.longitude;
  _speedKmh = kmhFromPosition(pos);
  if (force) {
    _sentLat = pos.latitude;
    _sentLng = pos.longitude;
  }
}

bool _shifted(Position pos) {
  final lat = _sentLat;
  final lng = _sentLng;
  if (lat == null || lng == null) return true;
  final north = (pos.latitude - lat) * 111320;
  final east = (pos.longitude - lng) * 111320 * math.cos(lat * math.pi / 180);
  return north * north + east * east > 12 * 12;
}

Future<void> _pushMeter() async {
  await setCarbitMeter(
    speedKmh: _speedKmh,
    backgroundPath: _photoPath,
    latitude: _lat,
    longitude: _lng,
    layout: _layout,
  );
}
