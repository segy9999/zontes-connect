import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/maps/map_follow.dart';
import 'package:zontes_connect/core/maps/nav_cue.dart';
import 'package:zontes_connect/core/maps/saved_places.dart';
import 'package:zontes_connect/core/maps/valhalla_route.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_face.dart';
import 'package:zontes_connect/core/platform/dash_lan.dart';
import 'package:zontes_connect/core/protocol/dash_telem.dart';

/// نفس مفتاح صورة العداد في ScooterRemote.
const dashPhotoKey = 'zc_remote_photo';
const dashLayoutKey = 'zc_dash_layout';
const dashStyleKey = 'zc_remote_dash';
const dashDestLatKey = 'zc_dest_lat';
const dashDestLngKey = 'zc_dest_lng';
const dashDestNameKey = 'zc_dest_name';
const dashRoutePtsKey = 'zc_route_pts';
const dashRouteStepsKey = 'zc_route_steps';

int _speedKmh = 0;
int _rpm = 0;
double? _frontBar;
double? _rearBar;
String? _userPhoto;
String? _encoderImage;
String _style = 'vice';
double? _lat;
double? _lng;
double? _sentLat;
double? _sentLng;
double? _destLat;
double? _destLng;
String? _destName;
List<RoutePoint> _routePoints = const [];
List<RouteStep> _routeSteps = const [];
String _layout = 'split';
String? _carplayPanel;
String _carplayDetail = '';
StreamSubscription<Position>? _speedSub;
Timer? _telemTimer;
var _telemBusy = false;
var _meterEpoch = 0;
DateTime? _telemAt;

/// `map` خريطة لوحدها، `gauge` عداد لوحده، وغير كده الاتنين في إطار الشاشة.
String dashLayoutName(String? raw) {
  if (raw == 'map' || raw == 'gauge') return raw!;
  return 'split';
}

/// مكان الخريطة من GPS. الرقم المعروض مش من هنا.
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

/// صفحة CarPlay المفتوحة تتبعت للشاشة بدل العداد لحد ما المستخدم يخرج منها.
void showCarPlayOnDash(String panel, String detail) {
  _carplayPanel = panel;
  _carplayDetail = detail;
  unawaited(_pushMeter());
}

void clearCarPlayOnDash() {
  if (_carplayPanel == null && _carplayDetail.isEmpty) return;
  _carplayPanel = null;
  _carplayDetail = '';
  unawaited(_pushMeter());
}

Future<void> setDashLayout(String layout) async {
  _layout = dashLayoutName(layout);
  await (await SharedPreferences.getInstance()).setString(dashLayoutKey, _layout);
  await _pushMeter();
}

class DashDestination {
  const DashDestination(this.name, this.latitude, this.longitude);

  final String name;
  final double latitude;
  final double longitude;
}

Future<DashDestination?> loadDashDestination() async {
  final prefs = await SharedPreferences.getInstance();
  final lat = prefs.getDouble(dashDestLatKey);
  final lng = prefs.getDouble(dashDestLngKey);
  final name = prefs.getString(dashDestNameKey);
  if (lat == null || lng == null || name == null || name.isEmpty) return null;
  return DashDestination(name, lat, lng);
}

Future<void> setDashDestination(DashDestination? destination) async {
  final prefs = await SharedPreferences.getInstance();
  if (destination == null) {
    _destLat = null;
    _destLng = null;
    _destName = null;
    await prefs.remove(dashDestLatKey);
    await prefs.remove(dashDestLngKey);
    await prefs.remove(dashDestNameKey);
    await setDashRouteLine(null);
    await setDashRoutePoints(const []);
    await setDashRouteSteps(const []);
  } else {
    _destLat = destination.latitude;
    _destLng = destination.longitude;
    _destName = destination.name;
    await prefs.setDouble(dashDestLatKey, destination.latitude);
    await prefs.setDouble(dashDestLngKey, destination.longitude);
    await prefs.setString(dashDestNameKey, destination.name);
    final route = await loadDashRouteLine() ?? '';
    await rememberPlace(SavedPlace(name: destination.name, latitude: destination.latitude, longitude: destination.longitude, route: route));
  }
  await _pushMeter();
}

