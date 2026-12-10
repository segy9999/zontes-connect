import 'dart:convert';
import 'dart:typed_data';

/// إطار Carbit كما يبنيه NConnect 0.14.10 في `Wk1.m6431C` و `C0429Go.m2028i`.
/// أربعة أعداد little-endian: الأمر، الطول الكلي، الأمر XOR الطول، ثم صفر، ثم الحمولة.
const carbitHelloCmd = 1879048208;
const carbitSnCmd = 66528;
const carbitSnResultCmd = 131520;
const carbitCarDataCmd = 131072;
const carbitMapJsonCmd = 131104;
const carbitMapAskCmd = 131536;
const carbitTireAskCmd = 132272;
const carbitTireReplyCmd = 132273;

/// `C0429Go.m2031j`: JSON عرض الخريطة على CAR_DATA، ثم إطار 131536 فاضي.
const carbitMapJson =
    '{"mode":0,"displayRotation":0,"width":800,"height":480,"enableAccessibility":false,"enableAOAHid":false}';

/// `C0429Go.m2032k`: طلب ضغط الإطارات لما `supportFunction` فيه البت 65536.
const carbitTireAskJson = '{"state":1,"reason":0,"msg":""}';
/// IPA 0.15: log `0x10750` — handshake يتوقع `{"status":0}`.
const carbitNetCmd = 67408;
/// IPA 0.15: log `0x10450` / مسار الساعة مع `0x10630`–`0x10631`.
const carbitTimeCmd = 66640;

/// أوامر `CarbitLink.control` اللي المقارنة عليها اتقرت من جسم الدالة.
const carbitPhoneIntroCmd = 0x10010;
const carbitSnWireCmd = 0x103e0;
const carbitClockCmd = 0x10630;
const carbitClockAltCmd = 0x1062f;
const carbitCtrl103df = 0x103df;
const carbitCtrl10350 = 0x10350;
const carbitCtrl103a0 = 0x103a0;
const carbitCtrl104a0 = 0x104a0;
const carbitCtrl10600 = 0x10600;

/// `sendVirtualInst` يبني الإطار بهذا الأمر. اللوج يسمّيه طلب الإطارات `0x204b0`.
const carbitVirtualInstCmd = 0x204b0;

/// الاسم المثبّت داخل `C0051Ao`، وليس اسم تطبيقنا.
const carbitPackage = 'com.cfmoto.cfmotointernational';

/// `C0429Go.start`: 10922 تحكم، 10921 أمر الصورة، 10920 بيانات الصورة، ثم 10923–10925.
const carbitListenPorts = <int>[10922, 10921, 10920, 10923, 10924, 10925];
const carbitControlPort = 10922;
const carbitVideoDataPort = 10920;

String carbitHelloJson() => '{"phoneType":"Android","packageName":"$carbitPackage"}';

String carbitEscape(String value) => value.replaceAll('\\', r'\\').replaceAll('"', r'\"');

String carbitSnJson(String id, String clientSet) =>
    '{"isOk":true,"errCode":0,"errMsg":"","id":"${carbitEscape(id)}","client_set":"${carbitEscape(clientSet)}"}';

Uint8List carbitFrame(int cmd, List<int> payload) {
  final length = payload.length + 16;
  final data = Uint8List(length);
  final view = ByteData.sublistView(data);
  view.setUint32(0, cmd, Endian.little);
  view.setUint32(4, length, Endian.little);
  view.setUint32(8, (cmd ^ length) & 0xFFFFFFFF, Endian.little);
  view.setUint32(12, 0, Endian.little);
  data.setRange(16, length, payload);
  return data;
}

class CarbitFrame {
  const CarbitFrame(this.cmd, this.body);

  final int cmd;
  final Uint8List body;

  String get text => utf8.decode(body, allowMalformed: true);
}

CarbitFrame? carbitParse(Uint8List header, Uint8List body) {
  if (header.length != 16) return null;
  final view = ByteData.sublistView(header);
  final cmd = view.getUint32(0, Endian.little);
  final length = view.getUint32(4, Endian.little);
  final check = view.getUint32(8, Endian.little);
  if (length < 16 || body.length != length - 16) return null;
  if (check != ((cmd ^ length) & 0xFFFFFFFF)) return null;
  return CarbitFrame(cmd, body);
}

String? carbitJsonField(String json, String key) {
  final match = RegExp('"${RegExp.escape(key)}"\\s*:\\s*(?:"((?:\\\\.|[^"\\\\])*)"|([-0-9.eE+]+|true|false))').firstMatch(json);
  if (match == null) return null;
  final quoted = match.group(1);
  if (quoted != null) return quoted.replaceAll(r'\"', '"').replaceAll(r'\\', r'\');
  return match.group(2);
}

/// `C0429Go` أمر 66640 على مسار E368: لو الشاشة طلبت مزامنة الساعة يبقى JSON من `Wk1.m6432D`، غير كده النص الخام.
String carbitTimeReply({required bool sync, String? channel, DateTime? now}) {
  final clock = now ?? DateTime.now();
  if (!sync) return _rawClock(clock);
  final millis = clock.millisecondsSinceEpoch;
  final current = millis + clock.timeZoneOffset.inMilliseconds;
  final colon = channel == '21312' || channel == '21313';
  return '{"time":$millis,"currentTime":$current,"currentTimeZone":"${carbitEscape(clock.timeZoneName)}","dateTime":"${_dashClock(clock, colon: colon)}"}';
}

String _rawClock(DateTime clock) {
  final month = clock.month.toString().padLeft(2, '0');
  final day = clock.day.toString().padLeft(2, '0');
  final hour = clock.hour.toString().padLeft(2, '0');
  final minute = clock.minute.toString().padLeft(2, '0');
  final second = clock.second.toString().padLeft(2, '0');
  final milli = clock.millisecond.toString().padLeft(3, '0');
  return '${clock.year}-$month-$day $hour:$minute:$second.${milli}000000';
}

String _dashClock(DateTime clock, {required bool colon}) {
  final sep = colon ? ':' : '.';
  final day = clock.day.toString().padLeft(2, '0');
  final month = clock.month.toString().padLeft(2, '0');
  final hour = clock.hour.toString().padLeft(2, '0');
  final minute = clock.minute.toString().padLeft(2, '0');
  final second = clock.second.toString().padLeft(2, '0');
  final milli = clock.millisecond.toString().padLeft(3, '0');
  return '$day$sep$month$sep${clock.year} $hour:$minute:$second:$milli';
}
