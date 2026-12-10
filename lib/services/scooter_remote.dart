import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/platform/ride_place.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';

enum LinkState { disconnected, connecting, connected, error }

enum ScooterPower { off, starting, running, stopping }

enum DashStyle { vice, night, amber, shore, berlint, carbon, horizon, orbit, bars, radar, photo }

extension DashStyleNames on DashStyle {
  static DashStyle parse(String? name) {
    return switch (name) {
      'digital' => DashStyle.vice,
      'round' || 'hud' => DashStyle.berlint,
      'minimal' => DashStyle.carbon,
      _ => DashStyle.values.asNameMap()[name ?? ''] ?? DashStyle.vice,
    };
  }
}

class RideLog {
  const RideLog({required this.start, required this.seconds});

  final DateTime start;
  final int seconds;
}

class ScooterRemote extends ChangeNotifier with WidgetsBindingObserver {
  LinkState link = LinkState.disconnected;
  ScooterPower power = ScooterPower.off;
  DashStyle dash = DashStyle.vice;
  String? photoPath;
  double photoScale = 1;
  final rides = <RideLog>[];

  static int phoneBattery = 0;
  static String tyreFront = '--';
  static String tyreRear = '--';
  static const speed = 0;
  /// المسافة المتبقية من السكوتر. فاضية لحد ما يرد برقم حقيقي، من غير تقدير ثابت.
  static int? rangeKm;
  static const gaugeTileIds = ['phone', 'tyreF', 'tyreR', 'volts', 'temp', 'clock'];

  List<String> tiles = List.of(gaugeTileIds);
  String? packVolts;
  String? airTemp;
  LeaveHint? leaveHint;
  ParkingSpot? parking;
  ParkingSpot? lastSeen;
  DateTime? lastLock;
  bool leftOpen = false;
  Timer? _watch;
  var _quiet = false;

  String? lastError;
  int _token = 0;
  DateTime? _rideStart;
  final BleBikeControlClient _bike;

