import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/protocol/carbit_frame.dart';
import 'package:zontes_connect/core/protocol/carbit_phone.dart';

void main() {
  test('hello frame matches the NConnect 0.14.10 call', () {
    final json = carbitHelloJson();
    expect(json, '{"phoneType":"Android","packageName":"com.cfmoto.cfmotointernational"}');
    final frame = carbitFrame(carbitHelloCmd, utf8.encode(json));
    final view = ByteData.sublistView(frame);
    expect(view.getUint32(0, Endian.little), 1879048208);
    expect(view.getUint32(4, Endian.little), frame.length);
    expect(view.getUint32(8, Endian.little), (1879048208 ^ frame.length) & 0xFFFFFFFF);
    expect(view.getUint32(12, Endian.little), 0);
    expect(utf8.decode(frame.sublist(16)), json);
    final parsed = carbitParse(Uint8List.fromList(frame.sublist(0, 16)), Uint8List.fromList(frame.sublist(16)));
    expect(parsed?.cmd, carbitHelloCmd);
    expect(parsed?.text, json);
  });

  test('serial check reply uses the NConnect field order', () {
    expect(
      carbitSnJson('06k8', 'easy_conn'),
      '{"isOk":true,"errCode":0,"errMsg":"","id":"06k8","client_set":"easy_conn"}',
    );
    expect(carbitJsonField('{"sn":"06k8","client_set":"easy_conn"}', 'sn'), '06k8');
    expect(carbitJsonField('{"sn":"06k8","client_set":"easy_conn"}', 'client_set'), 'easy_conn');
  });

  test('dash introduction uses the NConnect 65552 fields', () {
    final intro = CarbitPhone().intro('A003');
    expect(intro.startsWith('{"pxcVersion":"1.0.2","phoneUUID":'), isTrue);
    expect(intro.contains('"phoneOs":"Android","package":"com.cfmoto.cfmotointernational","versionCode":126,"token":0,'), isTrue);
    expect(intro.contains('"bluetoothName":"NConnect","supportH264IFrame":true,"supportFunction":0}'), isTrue);
    final key = carbitJsonField(intro, 'pubkey');
    expect(key, isNotNull);
    expect(base64Decode(key!).first, 0x30);
  });
}
