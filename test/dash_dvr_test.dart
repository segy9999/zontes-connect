import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:zontes_connect/core/platform/dash_face.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

void main() {
  test('DVR list uses the NConnect video fields', () {
    expect(dvrDateList('{"dateList":["2026-12-08"]}'), ['2026-12-08']);
    expect(dvrTimeList('{"timeBeanList":[{"time":"10:20"}]}'), ['10:20']);
    final clips = dvrClipList('{"videoBeanList":[{"name":"ride.mp4","playUrl":"/mnt/a.mp4","thumbUrl":"/mnt/a.jpg"}]}');
    expect(clips.single.name, 'ride.mp4');
    expect(clips.single.playUrl, 'http://192.168.3.1:7686/mnt/a.mp4');
    final photos = dvrPictureList('{"pictureBeanList":[{"name":"2026-12-08_front.jpg","pictureUrl":"/mnt/p.jpg"}]}');
    expect(photos.single.playUrl, 'http://192.168.3.1:7686/mnt/p.jpg');
    expect(clipDay(photos.single.name), '2026-12-08');
    expect(packVoltageFromReply('*BT,1,10,001,7,1,12.64#'), 12.64);
    expect(packVoltageFromReply('*BT,1,10,001,7,1#'), isNull);
  });

  test('absolute DVR url is not prefixed again', () {
    const base = 'http://192.168.3.1:7686';
    const absolute = 'http://192.168.3.1:7686/mnt/a.mp4';
    expect(dvrAbs(absolute, base), absolute);
    expect(dvrAbs('/mnt/a.mp4', base), absolute);
    expect(dvrAbs('mnt/a.mp4', base), absolute);
    expect(dvrAbs('$base$absolute', base), absolute);
    expect(dvrAbs('$base/$absolute', base), absolute);
    final clips = dvrClipList(
      '{"videoBeanList":[{"name":"m.1122_00-28-15_2025-01-01.mp4","playUrl":"$absolute"}]}',
      base: base,
    );
    expect(clips.single.playUrl, absolute);
    expect(clips.single.playUrl.split('192.168.3.1:7686').length, 2);
  });

  test('dash layout is split unless the rider picks map only', () {
    expect(dashLayoutName('map'), 'map');
    expect(dashLayoutName('split'), 'split');
    expect(dashLayoutName(null), 'split');
    expect(dashLayoutName('gauge'), 'split');
  });

  test('a different camera port is rewritten onto the gateway that answered', () {
    const base = 'http://192.168.3.1:7686';
    expect(dvrAbs('http://192.168.3.1:80/mnt/a.mp4', base), 'http://192.168.3.1:7686/mnt/a.mp4');
    expect(dvrAbs('http://192.168.49.1:8080/mnt/a.mp4', 'http://192.168.49.1:7686'), 'http://192.168.49.1:7686/mnt/a.mp4');
    expect(dvrLocalName('clip', 'http://192.168.3.1:7686/mnt/ride.mp4', image: false), 'ride.mp4');
    expect(dvrLocalName('morning', 'http://192.168.3.1:7686/mnt/morning', image: false), 'morning.mp4');
  });

  test('every gauge menu style has an encoder face', () {
    for (final style in DashStyle.values) {
      expect(dashFaceFor(style.name).id, style.name);
    }
    expect(dashFaceFor('vice').asset, 'assets/gauges/gauge_vice.jpg');
    expect(dashFaceFor('night').accent, isNot(dashFaceFor('vice').accent));
    expect(dashFaceFor('photo').asset, isNull);
    expect(dashFaceFor('berlint').fill, isNot(dashFaceFor('carbon').fill));
    expect(dashFaceFor('radar').accent, 0x39FF14);
  });

  test('speed stays 0 until the phone is actually moving', () {
    expect(kmhFromFix(speedMps: 3 / 3.6, accuracyMeters: 8), 0);
    expect(kmhFromFix(speedMps: 4.4 / 3.6, accuracyMeters: 12), 0);
    expect(kmhFromFix(speedMps: 18 / 3.6, accuracyMeters: 120), 0);
    expect(kmhFromFix(speedMps: 18 / 3.6, accuracyMeters: 8), 18);
    expect(kmhFromFix(speedMps: -1, accuracyMeters: 5), 0);
    expect(kmhFromFix(speedMps: double.nan, accuracyMeters: 5), 0);
    final noisy = Position(
      longitude: 31,
      latitude: 30,
      timestamp: DateTime.utc(2026),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 3 / 3.6,
      speedAccuracy: 1,
    );
    expect(kmhFromPosition(noisy), 0);
  });
}
