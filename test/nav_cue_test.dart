import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/maps/nav_cue.dart';
import 'package:zontes_connect/core/maps/valhalla_route.dart';

void main() {
  final points = [
    const RoutePoint(30.000, 31.000),
    const RoutePoint(30.001, 31.000),
    const RoutePoint(30.002, 31.000),
  ];
  final steps = [
    const RouteStep(instruction: 'اتجه شمالاً', meters: 111, begin: 0, end: 1),
    const RouteStep(instruction: 'واصل شمالاً', meters: 111, begin: 1, end: 2),
  ];

  test('the banner names the maneuver the rider is still on', () {
    final first = navBanner(points: points, steps: steps, latitude: 30.000, longitude: 31.000);
    expect(first, contains('اتجه شمالاً'));
    expect(first, contains('m'));

    final second = navBanner(points: points, steps: steps, latitude: 30.001, longitude: 31.000);
    expect(second, contains('واصل شمالاً'));
  });

  test('without steps the banner is the distance left on the line', () {
    final banner = navBanner(points: points, steps: const [], latitude: 30.000, longitude: 31.000);
    expect(banner, isNot(contains('·')));
    expect(banner, contains('m'));
    expect(navBanner(points: points, steps: steps, latitude: null, longitude: 31), isEmpty);
  });
}
