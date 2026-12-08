import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';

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
}
