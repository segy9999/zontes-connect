import 'dart:math' as math;

import 'package:zontes_connect/core/maps/valhalla_route.dart';

/// السطر اللي يتكتب فوق خريطة الشاشة: التعليمات والمسافة المتبقية في الخطوة.
String navBanner({
  required List<RoutePoint> points,
  required List<RouteStep> steps,
  double? latitude,
  double? longitude,
}) {
  if (latitude == null || longitude == null || points.length < 2) return '';
  final index = _closest(points, latitude, longitude);
  final step = _stepAt(steps, index);
  final left = step == null ? _along(points, index, points.length - 1, latitude, longitude) : _along(points, math.max(index, step.begin), step.end, latitude, longitude);
  final instruction = step?.instruction.trim() ?? '';
  final distance = _distanceLabel(left);
  if (instruction.isEmpty) return distance;
  final short = instruction.length > 42 ? '${instruction.substring(0, 41)}…' : instruction;
  return '$short · $distance';
}

String _distanceLabel(double meters) {
  if (meters < 950) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

RouteStep? _stepAt(List<RouteStep> steps, int index) {
  for (final step in steps) {
    if (index >= step.begin && index < step.end) return step;
  }
  if (steps.isEmpty) return null;
  return steps.last;
}

int _closest(List<RoutePoint> points, double latitude, double longitude) {
  var best = 0;
  var bestMeters = double.infinity;
  for (var i = 0; i < points.length; i++) {
    final meters = _meters(latitude, longitude, points[i].latitude, points[i].longitude);
    if (meters < bestMeters) {
      bestMeters = meters;
      best = i;
    }
  }
  return best;
}

double _along(List<RoutePoint> points, int from, int end, double latitude, double longitude) {
  final last = points.length - 1;
  final stop = end.clamp(0, last);
  final start = from.clamp(0, stop);
  var total = _meters(latitude, longitude, points[start].latitude, points[start].longitude);
  for (var i = start; i < stop; i++) {
    total += _meters(points[i].latitude, points[i].longitude, points[i + 1].latitude, points[i + 1].longitude);
  }
  return total;
}

double _meters(double lat1, double lng1, double lat2, double lng2) {
  const earth = 6371000.0;
  final p1 = lat1 * math.pi / 180;
  final p2 = lat2 * math.pi / 180;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) + math.cos(p1) * math.cos(p2) * math.pow(math.sin(dLng / 2), 2);
  return 2 * earth * math.asin(math.sqrt(a.toDouble()));
}