/// خط الدراجة من Valhalla. الخريطة ترسمه بدل توجيه السيارة بتاع Apple.
Future<void> setDashRoutePoints(List<RoutePoint> points) async {
  _routePoints = points;
  final prefs = await SharedPreferences.getInstance();
  if (points.isEmpty) {
    await prefs.remove(dashRoutePtsKey);
    return;
  }
  await prefs.setString(
    dashRoutePtsKey,
    points.map((point) => '${point.latitude.toStringAsFixed(5)},${point.longitude.toStringAsFixed(5)}').join(';'),
  );
}

Future<void> _loadRoutePoints() async {
  final raw = (await SharedPreferences.getInstance()).getString(dashRoutePtsKey);
  if (raw == null || raw.isEmpty) {
    _routePoints = const [];
    return;
  }
  final points = <RoutePoint>[];
  for (final pair in raw.split(';')) {
    final bits = pair.split(',');
    if (bits.length != 2) continue;
    final lat = double.tryParse(bits[0]);
    final lng = double.tryParse(bits[1]);
    if (lat == null || lng == null) continue;
    points.add(RoutePoint(lat, lng));
  }
  _routePoints = points;
}

Future<void> _loadRouteSteps() async {
  final raw = (await SharedPreferences.getInstance()).getString(dashRouteStepsKey);
  if (raw == null || raw.isEmpty) {
    _routeSteps = const [];
    return;
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      _routeSteps = const [];
      return;
    }
    final steps = <RouteStep>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final text = item['t']?.toString() ?? '';
      if (text.isEmpty) continue;
      steps.add(RouteStep(
        instruction: text,
        meters: (item['m'] as num?)?.toDouble() ?? 0,
        begin: (item['b'] as num?)?.toInt() ?? 0,
        end: (item['e'] as num?)?.toInt() ?? 0,
      ));
    }
    _routeSteps = steps;
  } catch (_) {
    _routeSteps = const [];
  }
}

Future<void> setDashRouteSteps(List<RouteStep> steps) async {
  _routeSteps = steps;
  final prefs = await SharedPreferences.getInstance();
  if (steps.isEmpty) {
    await prefs.remove(dashRouteStepsKey);
    return;
  }
  await prefs.setString(
    dashRouteStepsKey,
    jsonEncode([
      for (final step in steps) {'t': step.instruction, 'm': step.meters, 'b': step.begin, 'e': step.end},
    ]),
  );
}

/// يبعت الصورة المحفوظة فورًا، ثم يتابع GPS من غير ما يتعطّل رد الفيديو.
Future<void> startDashMeter() async {
  final epoch = _meterEpoch;
  _userPhoto = await loadDashPhoto();
  _layout = await loadDashLayout();
  try {
    _style = dashFaceFor((await SharedPreferences.getInstance()).getString(dashStyleKey)).id;
  } catch (_) {}
  await _loadRoutePoints();
  await _loadRouteSteps();
  final savedDest = await loadDashDestination();
  if (savedDest != null) {
    _destLat = savedDest.latitude;
    _destLng = savedDest.longitude;
    _destName = savedDest.name;
  }
  if (epoch != _meterEpoch) return;
  await _pushMeter(reloadImage: true);
  if (epoch != _meterEpoch) return;
  _telemTimer ??= Timer.periodic(const Duration(milliseconds: 350), (_) {
    if (epoch != _meterEpoch) return;
    unawaited(_pollTelem(epoch));
  });
  if (_speedSub != null || epoch != _meterEpoch) return;
  unawaited(_watchSpeed(epoch));
}

Future<void> _pollTelem(int epoch) async {
  if (_telemBusy || epoch != _meterEpoch) return;
  _telemBusy = true;
  try {
    final lan = await readDashLan();
    if (epoch != _meterEpoch) return;
    final text = await pollDashTelem(lan.host);
    if (epoch != _meterEpoch || text == null) return;
    final packet = parseDashTelem(text) ?? parseCarbitVehicleJson(text);
    if (packet == null) return;
    await _applyTelem(packet);
  } catch (_) {
  } finally {
    _telemBusy = false;
  }
}

