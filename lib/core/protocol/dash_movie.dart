import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// الحاوية اللي راجعها الكاميرا. مش بنخترع بايتات؛ بنصنّف اللي اتنزّل.
enum DashContainer { mp4, transport, text, unknown }

class DashSniff {
  const DashSniff(this.kind, {this.detail});

  final DashContainer kind;
  final String? detail;
}

const dashWindowBytes = 1048576;

/// الخطوة الجاية لـ `Range: bytes=`. `null` يعني الملف خلّص.
/// رد 200 بحجم 1 ميبي بالظبط نافذة أولى، مش فيلم كامل.
int? nextDashByte({
  required int status,
  required int requestOffset,
  required int bodyLength,
  int? total,
}) {
  if (status == 416 || bodyLength <= 0) return null;
  if (status == 200 && requestOffset > 0) return null;
  final got = requestOffset + bodyLength;
  if (total != null && got >= total) {
    // الكاميرا بتكتب طول النافذة 1 ميبي في Content-Range. ده مش آخر الفيلم.
    if (bodyLength == dashWindowBytes && total <= dashWindowBytes) return got;
    return null;
  }
  if (status == 206) return got;
  if (status == 200 && requestOffset == 0 && bodyLength == dashWindowBytes && (total == null || total > bodyLength)) {
    return bodyLength;
  }
  if (status == 200) return null;
  return null;
}

DashSniff sniffDashMedia(List<int> head) {
  if (head.length >= 8) {
    final brand = ascii.decode(head.sublist(4, 8), allowInvalid: true);
    if (brand == 'ftyp') return const DashSniff(DashContainer.mp4);
  }
  if (head.length >= 188 * 3 && head[0] == 0x47 && head[188] == 0x47 && head[376] == 0x47) {
    return const DashSniff(DashContainer.transport);
  }
  final text = utf8.decode(head.take(120).toList(), allowMalformed: true).trimLeft();
  if (text.startsWith('{') || text.startsWith('<') || text.startsWith('HTTP') || text.startsWith('<!')) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ');
    return DashSniff(DashContainer.text, detail: flat.length > 180 ? flat.substring(0, 180) : flat);
  }
  return const DashSniff(DashContainer.unknown);
}

Future<bool> fileContainsAscii(File file, String token) async {
  final needle = ascii.encode(token);
  final window = <int>[];
  await for (final chunk in file.openRead()) {
    window.addAll(chunk);
    if (_indexOf(window, needle) >= 0) return true;
    if (window.length > needle.length + 65536) {
      window.removeRange(0, window.length - needle.length);
    }
  }
  return false;
}

/// MPEG-TS من كاميرا الشاشة → MP4 فيه مسار H.264، عشان مشغّل iOS يفتحه.
Future<bool> remuxTransportFile(File source, File dest) async {
  final remux = TsRemuxer();
  await for (final chunk in source.openRead()) {
    remux.add(chunk);
  }
  final built = await remux.finish();
  if (built == null) return false;
  await dest.parent.create(recursive: true);
  final out = dest.openWrite();
  out.add(built.ftyp);
  out.add(_u32(8 + built.payloadLength));
  out.add(ascii.encode('mdat'));
  await out.addStream(built.payload.openRead());
  out.add(built.moov);
  await out.close();
  try {
    await built.payload.delete();
  } catch (_) {}
  return await dest.exists() && await dest.length() > 32;
}

