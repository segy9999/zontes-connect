import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:zontes_connect/core/platform/dash_face.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';
import 'package:zontes_connect/core/protocol/dash_movie.dart';
import 'package:zontes_connect/core/protocol/dash_telem.dart';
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

  test('dash layout keeps map, gauge, and both', () {
    expect(dashLayoutName('map'), 'map');
    expect(dashLayoutName('gauge'), 'gauge');
    expect(dashLayoutName('split'), 'split');
    expect(dashLayoutName(null), 'split');
  });

  test('scooter telemetry is the UDP reply, not a made-up speed', () {
    final packet = parseDashTelem('NC_TELEM|spd=27|rpm=4100|fb=2.30|rb=2.51|bat=12.6|');
    expect(packet?.speedKmh, 27);
    expect(vehicleKmh(packet?.speedKmh), 27);
    expect(vehicleRpm(packet?.rpm), 4100);
    expect(tireBar(packet?.frontBar), 2.30);
    expect(tireBar(packet?.rearBar), 2.51);
    expect(parseDashTelem('NC_THEME_OK|spd=4|rpm=900|tpms=2.1/2.4|')?.speedKmh, 4);
    expect(vehicleKmh(4), 4);
    expect(parseDashTelem('spd=36|rpm=2500|fb=2.2|rb=2.4|')?.speedKmh, 36);
    expect(parseDashTelem('NC_TELEM|spd=20|rpm=2.3|fb=2.1|rb=2.4|')?.rpm, 2300);
    expect(parseDashTelem('speed=20|rotarySpeed=2300|')?.speedKmh, 20);
    expect(parseDashTelem('PING'), isNull);
    expect(vehicleKmh(null), 0);
    expect(vehicleRpm(null), 0);
    expect(tireBar(null), isNull);
  });

  test('a 1 MiB camera window asks for the next range', () {
    expect(nextDashByte(status: 200, requestOffset: 0, bodyLength: 1048576), 1048576);
    expect(nextDashByte(status: 206, requestOffset: 1048576, bodyLength: 1000, total: 3000000), 1049576);
    expect(nextDashByte(status: 206, requestOffset: 0, bodyLength: 1048576, total: 1048576), 1048576);
    expect(nextDashByte(status: 206, requestOffset: 1048576, bodyLength: 1048576, total: 1048576), 2097152);
    expect(nextDashByte(status: 206, requestOffset: 2097152, bodyLength: 400, total: 2097552), isNull);
    expect(nextDashByte(status: 200, requestOffset: 0, bodyLength: 500000, total: 500000), isNull);
    expect(nextDashByte(status: 200, requestOffset: 1048576, bodyLength: 1048576), isNull);
    expect(nextDashByte(status: 416, requestOffset: 1048576, bodyLength: 0), isNull);
    expect(sniffDashMedia('<html>missing'.codeUnits).kind, DashContainer.text);
    expect(sniffDashMedia([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70]).kind, DashContainer.mp4);
  });

  test('mpeg-ts from the camera becomes an mp4 container', () async {
    final ts = BytesBuilder();
    ts.add(tsPacket(pid: 0, start: true, counter: 0, payload: [0, 0x00, 0xB0, 0x0D, 0x00, 0x01, 0xC1, 0x00, 0x00, 0x00, 0x01, 0xE1, 0x00, 0, 0, 0, 0]));
    ts.add(tsPacket(pid: 0x100, start: true, counter: 0, payload: [0, 0x02, 0xB0, 0x12, 0x00, 0x01, 0xC1, 0x00, 0x00, 0xE1, 0x00, 0xF0, 0x00, 0x1B, 0xE1, 0x01, 0xF0, 0x00, 0, 0, 0, 0]));
    final es = <int>[
      0,
      0,
      0,
      1,
      0x09,
      0xF0,
      0,
      0,
      0,
      1,
      0x67,
      0x42,
      0x00,
      0x1E,
      0,
      0,
      0,
      1,
      0x68,
      0xCE,
      0x06,
      0xE2,
      0,
      0,
      0,
      1,
      0x65,
      0x88,
      0x84,
      0x00,
    ];
    final pes = <int>[
      0x00,
      0x00,
      0x01,
      0xE0,
      0x00,
      0x00,
      0x80,
      0x80,
      0x05,
      0x21,
      0x00,
      0x01,
      0x00,
      0x01,
      ...es,
    ];
    ts.add(tsPacket(pid: 0x101, start: true, counter: 0, payload: pes));
    final src = File('${Directory.systemTemp.path}/zc_test.ts');
    final dest = File('${Directory.systemTemp.path}/zc_test.mp4');
    await src.writeAsBytes(ts.toBytes());
    expect(await remuxTransportFile(src, dest), isTrue);
    final movie = await dest.readAsBytes();
    expect(String.fromCharCodes(movie.sublist(4, 8)), 'ftyp');
    expect(String.fromCharCodes(movie).contains('avcC'), isTrue);
    expect(String.fromCharCodes(movie).contains('mdat'), isTrue);
    await src.delete();
    await dest.delete();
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

  test('GPS speed fills the gauge when scooter telem is missing, like NConnect', () {
    expect(kmhFromFix(speedMps: 18 / 3.6, accuracyMeters: 8), 18);
    expect(kmhFromFix(speedMps: 18 / 3.6, accuracyMeters: 80), 18);
    expect(kmhFromFix(speedMps: 18 / 3.6, accuracyMeters: 250), 0);
    expect(kmhFromFix(speedMps: double.nan, accuracyMeters: 5), 0);
    expect(vehicleKmh(null), 0);
    expect(vehicleKmh(27), 27);
    final moving = Position(
      longitude: 31,
      latitude: 30,
      timestamp: DateTime.utc(2026),
      accuracy: 8,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 18 / 3.6,
      speedAccuracy: 1,
    );
    expect(kmhFromPosition(moving), 18);
    final tires = parseTireBars([1, 0, 23, 30, 80]);
    expect(tires.front, 2.3);
    expect(tires.rear, isNull);
    final json = parseCarbitVehicleJson('{"data":{"speed":"41","rotarySpeed":"3200","tirePressure":["230","251"]}}');
    expect(json?.speedKmh, 41);
    expect(json?.rpm, 3200);
    expect(json?.frontBar, closeTo(2.3, 0.001));
    expect(json?.rearBar, closeTo(2.51, 0.001));
  });
}
