import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';

enum LinkState { disconnected, connecting, connected, error }

enum ScooterPower { off, starting, running, stopping }

enum DashStyle { vice, berlint, carbon, horizon, orbit, bars, radar, photo }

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
  static const rangeKm = 120;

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
    if (state == AppLifecycleState.resumed) unawaited(_readPhoneBattery());
  }

  Future<void> _readPhoneBattery() async {
    try {
      final level = await Battery().batteryLevel;
      if (level == phoneBattery) return;
      phoneBattery = level;
      notifyListeners();
    } catch (_) {}
  }

  static const _dashKey = 'zc_remote_dash';
  static const _photoKey = 'zc_remote_photo';
  static const _scaleKey = 'zc_remote_scale';
  static const _ridesKey = 'zc_remote_rides';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    dash = DashStyleNames.parse(prefs.getString(_dashKey));
    photoPath = prefs.getString(_photoKey);
    photoScale = prefs.getDouble(_scaleKey) ?? 1;
    link = LinkState.disconnected;
    rides
      ..clear()
      ..addAll(_readRides(prefs.getString(_ridesKey)));
    notifyListeners();
  }

  bool get canStart => link == LinkState.connected && _bike.isConnected;

  void _onBikeLink() {
    if (_bike.isConnected || link != LinkState.connected) return;
    link = LinkState.disconnected;
    if (power != ScooterPower.off) {
      power = ScooterPower.off;
      _token++;
      _rideStart = null;
    }
    notifyListeners();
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
    } on BikeCommandException catch (error) {
      lastError = error.code;
      link = LinkState.error;
    } catch (_) {
      lastError = 'noReply';
      link = LinkState.error;
    }
    notifyListeners();
  }

  Future<void> setDash(DashStyle value) async {
    dash = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dashKey, value.name);
  }

  Future<void> setPhoto(String? path) async {
    photoPath = path;
    if (path != null) dash = DashStyle.photo;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (path == null) {
      await prefs.remove(_photoKey);
    } else {
      await prefs.setString(_photoKey, path);
      await prefs.setString(_dashKey, DashStyle.photo.name);
    }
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
      }
      if (token != _token) return;
      power = ScooterPower.running;
      link = LinkState.connected;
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
    notifyListeners();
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
