import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/protocol/carbit_video.dart';

void main() {
  test('picture request uses the NConnect 16-byte video reply', () {
    final body = Uint8List(32);
    final view = ByteData.sublistView(body);
    view.setInt16(0, 802, Endian.little);
    view.setInt16(2, 482, Endian.little);
    view.setInt32(4, 30, Endian.little);
    view.setInt32(8, 0, Endian.little);
    body[29] = 1;
    final command = CarbitVideoCommand(16, 7, body);
    final answer = carbitVideoAnswer(command);
    expect(answer.kind, CarbitVideoKind.reply);
    expect(answer.width, 800);
    expect(answer.height, 480);
    final frame = answer.bytes!;
    final header = ByteData.sublistView(frame);
    expect(header.getInt16(0, Endian.little), 17);
    expect(header.getUint16(2, Endian.little), 9);
    expect(header.getInt32(4, Endian.little), 7);
    final payload = ByteData.sublistView(frame, 8);
    expect(payload.getInt32(0, Endian.little), 2);
    expect(payload.getInt16(4, Endian.little), 800);
    expect(payload.getInt16(6, Endian.little), 480);
    expect(frame[16], 1);
  });

  test('video state and frame request follow m2024c', () {
    final state = carbitVideoAnswer(CarbitVideoCommand(96, 3, Uint8List(0)));
    expect(utf8.decode(state.bytes!.sublist(8)), '{"state":0}');
    final frame = carbitVideoAnswer(CarbitVideoCommand(114, 1, Uint8List(0)));
    expect(frame.kind, CarbitVideoKind.frame);
    expect(frame.bytes, isNull);
    final odd = carbitVideoAnswer(CarbitVideoCommand(17, 1, Uint8List(0)));
    expect(odd.kind, CarbitVideoKind.ignore);
  });
}
