import 'dart:convert';

import 'package:http/http.dart' as http;

class RoutePoint {
  const RoutePoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

class RouteStep {
  const RouteStep({required this.instruction, required this.meters, required this.begin, required this.end});

  final String instruction;
  final double meters;
  final int begin;
  final int end;
}

class DashRoute {
  const DashRoute({required this.points, required this.meters, required this.seconds, this.summary = '', this.steps = const []});

  final List<RoutePoint> points;
  final double meters;
  final double seconds;
  final String summary;
  final List<RouteStep> steps;
}

/// توجيه دراجة زي NConnect: Valhalla `motorcycle` على openstreetmap.de
Future<List<DashRoute>> fetchMotorcycleRoutes({
  required double fromLat,
  required double fromLng,
  required double toLat,
  required double toLng,
  int alternatives = 2,
  String language = 'ar',
}) async {
  final body = {
    'locations': [
      {'lat': fromLat, 'lon': fromLng},
      {'lat': toLat, 'lon': toLng},
    ],
    'costing': 'motorcycle',
    'directions_options': {'units': 'kilometers', 'language': language},
    'alternates': alternatives.clamp(0, 2),
  };
  final uri = Uri.parse('https://valhalla1.openstreetmap.de/route?json=${Uri.encodeQueryComponent(jsonEncode(body))}');
  try {
    final response = await http.get(uri, headers: {'User-Agent': 'ZontesConnect/0.1 (iPhone dash)'}).timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final trips = <Map>[];
    final trip = decoded['trip'];
    if (trip is Map) trips.add(trip);
    final alts = decoded['alternates'];
    if (alts is List) {
      for (final item in alts) {
        if (item is Map && item['trip'] is Map) trips.add(item['trip'] as Map);
      }
    }
    final out = <DashRoute>[];
    for (final item in trips) {
      final summary = item['summary'];
      final legs = item['legs'];
      if (summary is! Map || legs is! List || legs.isEmpty) continue;
      final leg = legs.first;
      if (leg is! Map) continue;
      final shape = leg['shape']?.toString();
      if (shape == null || shape.isEmpty) continue;
      final points = decodePolyline6(shape);
      if (points.length < 2) continue;
      out.add(
        DashRoute(
          points: points,
          meters: ((summary['length'] as num?)?.toDouble() ?? 0) * 1000,
          seconds: (summary['time'] as num?)?.toDouble() ?? 0,
          summary: '${((summary['length'] as num?)?.toStringAsFixed(1) ?? '?')} km · ${((summary['time'] as num?)?.toInt() ?? 0) ~/ 60} min',
          steps: _steps(leg),
        ),
      );
    }
    return out;
  } catch (_) {
    return const [];
  }
}

/// Polyline6 كما يرجّعه Valhalla.
List<RoutePoint> decodePolyline6(String encoded) {
  final coords = <RoutePoint>[];
  var index = 0;
  var lat = 0;
  var lng = 0;
  while (index < encoded.length) {
    var result = 0;
    var shift = 0;
    int b;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20 && index < encoded.length);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    result = 0;
    shift = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20 && index < encoded.length);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    coords.add(RoutePoint(lat / 1e6, lng / 1e6));
  }
  return coords;
}

List<RouteStep> _steps(Map leg) {
  final raw = leg['maneuvers'];
  if (raw is! List) return const [];
  final out = <RouteStep>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final text = (item['instruction'] ?? '').toString().trim();
    if (text.isEmpty) continue;
    final begin = (item['begin_shape_index'] as num?)?.toInt() ?? 0;
    final end = (item['end_shape_index'] as num?)?.toInt() ?? begin;
    final meters = ((item['length'] as num?)?.toDouble() ?? 0) * 1000;
    out.add(RouteStep(instruction: text, meters: meters, begin: begin, end: end));
  }
  return out;
}
