import 'dart:convert';

/// رد الشاشة على UDP 7788 بعد ما الموبايل يبعت `TELEM` أو `PING`.
/// الشكل من `CarbitService.m12162e`: `NC_TELEM|spd=|rpm=|fb=|rb=|` أو `NC_THEME_OK|...|tpms=أمام/خلف|`.
class DashTelem {
  const DashTelem({this.speedKmh, this.rpm, this.frontBar, this.rearBar});

  final int? speedKmh;
  final int? rpm;
  final double? frontBar;
  final double? rearBar;
}

DashTelem? parseDashTelem(String raw) {
  final text = raw.replaceAll('\u0000', '').trim();
  final telem = text.contains('NC_TELEM|');
  final theme = text.contains('NC_THEME_OK|');
  final bare = !telem &&
      !theme &&
      (text.contains('spd=') ||
          text.contains('speed=') ||
          text.contains('rpm=') ||
          text.contains('rotarySpeed=') ||
          text.contains('fb=') ||
          text.contains('rb='));
  if (!telem && !theme && !bare) return null;
  final body = telem || theme ? text.substring(text.indexOf(telem ? 'NC_TELEM|' : 'NC_THEME_OK|')) : '|$text';

  String? field(String key) {
    final mark = '|$key=';
    final index = body.indexOf(mark);
    if (index < 0) return null;
    final start = index + mark.length;
    final end = body.indexOf('|', start);
    final value = (end < 0 ? body.substring(start) : body.substring(start, end)).trim();
    return value.isEmpty ? null : value;
  }

  int? whole(String key) {
    final value = field(key);
    if (value == null) return null;
    final asInt = int.tryParse(value);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(value);
    if (asDouble == null || !asDouble.isFinite) return null;
    return asDouble.round();
  }

  /// العداد التحتاني بيعرض اللفات ×1000. `2.3` يعني 2300 لفة، مش لفّتين.
  int? turns(String key) {
    final value = field(key);
    if (value == null) return null;
    final asDouble = double.tryParse(value);
    if (asDouble != null && value.contains('.') && asDouble >= 0 && asDouble < 30) {
      return (asDouble * 1000).round();
    }
    return whole(key);
  }

  double? bar(String key) {
    final value = field(key);
    if (value == null) return null;
    final parsed = double.tryParse(value);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  var front = bar('fb');
  var rear = bar('rb');
  final tpms = field('tpms');
  if (tpms != null && tpms.contains('/')) {
    final parts = tpms.split('/');
    front ??= double.tryParse(parts.first.trim());
    if (parts.length > 1) rear ??= double.tryParse(parts[1].trim());
  }
  return DashTelem(
    speedKmh: whole('spd') ?? whole('speed'),
    rpm: turns('rpm') ?? turns('rotarySpeed'),
    frontBar: front,
    rearBar: rear,
  );
}

/// ضغط من رد `0x204b1` كما يفكه `AbstractC4552di1.m8157e` / `m8159g` ثم `C6274yW0.m12772b` (البايت / 10 = بار).
class TireBars {
  const TireBars({this.front, this.rear});

  final double? front;
  final double? rear;
}

TireBars parseTireBars(List<int> raw) {
  final bytes = [for (final value in raw) value & 0xFF];
  double? front;
  double? rear;
  void keep(int position, int pressureByte) {
    if (position < 1 || position > 4) return;
    final bar = (pressureByte == 255 ? 0 : pressureByte) / 10.0;
    if (position <= 2) {
      front ??= bar;
    } else {
      rear ??= bar;
    }
  }

  if (bytes.length >= 5 && bytes.length <= 16) {
    final count = bytes[0];
    final flags = bytes[1];
    final pressure = bytes[2];
    final temp = bytes[3];
    final battery = bytes[4];
    final present = (flags & 4) != 0;
    if (count >= 1 && count < 5 && (flags & 224) == 0 && (present || (pressure <= 80 && temp <= 150 && battery <= 100))) {
      keep(count, pressure);
      return TireBars(front: front, rear: rear);
    }
  }
  if (bytes.length < 16 || bytes.length > 32) return const TireBars();
  int word(int offset) {
    var value = 0;
    for (var i = 0; i < 8; i++) {
      value |= bytes[offset + i] << (8 * i);
    }
    return value;
  }

  final first = word(0);
  for (final slot in const [(1, 0), (3, 32)]) {
    final head = (first >> slot.$2) & 0xFFFFFFFF;
    final pressure = head & 1023;
    if ((head & 2048) == 0 || pressure > 80) continue;
    keep(slot.$1, pressure);
  }
  return TireBars(front: front, rear: rear);
}

/// `C3518zL`: JSON فيه `speed` و `rotarySpeed` و `tirePressure`. الضغط اسمه kPa في `C0022AL`.
DashTelem? parseCarbitVehicleJson(String raw) {
  final start = raw.indexOf('{');
  final end = raw.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(raw.substring(start, end + 1));
  } catch (_) {
    return null;
  }
  if (decoded is! Map) return null;
  final nested = decoded['data'];
  final data = nested is Map ? nested : decoded;
  if (!data.containsKey('speed') && !data.containsKey('rotarySpeed') && !data.containsKey('tirePressure')) {
    return null;
  }
  int? whole(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;
    final asInt = int.tryParse(text);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(text);
    if (asDouble == null || !asDouble.isFinite) return null;
    return asDouble.round();
  }

  int? turns(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    final asDouble = double.tryParse(text);
    if (asDouble != null && text.contains('.') && asDouble >= 0 && asDouble < 30) {
      return (asDouble * 1000).round();
    }
    return whole(value);
  }

  double? pressure(Object? value) {
    if (value == null) return null;
    final parsed = double.tryParse(value.toString().trim());
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    if (parsed >= 30 && parsed <= 800) return parsed / 100;
    return parsed;
  }

  double? front;
  double? rear;
  final tires = data['tirePressure'];
  if (tires is List) {
    if (tires.isNotEmpty) front = pressure(tires[0]);
    if (tires.length > 1) rear = pressure(tires[1]);
  }
  return DashTelem(
    speedKmh: whole(data['speed']),
    rpm: turns(data['rotarySpeed'] ?? data['rpm']),
    frontBar: front,
    rearBar: rear,
  );
}

/// سرعة الشاشة. خارج 0–350 بتتساب 0. الرقم مش من GPS.
int vehicleKmh(int? raw) {
  if (raw == null || raw < 0 || raw > 350) return 0;
  return raw;
}

int vehicleRpm(int? raw) {
  if (raw == null || raw < 0 || raw >= 20001) return 0;
  return raw;
}

double? tireBar(double? raw) {
  if (raw == null || !raw.isFinite || raw < 0 || raw > 10) return null;
  return raw;
}
