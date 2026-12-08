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
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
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
    final spot = ParkingSpot(latitude: pos.latitude, longitude: pos.longitude, at: DateTime.now());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_parkingKey, '${spot.latitude},${spot.longitude},${spot.at.millisecondsSinceEpoch}');
    return spot;
  } catch (_) {
    return null;
  }
}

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
