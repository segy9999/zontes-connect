/// طرازات Zontes من توثيق NConnect — للاختيار في الإعداد الأولي.
enum ZontesModelId {
  /// E368 — نفس مسار Wi‑Fi/Carbit :10930 مثل 368G/K؛ بدون Unlock V1.
  g368e,
  g368V1,
  g368V2,
  g368k,
  m350,
  d350,
  e350,
  f703,
  t703,
  x125,
  v125,
}

extension ZontesModelIdLabels on ZontesModelId {
  String get label => switch (this) {
        ZontesModelId.g368V1 => '368G V1 (SET/MOD — Unlock)',
        ZontesModelId.g368V2 => '368G V2 (Joystick)',
        ZontesModelId.g368k => '368K',
        ZontesModelId.g368e => 'E368',
        ZontesModelId.m350 => '350M',
        ZontesModelId.d350 => '350D',
        ZontesModelId.e350 => '350E',
        ZontesModelId.f703 => '703F',
        ZontesModelId.t703 => '703T',
        ZontesModelId.x125 => '125X',
        ZontesModelId.v125 => '125V',
      };

  bool get supportsHandlebarUnlock => this == ZontesModelId.g368V1;
}