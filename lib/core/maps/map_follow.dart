import 'package:zontes_connect/core/maps/valhalla_route.dart';

/// ارتفاع الكاميرا بالمتر. نفس عتبات NConnect: 20 و 40 و 60 و 90 كم/س.
double followAltitudeMeters(int speedKmh) {
  if (speedKmh < 20) return 450;
  if (speedKmh < 40) return 700;
  if (speedKmh < 60) return 1100;
  if (speedKmh < 90) return 1600;
  return 2200;
}

/// خط Valhalla يتبعت للخريطة كأزواج lat,lng. أكتر من 400 نقطة تتلم عشان الإطار يفضل خفيف.
List<double> packRoute(List<RoutePoint> points) {
  if (points.isEmpty) return const [];
  final step = points.length <= 400 ? 1 : (points.length / 400).ceil();
  final out = <double>[];
  for (var i = 0; i < points.length; i += step) {
    out
      ..add(points[i].latitude)
      ..add(points[i].longitude);
  }
  final last = points.last;
  if (out.length < 2 || out[out.length - 2] != last.latitude || out.last != last.longitude) {
    out
      ..add(last.latitude)
      ..add(last.longitude);
  }
  return out;
}
