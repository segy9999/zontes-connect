import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';

void main() {
  test('DVR list uses the NConnect video fields', () {
    expect(dvrDateList('{"dateList":["2026-12-08"]}'), ['2026-12-08']);
    expect(dvrTimeList('{"timeBeanList":[{"time":"10:20"}]}'), ['10:20']);
    final clips = dvrClipList('{"videoBeanList":[{"name":"ride.mp4","playUrl":"/mnt/a.mp4","thumbUrl":"/mnt/a.jpg"}]}');
    expect(clips.single.name, 'ride.mp4');
    expect(clips.single.playUrl, 'http://192.168.3.1:7686/mnt/a.mp4');
  });
}
