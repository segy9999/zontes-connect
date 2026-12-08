import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_face.dart';

/// نفس مفتاح صورة العداد في ScooterRemote.
const dashPhotoKey = 'zc_remote_photo';
const dashLayoutKey = 'zc_dash_layout';
const dashStyleKey = 'zc_remote_dash';

int _speedKmh = 0;
String? _userPhoto;
String? _encoderImage;
String _style = 'vice';
double? _lat;
double? _lng;
double? _sentLat;
double? _sentLng;
String _layout = 'split';
StreamSubscription<Position>? _speedSub;
var _meterEpoch = 0;

/// `map` للخريطة لوحدها، وغير كده العداد والخريطة جنب بعض.
String dashLayoutName(String? raw) => raw == 'map' ? 'map' : 'split';

/// سرعة GPS بالكيلومتر، أو 0 لو الموبايل واقف أو الدقة بايظة. مفيش رقم متتحرك وهمي.
int kmhFromPosition(Position pos) => kmhFromFix(speedMps: pos.speed, accuracyMeters: pos.accuracy);

Future<String?> loadDashPhoto() async {
  final path = (await SharedPreferences.getInstance()).getString(dashPhotoKey);
  if (path == null || path.isEmpty) return null;
  if (await File(path).exists()) return path;
  return null;
}

Future<void> setDashPhotoFile(String? path, {bool revealGauge = false}) async {
  _userPhoto = path;
  if (path != null) _style = 'photo';
  if (revealGauge && path != null) await _rememberSplit();
  await _pushMeter(reloadImage: true);
}

/// الثيم المختار من قائمة العداد. الصورة والألوان يروحوا للإطار الجاي.
Future<void> publishDashStyle(String style, {bool revealGauge = false}) async {
  _style = dashFaceFor(style).id;
  if (_style == 'photo' && (_userPhoto == null || _userPhoto!.isEmpty)) {
    _userPhoto = await loadDashPhoto();
  }
  if (revealGauge) await _rememberSplit();
  await _pushMeter(reloadImage: true);
}

Future<void> _rememberSplit() async {
  _layout = 'split';
  try {
    await (await SharedPreferences.getInstance()).setString(dashLayoutKey, _layout);
  } catch (_) {}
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
  _userPhoto = await loadDashPhoto();
  _layout = await loadDashLayout();
  try {
    _style = dashFaceFor((await SharedPreferences.getInstance()).getString(dashStyleKey)).id;
  } catch (_) {}
  if (epoch != _meterEpoch) return;
  await _pushMeter(reloadImage: true);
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

Future<String?> _resolveEncoderImage() async {
  final face = dashFaceFor(_style);
  if (face.id == 'photo') {
    final path = _userPhoto;
    if (path == null || path.isEmpty) return null;
    if (await File(path).exists()) return path;
    return null;
  }
  final asset = face.asset;
  if (asset == null) return null;
  try {
    final data = await rootBundle.load(asset);
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/${asset.split('/').last}');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<void> _pushMeter({bool reloadImage = false}) async {
  if (reloadImage) _encoderImage = await _resolveEncoderImage();
  final face = dashFaceFor(_style);
  await setCarbitMeter(
    speedKmh: _speedKmh,
    backgroundPath: _encoderImage,
    latitude: _lat,
    longitude: _lng,
    layout: _layout,
    theme: face.id,
    accent: face.accent,
    fill: face.fill,
  );
}
