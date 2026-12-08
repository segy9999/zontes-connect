/// شكل العداد اللي بيتشفّر للشاشة. القائمة بتختار واحد من دول.
class DashFace {
  const DashFace({required this.id, required this.accent, required this.fill, this.asset});

  final String id;

  /// لون الرقم والقوس، 0xRRGGBB.
  final int accent;

  /// لون الأرضية لما مفيش صورة.
  final int fill;

  /// صورة جاهزة جوه التطبيق. صورة الموبايل مش هنا.
  final String? asset;
}

const dashFaces = <String, DashFace>{
  'vice': DashFace(id: 'vice', accent: 0xFF4FA3, fill: 0x1A0A14, asset: 'assets/gauges/gauge_vice.jpg'),
  'night': DashFace(id: 'night', accent: 0x7AD7FF, fill: 0x071018, asset: 'assets/gauges/gauge_night.jpg'),
  'amber': DashFace(id: 'amber', accent: 0xE8B84B, fill: 0x1A1208, asset: 'assets/gauges/gauge_amber.jpg'),
  'shore': DashFace(id: 'shore', accent: 0x3EF0E0, fill: 0x042028, asset: 'assets/gauges/gauge_cyan.jpg'),
  'berlint': DashFace(id: 'berlint', accent: 0xE8B84B, fill: 0x1A120C),
  'carbon': DashFace(id: 'carbon', accent: 0x00AEEF, fill: 0x0A0C10),
  'horizon': DashFace(id: 'horizon', accent: 0xFFB020, fill: 0x070604),
  'orbit': DashFace(id: 'orbit', accent: 0x7C5CFF, fill: 0x04121C),
  'bars': DashFace(id: 'bars', accent: 0xFFFFFF, fill: 0x121418),
  'radar': DashFace(id: 'radar', accent: 0x39FF14, fill: 0x000000),
  'photo': DashFace(id: 'photo', accent: 0xFFFFFF, fill: 0x10141C),
};

DashFace dashFaceFor(String? id) => dashFaces[id] ?? dashFaces['vice']!;

/// تحت كده ضوضاء GPS والموبايل واقف. دقة أسوأ من كده قراءة بايظة.
const dashSpeedMinKmh = 5;
const dashSpeedMaxAccuracyM = 80.0;

/// السرعة بالكيلومتر، أو 0. مفيش رقم متخترع.
int kmhFromFix({required double speedMps, required double accuracyMeters}) {
  if (!speedMps.isFinite || speedMps < 0) return 0;
  if (!accuracyMeters.isFinite || accuracyMeters < 0 || accuracyMeters > dashSpeedMaxAccuracyM) return 0;
  final kmh = (speedMps * 3.6).round();
  if (kmh < dashSpeedMinKmh) return 0;
  if (kmh > 220) return 220;
  return kmh;
}
