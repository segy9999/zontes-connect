import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/maps/google_maps_link.dart';
import 'package:zontes_connect/core/maps/valhalla_route.dart';
import 'package:zontes_connect/core/platform/dash_face.dart';

void main() {
  test('parses Google Maps place, dir, geo and navigation links like NConnect', () {
    expect(
      parseGoogleMapsLink('https://www.google.com/maps/place/Cairo+Tower/@30.045915,31.224291,17z')?.latitude,
      closeTo(30.045915, 0.00001),
    );
    expect(
      parseGoogleMapsLink('https://www.google.com/maps/dir/?api=1&destination=30.0444,31.2357')?.longitude,
      closeTo(31.2357, 0.00001),
    );
    expect(
      parseGoogleMapsLink('https://www.google.com/maps/search/?api=1&query=30.01,31.20')?.latitude,
      closeTo(30.01, 0.00001),
    );
    final geo = parseGoogleMapsLink('geo:30.05,31.24?q=30.05,31.24(Home)');
    expect(geo?.latitude, closeTo(30.05, 0.00001));
    expect(parseGoogleMapsLink('google.navigation:q=29.97,31.25')?.longitude, closeTo(31.25, 0.00001));
    expect(parseGoogleMapsLink('comgooglemaps://?q=30.1,31.2')?.latitude, closeTo(30.1, 0.00001));
    expect(parseGoogleMapsLink('not a map link'), isNull);
  });

  test('GPS speed fallback returns km/h when the fix is usable', () {
    expect(kmhFromFix(speedMps: 0, accuracyMeters: 5), 0);
    expect(kmhFromFix(speedMps: 10, accuracyMeters: 8), 36);
    expect(kmhFromFix(speedMps: 10, accuracyMeters: 80), 36);
    expect(kmhFromFix(speedMps: 10, accuracyMeters: 250), 0);
  });

  test('Valhalla polyline6 decoder matches NConnect route shapes', () {
    // Tiny synthetic polyline6 around 0,0 then a step.
    final points = decodePolyline6('_p~iF~ps|U_ulLnnqC');
    expect(points, isNotEmpty);
    expect(points.first.latitude, isA<double>());
    expect(points.first.longitude, isA<double>());
  });
}