int _indexOf(List<int> haystack, List<int> needle) {
  if (needle.isEmpty || haystack.length < needle.length) return -1;
  final last = haystack.length - needle.length;
  for (var i = 0; i <= last; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

class _BuiltMovie {
  _BuiltMovie(this.ftyp, this.moov, this.payload, this.payloadLength);

  final Uint8List ftyp;
  final Uint8List moov;
  final File payload;
  final int payloadLength;
}

class _Nal {
  _Nal(this.bytes, this.pts);
  final Uint8List bytes;
  final int? pts;
}

/// تجميع H.264 من MPEG-TS. الحمولة بتتكتب في ملف مؤقت.
class TsRemuxer {
  final BytesBuilder _tail = BytesBuilder(copy: false);
  final BytesBuilder _section = BytesBuilder(copy: false);
  final BytesBuilder _pes = BytesBuilder(copy: false);
  final BytesBuilder _es = BytesBuilder(copy: false);
  final List<int> _ptsAt = [];
  final List<int> _pts = [];
  int? _pmtPid;
  int? _videoPid;
  int? _sectionPid;
  var _esLength = 0;

  void add(List<int> chunk) {
    _tail.add(chunk);
    final bytes = _tail.toBytes();
    _tail.clear();
    var offset = 0;
    while (offset + 188 <= bytes.length) {
      if (bytes[offset] != 0x47) {
        final next = bytes.indexOf(0x47, offset + 1);
        if (next < 0 || next + 188 > bytes.length) {
          offset = next < 0 ? bytes.length : next;
          break;
        }
        offset = next;
        continue;
      }
      _packet(Uint8List.sublistView(bytes, offset, offset + 188));
      offset += 188;
    }
    if (offset < bytes.length) _tail.add(Uint8List.sublistView(bytes, offset));
  }

  Future<_BuiltMovie?> finish() async {
    _flushPes();
    final es = _es.toBytes();
    _es.clear();
    final nals = _nals(es);
    Uint8List? sps;
    Uint8List? pps;
    final samples = <Uint8List>[];
    final durations = <int>[];
    final current = <_Nal>[];
    var haveVcl = false;
    int? auPts;

    void flush(int? nextPts) {
      if (!haveVcl || sps == null || pps == null || current.isEmpty) {
        current.clear();
        haveVcl = false;
        auPts = nextPts ?? auPts;
        return;
      }
      final sample = BytesBuilder(copy: false);
      for (final nal in current) {
        sample.add(_u32(nal.bytes.length));
        sample.add(nal.bytes);
      }
      samples.add(sample.toBytes());
      final delta = nextPts != null && auPts != null ? nextPts - auPts! : 3000;
      durations.add(delta <= 0 || delta > 90000 ? 3000 : delta);
      current.clear();
      haveVcl = false;
      auPts = nextPts ?? auPts;
    }

    for (final nal in nals) {
      if (nal.bytes.isEmpty) continue;
      final type = nal.bytes[0] & 0x1F;
      if (type == 7) sps = nal.bytes;
      if (type == 8) pps = nal.bytes;
      final vcl = type == 1 || type == 5;
      if (vcl && haveVcl) flush(nal.pts);
      current.add(nal);
      if (vcl) {
        haveVcl = true;
        auPts ??= nal.pts;
      }
    }
    flush(null);
    if (sps == null || pps == null || samples.isEmpty) return null;
    final payload = File('${Directory.systemTemp.path}/zc_ts_${identityHashCode(this)}.mdat');
    final sink = payload.openWrite();
    var payloadLength = 0;
    final sizes = <int>[];
    for (final sample in samples) {
      sink.add(sample);
      sizes.add(sample.length);
      payloadLength += sample.length;
    }
    await sink.close();
    final duration = durations.fold<int>(0, (sum, item) => sum + item);
    final coded = _codedSize(sps);
    final ftyp = _ftyp();
    final moov = _moov(
      width: coded.$1,
      height: coded.$2,
      duration: duration,
      sps: sps,
      pps: pps,
      sizes: sizes,
      durations: durations,
      chunkOffset: ftyp.length + 8,
    );
    return _BuiltMovie(ftyp, moov, payload, payloadLength);
  }

  void _packet(Uint8List packet) {
    final pid = ((packet[1] & 0x1F) << 8) | packet[2];
    final start = packet[1] & 0x40 != 0;
    final adapt = (packet[3] >> 4) & 0x03;
    var cursor = 4;
    if (adapt == 2 || adapt == 3) {
      if (cursor >= packet.length) return;
      cursor += 1 + packet[cursor];
    }
    if (adapt == 2 || cursor < 0 || cursor >= packet.length) return;
    final payload = Uint8List.sublistView(packet, cursor);
    if (pid == 0 || pid == _pmtPid) {
      _psi(pid, start, payload);
      return;
    }
    final video = _videoPid;
    if (video != null && pid == video) {
      if (start) _flushPes();
      _pes.add(payload);
    }
  }

  void _psi(int pid, bool start, Uint8List payload) {
    var data = payload;
    if (start) {
      if (payload.isEmpty) return;
      final pointer = payload[0];
      if (1 + pointer > payload.length) return;
      _section.clear();
      _sectionPid = pid;
      data = Uint8List.sublistView(payload, 1 + pointer);
    } else if (_sectionPid != pid) {
      return;
    }
    _section.add(data);
    final bytes = _section.toBytes();
    if (bytes.length < 3) return;
    final sectionLength = ((bytes[1] & 0x0F) << 8) | bytes[2];
    if (bytes.length < 3 + sectionLength) return;
    final section = bytes.sublist(0, 3 + sectionLength);
    _section.clear();
    if (pid == 0 && section[0] == 0) {
      final end = 3 + sectionLength - 4;
      for (var i = 8; i + 4 <= end; i += 4) {
        final program = (section[i] << 8) | section[i + 1];
        if (program != 0) _pmtPid = ((section[i + 2] & 0x1F) << 8) | section[i + 3];
      }
    } else if (section[0] == 2 && section.length > 12) {
      final info = ((section[10] & 0x0F) << 8) | section[11];
      final end = 3 + sectionLength - 4;
      var i = 12 + info;
      while (i + 5 <= end && i + 5 <= section.length) {
        final streamType = section[i];
        final elementary = ((section[i + 1] & 0x1F) << 8) | section[i + 2];
        final extra = ((section[i + 3] & 0x0F) << 8) | section[i + 4];
        if (streamType == 0x1B) _videoPid = elementary;
        i += 5 + extra;
      }
    }
  }

  void _flushPes() {
    final raw = _pes.toBytes();
    _pes.clear();
    if (raw.length < 9 || raw[0] != 0 || raw[1] != 0 || raw[2] != 1) return;
    final header = raw[8];
    final start = 9 + header;
    if (start > raw.length) return;
    int? pts;
    if (raw[7] & 0x80 != 0 && raw.length >= 14) {
      pts = ((raw[9] & 0x0E) << 29) | (raw[10] << 22) | ((raw[11] & 0xFE) << 14) | (raw[12] << 7) | (raw[13] >> 1);
    }
    if (pts != null) {
      _ptsAt.add(_esLength);
      _pts.add(pts);
    }
    final es = raw.sublist(start);
    _es.add(es);
    _esLength += es.length;
  }

  List<_Nal> _nals(Uint8List bytes) {
    final marks = <int>[];
    for (var i = 0; i + 3 < bytes.length; i++) {
      if (bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 1) {
        marks.add(i + 3);
        i += 2;
      }
    }
    final nals = <_Nal>[];
    for (var i = 0; i < marks.length; i++) {
      final start = marks[i];
      var end = bytes.length;
      if (i + 1 < marks.length) {
        end = marks[i + 1] - 3;
        if (end > 0 && bytes[end - 1] == 0) end -= 1;
      }
      if (end > start) nals.add(_Nal(Uint8List.sublistView(bytes, start, end), _ptsFor(start)));
    }
    return nals;
  }

  int? _ptsFor(int offset) {
    int? pts;
    for (var i = 0; i < _ptsAt.length; i++) {
      if (_ptsAt[i] <= offset) {
        pts = _pts[i];
      } else {
        break;
      }
    }
    return pts;
  }
}

(int, int) _codedSize(Uint8List sps) {
  try {
    if (sps.length < 4) return (1280, 720);
    final reader = _BitReader(sps.sublist(1));
    final profile = reader.byte();
    reader.byte();
    reader.byte();
    reader.ue();
    if (const {100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134}.contains(profile)) {
      final chroma = reader.ue();
      if (chroma == 3) reader.bit();
      reader.ue();
      reader.ue();
      reader.bit();
      if (reader.bit() == 1) {
        final count = chroma != 3 ? 8 : 12;
        for (var i = 0; i < count; i++) {
          if (reader.bit() == 1) {
            var next = 8;
            var guard = 0;
            while (next != 0 && guard < 16) {
              next = (next + reader.se() + 256) % 256;
              guard++;
            }
          }
        }
      }
    }
    reader.ue();
    final order = reader.ue();
    if (order == 0) {
      reader.ue();
    } else if (order == 1) {
      reader.bit();
      reader.se();
      reader.se();
      final count = reader.ue();
      for (var i = 0; i < count; i++) {
        reader.se();
      }
    }
    reader.ue();
    reader.bit();
    final widthMbs = reader.ue() + 1;
    final heightMbs = reader.ue() + 1;
    if (widthMbs > 256 || heightMbs > 256) return (1280, 720);
    return (widthMbs * 16, heightMbs * 16);
  } catch (_) {
    return (1280, 720);
  }
}

class _BitReader {
  _BitReader(this.bytes);

  final List<int> bytes;
  var _bit = 0;

  int bit() {
    final index = _bit >> 3;
    if (index >= bytes.length) throw StateError('sps');
    final value = (bytes[index] >> (7 - (_bit & 7))) & 1;
    _bit++;
    return value;
  }

  int byte() {
    var value = 0;
    for (var i = 0; i < 8; i++) {
      value = (value << 1) | bit();
    }
    return value;
  }

  int ue() {
    var zeros = 0;
    while (bit() == 0) {
      zeros++;
      if (zeros > 31) throw StateError('ue');
    }
    var value = 1;
    for (var i = 0; i < zeros; i++) {
      value = (value << 1) | bit();
    }
    return value - 1;
  }

  int se() {
    final value = ue();
    final half = (value + 1) >> 1;
    return value.isEven ? -half : half;
  }
}

Uint8List _ftyp() {
  final body = BytesBuilder();
  body.add(ascii.encode('isom'));
  body.add(_u32(0x200));
  body.add(ascii.encode('isom'));
  body.add(ascii.encode('avc1'));
  return _box('ftyp', body.toBytes());
}

Uint8List _moov({
  required int width,
  required int height,
  required int duration,
  required Uint8List sps,
  required Uint8List pps,
  required List<int> sizes,
  required List<int> durations,
  required int chunkOffset,
}) {
  final mvhd = _fullBox(0, 0, [
    ..._u32(0),
    ..._u32(0),
    ..._u32(90000),
    ..._u32(duration),
    ..._u32(0x00010000),
    ..._u16(0x0100),
    ...List<int>.filled(10, 0),
    ..._matrix(),
    ...List<int>.filled(24, 0),
    ..._u32(2),
  ]);
  return _box('moov', [..._box('mvhd', mvhd), ..._trak(width, height, duration, sps, pps, sizes, durations, chunkOffset)]);
}

Uint8List _trak(int width, int height, int duration, Uint8List sps, Uint8List pps, List<int> sizes, List<int> durations, int chunkOffset) {
  final tkhd = _fullBox(0, 7, [
    ..._u32(0),
    ..._u32(0),
    ..._u32(1),
    ..._u32(0),
    ..._u32(duration),
    ...List<int>.filled(8, 0),
    ..._u16(0),
    ..._u16(0),
    ..._u16(0),
    ..._u16(0),
    ..._matrix(),
    ..._u32(width << 16),
    ..._u32(height << 16),
  ]);
  final mdhd = _fullBox(0, 0, [..._u32(0), ..._u32(0), ..._u32(90000), ..._u32(duration), ..._u16(0x55C4), ..._u16(0)]);
  final hdlr = _fullBox(0, 0, [..._u32(0), ...ascii.encode('vide'), ...List<int>.filled(12, 0), ...ascii.encode('Video'), 0]);
  final vmhd = _fullBox(0, 1, [..._u16(0), ..._u16(0), ..._u16(0), ..._u16(0)]);
  final dref = _fullBox(0, 0, [..._u32(1), ..._u32(12), ...ascii.encode('url '), ..._u32(1)]);
  final stsd = _box('stsd', _fullBox(0, 0, [..._u32(1), ..._avc1(width, height, sps, pps)]));
  final stts = BytesBuilder();
  stts.add(_u32(0));
  final runs = <(int, int)>[];
  for (final delta in durations) {
    if (runs.isNotEmpty && runs.last.$2 == delta) {
      runs[runs.length - 1] = (runs.last.$1 + 1, delta);
    } else {
      runs.add((1, delta));
    }
  }
  stts.add(_u32(runs.length));
  for (final run in runs) {
    stts.add(_u32(run.$1));
    stts.add(_u32(run.$2));
  }
  final stsc = _fullBox(0, 0, [..._u32(1), ..._u32(1), ..._u32(sizes.length), ..._u32(1)]);
  final stsz = BytesBuilder();
  stsz.add(_u32(0));
  stsz.add(_u32(0));
  stsz.add(_u32(sizes.length));
  for (final size in sizes) {
    stsz.add(_u32(size));
  }
  final stco = _fullBox(0, 0, [..._u32(1), ..._u32(chunkOffset)]);
  final stbl = _box('stbl', [
    ...stsd,
    ..._box('stts', stts.toBytes()),
    ..._box('stsc', stsc),
    ..._box('stsz', stsz.toBytes()),
    ..._box('stco', stco),
  ]);
  final minf = _box('minf', [..._box('vmhd', vmhd), ..._box('dinf', _box('dref', dref)), ...stbl]);
  final mdia = _box('mdia', [..._box('mdhd', mdhd), ..._box('hdlr', hdlr), ...minf]);
  return _box('trak', [..._box('tkhd', tkhd), ...mdia]);
}

List<int> _avc1(int width, int height, Uint8List sps, Uint8List pps) {
  final body = BytesBuilder();
  body.add(List<int>.filled(6, 0));
  body.add(_u16(1));
  body.add(List<int>.filled(16, 0));
  body.add(_u16(width));
  body.add(_u16(height));
  body.add(_u32(0x00480000));
  body.add(_u32(0x00480000));
  body.add(_u32(0));
  body.add(_u16(1));
  body.add(List<int>.filled(32, 0));
  body.add(_u16(0x0018));
  body.add(_u16(0xFFFF));
  final avcC = BytesBuilder();
  avcC.add([1, sps.length > 1 ? sps[1] : 0x42, sps.length > 2 ? sps[2] : 0, sps.length > 3 ? sps[3] : 0x1E, 0xFF, 0xE1]);
  avcC.add(_u16(sps.length));
  avcC.add(sps);
  avcC.add([1]);
  avcC.add(_u16(pps.length));
  avcC.add(pps);
  body.add(_box('avcC', avcC.toBytes()));
  return _box('avc1', body.toBytes());
}

List<int> _matrix() => [
  ..._u32(0x00010000),
  ..._u32(0),
  ..._u32(0),
  ..._u32(0),
  ..._u32(0x00010000),
  ..._u32(0),
  ..._u32(0),
  ..._u32(0),
  ..._u32(0x40000000),
];

Uint8List _box(String type, List<int> body) {
  final out = BytesBuilder();
  out.add(_u32(8 + body.length));
  out.add(ascii.encode(type));
  out.add(body);
  return out.toBytes();
}

List<int> _fullBox(int version, int flags, List<int> body) => [..._u32((version << 24) | flags), ...body];

Uint8List _u32(int value) => Uint8List(4)..buffer.asByteData().setUint32(0, value & 0xFFFFFFFF, Endian.big);

Uint8List _u16(int value) => Uint8List(2)..buffer.asByteData().setUint16(0, value & 0xFFFF, Endian.big);

/// باكتة TS للاختبار. الحمولة أقصر من 184 بايت أو مساوية لها.
Uint8List tsPacket({required int pid, required bool start, required int counter, required List<int> payload}) {
  if (payload.length > 184) throw ArgumentError('payload');
  final packet = Uint8List(188);
  packet[0] = 0x47;
  packet[1] = (start ? 0x40 : 0) | ((pid >> 8) & 0x1F);
  packet[2] = pid & 0xFF;
  if (payload.length == 184) {
    packet[3] = 0x10 | (counter & 0x0F);
    packet.setRange(4, 188, payload);
    return packet;
  }
  final adapt = 183 - payload.length;
  packet[3] = 0x30 | (counter & 0x0F);
  packet[4] = adapt;
  if (adapt > 0) packet[5] = 0;
  final at = 5 + adapt;
  packet.setRange(at, at + payload.length, payload);
  return packet;
}
