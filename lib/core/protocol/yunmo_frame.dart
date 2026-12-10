import 'dart:typed_data';

/// إطار Yunmo H.264 كما يبنيه `YunmoH264Link.encodeCmd` في NConnect 0.15.0.
///
/// `FE FE FE FE | cmd | lenHi | lenLo | (lenHi+lenLo) | payload | sum`
/// الطول big-endian وحدّه 0x2800. المجموع من بايت الأمر حتى آخر الحمولة.
const yunmoMagic = 0xFE;
const yunmoMaxPayload = 0x2800;

/// `YunmoH264Link.run` يبعث هذا الأمر مرة واحدة بعد الاتصال على 8200.
const yunmoSizeQueryCmd = 0xB0;

/// `YunmoH264Link.stop` يبعث هذا الأمر مرتين قبل قطع السوكيت.
const yunmoDisconnectCmd = 0xA0;

/// المقاس الاحتياطي داخل `run` لشاشة 7 بوصة (1024×464) لما العلم مش متظبط.
const yunmoDashWidth = 1024;
const yunmoDashHeight = 464;

class YunmoFrame {
  const YunmoFrame(this.cmd, this.payload);

  final int cmd;
  final Uint8List payload;
}

Uint8List yunmoEncode(int cmd, List<int> payload) {
  if (payload.length > yunmoMaxPayload) {
    throw ArgumentError.value(payload.length, 'payload', 'Yunmo payload is longer than 0x2800');
  }
  final hi = (payload.length >> 8) & 0xff;
  final lo = payload.length & 0xff;
  final bytes = Uint8List(8 + payload.length + 1);
  bytes[0] = yunmoMagic;
  bytes[1] = yunmoMagic;
  bytes[2] = yunmoMagic;
  bytes[3] = yunmoMagic;
  bytes[4] = cmd & 0xff;
  bytes[5] = hi;
  bytes[6] = lo;
  bytes[7] = (hi + lo) & 0xff;
  bytes.setRange(8, 8 + payload.length, payload);
  bytes[bytes.length - 1] = yunmoSum(bytes, 4, bytes.length - 1);
  return bytes;
}

/// يقرأ إطارًا كاملًا من بافر متزامن على `FE FE FE FE`. يرجع null لو المجموع أو الطول غلط.
YunmoFrame? yunmoDecode(Uint8List bytes) {
  if (bytes.length < 9) return null;
  if (bytes[0] != yunmoMagic || bytes[1] != yunmoMagic || bytes[2] != yunmoMagic || bytes[3] != yunmoMagic) return null;
  final cmd = bytes[4];
  if (cmd == yunmoMagic) return null;
  final length = (bytes[5] << 8) | bytes[6];
  if (length > yunmoMaxPayload) return null;
  if (bytes[7] != ((bytes[5] + bytes[6]) & 0xff)) return null;
  if (bytes.length != 8 + length + 1) return null;
  final payload = Uint8List.sublistView(bytes, 8, 8 + length);
  final sum = yunmoSum(bytes, 4, bytes.length - 1);
  if (bytes.last != sum) return null;
  return YunmoFrame(cmd, payload);
}

int yunmoSum(List<int> bytes, int start, int end) {
  var sum = 0;
  for (var i = start; i < end; i++) {
    sum = (sum + bytes[i]) & 0xff;
  }
  return sum;
}