  ScooterRemote({BleBikeControlClient? bike}) : _bike = bike ?? zontesBike {
    _bike.addListener(_onBikeLink);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_readPhoneBattery());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_readPhoneBattery());
      unawaited(_autoConnect());
      unawaited(startSavedDashLink());
    }
  }

  Future<void> refreshBattery() => _readPhoneBattery();

  Future<void> _readPhoneBattery() async {
    try {
      final level = await _phoneLevel();
      if (level == null || level < 0 || level > 100 || level == phoneBattery) return;
      phoneBattery = level;
      notifyListeners();
    } catch (_) {}
  }

  Future<int?> _phoneLevel() async {
    if (Platform.isAndroid) {
      final sticky = await const MethodChannel('zontes_connect/battery').invokeMethod<int>('level');
      if (sticky != null && sticky >= 0) return sticky;
    }
    return Battery().batteryLevel;
  }

  static const _dashKey = 'zc_remote_dash';
  static const _photoKey = dashPhotoKey;
  static const _scaleKey = 'zc_remote_scale';
  static const _ridesKey = 'zc_remote_rides';
  static const _tilesKey = 'zc_remote_tiles';

  String get statsLine {
    final now = DateTime.now();
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final parts = <String>[];
    for (final id in tiles) {
      switch (id) {
        case 'phone':
          parts.add('$phoneBattery%');
        case 'tyreF':
          parts.add('F $tyreFront');
        case 'tyreR':
          parts.add('R $tyreRear');
        case 'volts':
          parts.add(packVolts == null ? 'V --' : '${packVolts}V');
        case 'temp':
          parts.add(airTemp == null ? '--°' : '$airTemp°');
        case 'clock':
          parts.add(clock);
      }
    }
    return parts.join('   ');
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    dash = DashStyleNames.parse(prefs.getString(_dashKey));
    photoPath = prefs.getString(_photoKey);
    photoScale = prefs.getDouble(_scaleKey) ?? 1;
    final savedTiles = prefs.getString(_tilesKey);
    if (savedTiles != null && savedTiles.isNotEmpty) {
      tiles = [for (final id in savedTiles.split(',')) id].where(gaugeTileIds.contains).toList();
    }
    parking = await loadParking();
    lastSeen = await loadSighting();
    lastLock = await loadLastLock();
    leftOpen = await loadLeftOpen();
    link = LinkState.disconnected;
    rides
      ..clear()
      ..addAll(_readRides(prefs.getString(_ridesKey)));
    notifyListeners();
  }

  bool get canStart => link == LinkState.connected && _bike.isConnected;

  void watchNearby() {
    _watch ??= Timer.periodic(const Duration(seconds: 18), (_) => unawaited(_autoConnect()));
    unawaited(_autoConnect());
  }

  Future<void> _autoConnect() async {
    if (link == LinkState.connecting || canStart) return;
    _quiet = true;
    try {
      await connectScooter();
    } finally {
      _quiet = false;
    }
  }

  void _onBikeLink() {
    if (_bike.isConnected) {
      unawaited(startSavedDashLink());
      if (link != LinkState.connected) {
        link = LinkState.connected;
        notifyListeners();
      }
      return;
    }
    if (link != LinkState.connected) return;
    final wasOpen = power == ScooterPower.running || power == ScooterPower.starting;
    link = LinkState.disconnected;
    if (wasOpen) {
      leftOpen = true;
      unawaited(rememberLeftOpen(true));
      unawaited(_warnLeftOpen());
    }
    unawaited(captureSighting());
    notifyListeners();
  }

  Future<void> _warnLeftOpen() async {
    if (!Platform.isAndroid) return;
    try {
      await const MethodChannel('zontes_connect/battery').invokeMethod<void>('alert', {
        'title': 'السكوتر لسه مفتوح',
        'body': 'البلوتوث قطع وهو شغال. ارجع أو دوس قفل وخلاص.',
      });
    } catch (_) {}
  }

  Future<void> connectScooter() async {
    if (link == LinkState.connecting) return;
    if (link == LinkState.connected && _bike.isConnected) return;
    link = LinkState.connecting;
    lastError = null;
    notifyListeners();
    try {
      await _bike.connect();
      link = LinkState.connected;
      unawaited(captureSighting());
      unawaited(startSavedDashLink());
    } on BikeCommandException catch (error) {
      if (_quiet) {
        lastError = null;
        link = LinkState.disconnected;
      } else {
        lastError = error.code;
        link = LinkState.error;
      }
    } catch (_) {
      if (_quiet) {
        lastError = null;
        link = LinkState.disconnected;
      } else {
        lastError = 'noReply';
        link = LinkState.error;
      }
    }
    notifyListeners();
  }

  Future<void> setDash(DashStyle value) async {
    dash = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dashKey, value.name);
    await publishDashStyle(value.name, revealGauge: true);
  }

  Future<void> setPhoto(String? path) async {
    String? stored = path;
    if (path != null) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final dest = File('${dir.path}/dash_bg_${DateTime.now().millisecondsSinceEpoch}.jpg');
        if (File(path).absolute.path != dest.absolute.path) {
          await File(path).copy(dest.path);
        }
        final previous = photoPath;
        stored = dest.path;
        if (previous != null && previous != stored && previous.contains('${dir.path}${Platform.pathSeparator}dash_bg_')) {
          try {
            await File(previous).delete();
          } catch (_) {}
        }
      } catch (_) {
        stored = path;
      }
    }
    photoPath = stored;
    if (stored != null) {
      dash = DashStyle.photo;
      await FileImage(File(stored)).evict();
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (stored == null) {
      await prefs.remove(_photoKey);
    } else {
      await prefs.setString(_photoKey, stored);
      await prefs.setString(_dashKey, DashStyle.photo.name);
    }
    await setDashPhotoFile(stored, revealGauge: stored != null);
  }

  Future<void> setScale(double value) async {
    photoScale = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_scaleKey, value);
  }

  Future<void> togglePower() async {
    if (power == ScooterPower.starting || power == ScooterPower.stopping) return;
    final token = ++_token;
    lastError = null;
    if (power == ScooterPower.off) {
      power = ScooterPower.starting;
      notifyListeners();
      try {
        await _bike.unlock();
      } on BikeCommandException catch (error) {
        if (token != _token) return;
        power = ScooterPower.off;
        lastError = error.code;
        link = _bike.isConnected ? LinkState.connected : LinkState.error;
        notifyListeners();
        return;
      } catch (_) {
        if (token != _token) return;
        power = ScooterPower.off;
        lastError = 'noReply';
        notifyListeners();
        return;
      }
      if (token != _token) return;
      power = ScooterPower.running;
      link = LinkState.connected;
      leftOpen = false;
      unawaited(rememberLeftOpen(false));
      _rideStart = DateTime.now();
      notifyListeners();
      return;
    }
    power = ScooterPower.stopping;
    notifyListeners();
    try {
      await _bike.lock();
    } on BikeCommandException catch (error) {
      if (token != _token) return;
      power = ScooterPower.running;
      lastError = error.code;
      notifyListeners();
      return;
    } catch (_) {
      if (token != _token) return;
      power = ScooterPower.running;
      lastError = 'noReply';
      notifyListeners();
      return;
    }
    if (token != _token) return;
    final start = _rideStart;
    power = ScooterPower.off;
    _rideStart = null;
    if (start != null) {
      final seconds = DateTime.now().difference(start).inSeconds;
      rides.insert(0, RideLog(start: start, seconds: seconds < 1 ? 1 : seconds));
      await _saveRides();
    }
    parking = await rememberParking();
    await _closed();
    notifyListeners();
  }

  Future<void> lockDown() async {
    if (power == ScooterPower.starting || power == ScooterPower.stopping) return;
    lastError = null;
    if (!canStart) await connectScooter();
    if (!canStart) return;
    power = ScooterPower.stopping;
    notifyListeners();
    try {
      await _bike.lock();
      try {
        await _bike.setAccentLight(0, 0, 0, 0);
      } catch (_) {}
    } on BikeCommandException catch (error) {
      power = ScooterPower.running;
      lastError = error.code;
      notifyListeners();
      return;
    }
    power = ScooterPower.off;
    _rideStart = null;
    parking = await rememberParking();
    await _closed();
    notifyListeners();
  }

  Future<void> captureSighting() async {
    final spot = await rememberSighting();
    if (spot == null) return;
    lastSeen = spot;
    notifyListeners();
  }

  Future<void> _closed() async {
    leftOpen = false;
    lastLock = DateTime.now();
    await rememberLeftOpen(false);
    await rememberLockedAt(lastLock!);
    await captureSighting();
  }

  Future<void> toggleTile(String id) async {
    if (!gaugeTileIds.contains(id)) return;
    if (tiles.contains(id)) {
      tiles = [for (final tile in tiles) if (tile != id) tile];
    } else if (tiles.length < 6) {
      tiles = [...tiles, id];
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tilesKey, tiles.join(','));
  }

  Future<ParkingSpot?> saveParking() async {
    final spot = await rememberParking();
    parking = spot;
    notifyListeners();
    return spot;
  }

  void showParking(ParkingSpot? spot) {
    parking = spot;
    notifyListeners();
  }

  void showPackVolts(double? volts) {
    packVolts = volts?.toStringAsFixed(1);
    notifyListeners();
  }

  Future<void> measurePack() async {
    final value = await _bike.readPackVoltage();
    packVolts = value?.toStringAsFixed(1);
    notifyListeners();
  }

  Future<void> refreshWeather() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(timeLimit: Duration(seconds: 8)));
      leaveHint = await readLeaveHint(pos.latitude, pos.longitude);
      airTemp = leaveHint?.temp?.toString() ?? await airTemperature(pos.latitude, pos.longitude);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> openFuelCap() => _bike.openFuelCap();

  Future<void> openTrunk() => _bike.openTrunk();

  Future<void> findScooter() => _bike.findInParkingLot();

  Future<void> _saveRides() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = rides.take(20).map((ride) => '${ride.start.millisecondsSinceEpoch}|${ride.seconds}').join(',');
    await prefs.setString(_ridesKey, raw);
  }

  List<RideLog> _readRides(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    final list = <RideLog>[];
    for (final part in raw.split(',')) {
      final bits = part.split('|');
      if (bits.length != 2) continue;
      final start = int.tryParse(bits[0]);
      final seconds = int.tryParse(bits[1]);
      if (start == null || seconds == null) continue;
      list.add(RideLog(start: DateTime.fromMillisecondsSinceEpoch(start), seconds: seconds));
    }
    return list;
  }

  @override
  void dispose() {
    _watch?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _bike.removeListener(_onBikeLink);
    super.dispose();
  }
}

class RemoteScope extends InheritedNotifier<ScooterRemote> {
  const RemoteScope({required ScooterRemote remote, required super.child, super.key}) : super(notifier: remote);

  static ScooterRemote of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<RemoteScope>();
    assert(scope?.notifier != null, 'ScooterRemote is missing');
    return scope!.notifier!;
  }
}
