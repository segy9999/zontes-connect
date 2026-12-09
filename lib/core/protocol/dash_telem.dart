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
  if (!telem && !theme) return null;
  final body = text.substring(text.indexOf(telem ? 'NC_TELEM|' : 'NC_THEME_OK|'));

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
  return DashTelem(speedKmh: whole('spd'), rpm: whole('rpm'), frontBar: front, rearBar: rear);
}

/// سرعة الشاشة. خارج 0–350 بتتساب 0 زي حد الـ ECU، ومفيش رقم من GPS.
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
