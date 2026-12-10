import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

const recentPlacesKey = 'zc_recent_places';
const dashRouteKey = 'zc_dest_route';

class SavedPlace {
  const SavedPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.route = '',
  });

  final String name;
  final double latitude;
  final double longitude;
  final String route;

  Map<String, Object> toJson() => {
        'name': name,
        'lat': latitude,
        'lng': longitude,
        'route': route,
      };

  static SavedPlace? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name']?.toString().trim() ?? '';
    final lat = (raw['lat'] as num?)?.toDouble();
    final lng = (raw['lng'] as num?)?.toDouble();
    if (name.isEmpty || lat == null || lng == null) return null;
    return SavedPlace(name: name, latitude: lat, longitude: lng, route: raw['route']?.toString() ?? '');
  }
}

bool sameSpot(SavedPlace a, SavedPlace b) {
  return (a.latitude - b.latitude).abs() < 0.0004 && (a.longitude - b.longitude).abs() < 0.0004;
}

Future<List<SavedPlace>> loadRecentPlaces() async {
  final raw = (await SharedPreferences.getInstance()).getString(recentPlacesKey);
  if (raw == null || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded.map(SavedPlace.fromJson).whereType<SavedPlace>().toList();
  } catch (_) {
    return const [];
  }
}

/// آخر الوجهات على الموبايل، الأحدث أولاً. NConnect ما بيحتفظش بقائمة زي دي.
Future<void> rememberPlace(SavedPlace place) async {
  final current = await loadRecentPlaces();
  final next = [
    place,
    ...current.where((item) => !sameSpot(item, place)),
  ].take(8).toList();
  await (await SharedPreferences.getInstance()).setString(
    recentPlacesKey,
    jsonEncode(next.map((item) => item.toJson()).toList()),
  );
}

Future<String?> loadDashRouteLine() async {
  final line = (await SharedPreferences.getInstance()).getString(dashRouteKey);
  if (line == null || line.isEmpty) return null;
  return line;
}

Future<void> setDashRouteLine(String? line) async {
  final prefs = await SharedPreferences.getInstance();
  final trimmed = line?.trim() ?? '';
  if (trimmed.isEmpty) {
    await prefs.remove(dashRouteKey);
  } else {
    await prefs.setString(dashRouteKey, trimmed);
  }
}
