import 'dart:convert';
import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ParkingSpot {
  const ParkingSpot({required this.latitude, required this.longitude, required this.at});

  final double latitude;
  final double longitude;
  final DateTime at;

  String get walkedFor {
    final minutes = DateTime.now().difference(at).inMinutes;
    if (minutes < 1) return '1m';
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    return '${hours}h ${minutes % 60}m';
  }
}

const _parkingKey = 'zc_parking';

Future<ParkingSpot?> loadParking() async {
  final raw = (await SharedPreferences.getInstance()).getString(_parkingKey);
  if (raw == null) return null;
  final bits = raw.split(',');
  if (bits.length != 3) return null;
  final lat = double.tryParse(bits[0]);
  final lng = double.tryParse(bits[1]);
  final at = int.tryParse(bits[2]);
  if (lat == null || lng == null || at == null) return null;
  return ParkingSpot(latitude: lat, longitude: lng, at: DateTime.fromMillisecondsSinceEpoch(at));
}

Future<ParkingSpot?> rememberParking() async {
  final spot = await _readPosition();
  if (spot == null) return null;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_parkingKey, '${spot.latitude},${spot.longitude},${spot.at.millisecondsSinceEpoch}');
  return spot;
}

const _seenKey = 'zc_seen';
const _lockAtKey = 'zc_last_lock';
const _leftOpenKey = 'zc_left_open';

Future<ParkingSpot?> loadSighting() => _loadSpot(_seenKey);

Future<ParkingSpot?> rememberSighting() async {
  final spot = await _readPosition();
  if (spot == null) return loadSighting();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_seenKey, '${spot.latitude},${spot.longitude},${spot.at.millisecondsSinceEpoch}');
  return spot;
}

Future<DateTime?> loadLastLock() async {
  final millis = (await SharedPreferences.getInstance()).getInt(_lockAtKey);
  if (millis == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(millis);
}

Future<void> rememberLockedAt(DateTime at) async {
  await (await SharedPreferences.getInstance()).setInt(_lockAtKey, at.millisecondsSinceEpoch);
}

Future<bool> loadLeftOpen() async => (await SharedPreferences.getInstance()).getBool(_leftOpenKey) ?? false;

Future<void> rememberLeftOpen(bool open) async {
  await (await SharedPreferences.getInstance()).setBool(_leftOpenKey, open);
}

Future<ParkingSpot?> _loadSpot(String key) async {
  final raw = (await SharedPreferences.getInstance()).getString(key);
  if (raw == null) return null;
  final bits = raw.split(',');
  if (bits.length != 3) return null;
  final lat = double.tryParse(bits[0]);
  final lng = double.tryParse(bits[1]);
  final at = int.tryParse(bits[2]);
  if (lat == null || lng == null || at == null) return null;
  return ParkingSpot(latitude: lat, longitude: lng, at: DateTime.fromMillisecondsSinceEpoch(at));
}

Future<ParkingSpot?> _readPosition() async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    Position? pos = await Geolocator.getLastKnownPosition();
    final fresh = pos != null && DateTime.now().difference(pos.timestamp).inMinutes < 3;
    if (!fresh) {
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 6)),
        );
      } catch (_) {}
    }
    pos ??= await Geolocator.getLastKnownPosition();
    if (pos == null) return null;
    return ParkingSpot(latitude: pos.latitude, longitude: pos.longitude, at: DateTime.now());
  } catch (_) {
    return null;
  }
}

class LeaveHint {
  const LeaveHint({required this.temp, required this.hot, required this.rain});

  final int? temp;
  final bool hot;
  final bool rain;
}

Future<LeaveHint?> readLeaveHint(double latitude, double longitude) async {
  final client = HttpClient();
  try {
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast?latitude=$latitude&longitude=$longitude&current=temperature_2m,precipitation,weather_code',
    );
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
    final response = await request.close().timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    final body = jsonDecode(await response.transform(utf8.decoder).join());
    final current = body is Map ? body['current'] : null;
    if (current is! Map) return null;
    final temp = current['temperature_2m'];
    final rainAmount = current['precipitation'];
    final code = current['weather_code'];
    final degrees = temp is num ? temp.round() : null;
    final wet = (rainAmount is num && rainAmount > 0) || (code is num && _raining(code.toInt()));
    return LeaveHint(temp: degrees, hot: degrees != null && degrees >= 35, rain: wet);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

bool _raining(int code) => (code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95;

Future<String?> airTemperature(double latitude, double longitude) async {
  final client = HttpClient();
  try {
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast?latitude=$latitude&longitude=$longitude&current=temperature_2m',
    );
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
    final response = await request.close().timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    final body = jsonDecode(await response.transform(utf8.decoder).join());
    final value = body is Map ? body['current'] : null;
    final temp = value is Map ? value['temperature_2m'] : null;
    if (temp is num) return temp.round().toString();
    return null;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
