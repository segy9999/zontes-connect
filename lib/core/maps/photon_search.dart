import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:zontes_connect/core/platform/carbit_capture.dart';

/// بحث الأماكن زي NConnect على الآيفون: `https://photon.komoot.io/api/?q=`
Future<List<DashPlace>> searchPhotonPlaces(
  String query, {
  double? nearLat,
  double? nearLng,
  int limit = 8,
}) async {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return const [];
  final params = <String, String>{
    'q': trimmed,
    'limit': '$limit',
    'lang': 'ar',
  };
  if (nearLat != null && nearLng != null) {
    params['lat'] = nearLat.toStringAsFixed(5);
    params['lon'] = nearLng.toStringAsFixed(5);
  }
  final uri = Uri.https('photon.komoot.io', '/api/', params);
  try {
    final response = await http.get(uri, headers: {'User-Agent': 'ZontesConnect/0.1 (iPhone dash)'}).timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final features = decoded['features'];
    if (features is! List) return const [];
    final out = <DashPlace>[];
    for (final feature in features) {
      if (feature is! Map) continue;
      final geometry = feature['geometry'];
      final properties = feature['properties'];
      if (geometry is! Map || properties is! Map) continue;
      final coords = geometry['coordinates'];
      if (coords is! List || coords.length < 2) continue;
      final lng = (coords[0] as num?)?.toDouble();
      final lat = (coords[1] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      final name = _photonName(properties);
      if (name.isEmpty) continue;
      out.add(DashPlace(name, lat, lng));
    }
    return out;
  } catch (_) {
    return const [];
  }
}

String _photonName(Map properties) {
  final name = properties['name']?.toString().trim();
  final street = properties['street']?.toString().trim();
  final city = properties['city']?.toString().trim() ?? properties['county']?.toString().trim();
  final parts = <String>[
    if (name != null && name.isNotEmpty) name,
    if ((name == null || name.isEmpty) && street != null && street.isNotEmpty) street,
    if (city != null && city.isNotEmpty) city,
  ];
  return parts.join(' · ');
}