/// إطار Carbit: `NC_TELEM` / `NC_THEME_OK`، أو JSON `speed`/`rotarySpeed`/`tirePressure`، أو رد الإطار 132273.
void ingestCarbitFrame(int cmd, List<int> body) {
  final text = utf8.decode(body, allowMalformed: true);
  final telem = parseDashTelem(text) ?? parseCarbitVehicleJson(text);
  if (telem != null) unawaited(_applyTelem(telem));
  if (cmd != 132273) return;
  final tires = parseTireBars(body);
  final front = tireBar(tires.front);
  final rear = tireBar(tires.rear);
  if (front == null && rear == null) return;
  if (front == _frontBar && rear == _rearBar) return;
  if (front != null) _frontBar = front;
  if (rear != null) _rearBar = rear;
  unawaited(_pushMeter());
}

Future<void> _applyTelem(DashTelem packet) async {
  var changed = false;
  final speed = packet.speedKmh == null ? null : vehicleKmh(packet.speedKmh);
  final rpm = packet.rpm == null ? null : vehicleRpm(packet.rpm);
  final live = (speed != null && speed > 0) || (rpm != null && rpm > 0) || packet.frontBar != null || packet.rearBar != null;
  if (live) _telemAt = DateTime.now();
  // صفر من باكتة فاضية ما يمسحش سرعة الـ GPS. العداد التحتاني لسه بيقرأ والباكتة لسه ما جابتش الرقم.
  if (speed != null && speed > 0 && speed != _speedKmh) {
    _speedKmh = speed;
    changed = true;
  }
  if (rpm != null && rpm > 0 && rpm != _rpm) {
    _rpm = rpm;
    changed = true;
  }
  final front = tireBar(packet.frontBar);
  final rear = tireBar(packet.rearBar);
  if (packet.frontBar != null && front != _frontBar) {
    _frontBar = front;
    changed = true;
  }
  if (packet.rearBar != null && rear != _rearBar) {
    _rearBar = rear;
    changed = true;
  }
  if (changed) await _pushMeter();
}

bool _telemFresh() {
  final at = _telemAt;
  if (at == null) return false;
  return DateTime.now().difference(at) < const Duration(seconds: 3);
}

Future<void> _watchSpeed(int epoch) async {
  try {
    var permission = await Geolocator.checkPermission();
    if (epoch != _meterEpoch) return;
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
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
      final moved = _shifted(pos);
      var changed = moved || _lat == null;
      _remember(pos, force: moved || _lat == null);
      // زي NConnect: لو السكوتر مبعتش سرعة، نعرض سرعة GPS بدل ما العداد يفضل صفر.
      if (!_telemFresh()) {
        final gps = kmhFromPosition(pos);
        if (gps != _speedKmh) {
          _speedKmh = gps;
          changed = true;
        }
      }
      if (!changed) return;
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
  _telemTimer?.cancel();
  _telemTimer = null;
  _telemBusy = false;
  await _speedSub?.cancel();
  _speedSub = null;
}

void _remember(Position pos, {required bool force}) {
  _lat = pos.latitude;
  _lng = pos.longitude;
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
  final panel = _carplayPanel;
  final layout = panel == null
      ? _layout
      : panel == 'maps'
          ? 'map'
          : 'carplay';
  await setCarbitMeter(
    speedKmh: _speedKmh,
    rpm: _rpm,
    frontBar: _frontBar,
    rearBar: _rearBar,
    backgroundPath: _encoderImage,
    latitude: _lat,
    longitude: _lng,
    destinationLat: _destLat,
    destinationLng: _destLng,
    destinationName: _destName,
    layout: layout,
    theme: face.id,
    accent: face.accent,
    fill: face.fill,
    panel: panel ?? 'home',
    detail: _carplayDetail,
    route: packRoute(_routePoints),
    banner: navBanner(points: _routePoints, steps: _routeSteps, latitude: _lat, longitude: _lng),
  );
}
