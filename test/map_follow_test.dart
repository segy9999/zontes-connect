import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/maps/map_follow.dart';
import 'package:zontes_connect/core/maps/valhalla_route.dart';

void main() {
  test('follow camera rises at the NConnect speed steps', () {
    expect(followAltitudeMeters(0), 450);
    expect(followAltitudeMeters(19), 450);
    expect(followAltitudeMeters(20), 700);
    expect(followAltitudeMeters(39), 700);
    expect(followAltitudeMeters(60), 1600);
    expect(followAltitudeMeters(90), 2200);
  });

  test('a motorcycle route is packed as lat lng pairs and keeps the end', () {
    final points = [for (var i = 0; i < 5; i++) RoutePoint(30 + i / 100, 31 + i / 100)];
    final packed = packRoute(points);
    expect(packed.length, 10);
    expect(packed.first, 30);
    expect(packed[1], 31);
    expect(packed[packed.length - 2], points.last.latitude);
    expect(packed.last, points.last.longitude);
    expect(packRoute(const []), isEmpty);
  });
}
