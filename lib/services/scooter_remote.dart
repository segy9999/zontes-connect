import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LinkState { disconnected, connecting, connected, error }

enum ScooterPower { off, starting, running, stopping }

enum DashStyle { digital, round, hud, minimal, photo }

class RideLog {
  const RideLog({required this.start, required this.seconds});

  final DateTime start;
  final int seconds;
}

class ScooterRemote extends ChangeNotifier {
  LinkState link = LinkState.connected;
  ScooterPower power = ScooterPower.off;
  DashStyle dash = DashStyle.digital;
  String? photoPath;
  double photoScale = 1;
  final rides = <RideLog>[];

  static const battery = 78;
  static const speed = 0;
  static const rangeKm = 120;

  int _token = 0;
  DateTime? _rideStart;

  static const _dashKey = 'zc_remote_dash';
  static const _photoKey = 'zc_remote_photo';
  static const _scaleKey = 'zc_remote_scale';
  static const _linkKey = 'zc_remote_link';
  static const _ridesKey = 'zc_remote_rides';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    dash = DashStyle.values.asNameMap()[prefs.getString(_dashKey) ?? ''] ?? DashStyle.digital;
    photoPath = prefs.getString(_photoKey);
    photoScale = prefs.getDouble(_scaleKey) ?? 1;
    link = LinkState.values.asNameMap()[prefs.getString(_linkKey) ?? ''] ?? LinkState.connected;
    rides
      ..clear()
      ..addAll(_readRides(prefs.getString(_ridesKey)));
    notifyListeners();
  }

  Future<void> setLink(LinkState value) async {
    link = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_linkKey, value.name);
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
    if (power == ScooterPower.off) {
      power = ScooterPower.starting;
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (token != _token) return;
      power = ScooterPower.running;
      _rideStart = DateTime.now();
      notifyListeners();
      return;
    }
    power = ScooterPower.stopping;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 900));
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
}

class RemoteScope extends InheritedNotifier<ScooterRemote> {
  const RemoteScope({required ScooterRemote remote, required super.child, super.key}) : super(notifier: remote);

  static ScooterRemote of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<RemoteScope>();
    assert(scope?.notifier != null, 'ScooterRemote is missing');
    return scope!.notifier!;
  }
}
