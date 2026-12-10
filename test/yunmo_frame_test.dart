import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/protocol/yunmo_frame.dart';

void main() {
  test('Yunmo command matches NConnect encodeCmd', () {
    final frame = yunmoEncode(0x11, [0x01, 0x02, 0x03]);
    expect(frame.sublist(0, 8), [0xFE, 0xFE, 0xFE, 0xFE, 0x11, 0x00, 0x03, 0x03]);
    expect(frame.sublist(8, 11), [1, 2, 3]);
    final decoded = yunmoDecode(frame);
    expect(decoded?.cmd, 0x11);
    expect(decoded?.payload, Uint8List.fromList([1, 2, 3]));
  });

  test('Yunmo rejects a bad checksum the way readCmd does', () {
    final frame = yunmoEncode(1, [9]);
    frame[frame.length - 1] ^= 0xff;
    expect(yunmoDecode(frame), isNull);
  });

  test('size query and disconnect are the commands run and stop send', () {
    expect(yunmoEncode(yunmoSizeQueryCmd, const []).elementAt(4), 0xB0);
    expect(yunmoEncode(yunmoDisconnectCmd, const []).elementAt(4), 0xA0);
    expect(yunmoDashWidth, 1024);
    expect(yunmoDashHeight, 464);
  });

  test('empty Yunmo payload is still a full header plus checksum', () {
    final frame = yunmoEncode(2, const []);
    expect(frame.length, 9);
    expect(yunmoDecode(frame)?.payload, isEmpty);
  });
}
