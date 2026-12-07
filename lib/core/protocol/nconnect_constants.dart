/// ثوابت مستخرجة من NConnect 0.14.3 (classes.dex + assets) — Zontes فقط.
abstract final class NConnectZontesConstants {
  static const carbitMirrorPort = 10930;

  /// DVR على شبكة دراجة Zontes (نفس Wi‑Fi بعد QR الخريطة).
  static const dvrHost = '192.168.3.1';
  static const dvrPort = 7686;

  static const prefsConfig = 'nconnect_zontes_config';
  static const prefsDvr = 'nconnect_zontes_dvr';
  static const prefsUnlock368Gv1 = 'zontes_368g_v1';

  /// تحكم الدراجة (فتح/قفل/شنطة/تانك) مش EyLink.
  /// EyLink و `KTEY_` في نفس الـ APK لدراجات تانية (Keeway وغيرها).
  /// Zontes: QR من SET › Information فيه كود PKE (15 حرف) و/أو MCU،
  /// والتطبيق يبني token ويبعت الطلب على البلوتوث.
  static const pkeLength = 15;
  static const mcuHexLength = 32;
  static const bluetoothPinLength = 6;

  /// الرقم اللي السكوتر بيطلبه على البلوتوث. NConnect مش كاتبه جوه الـ APK؛
  /// بيظهر خانة إدخال 6 أرقام ويحفظها بعد أول مرة (`Đã lưu mật khẩu`).
  static const knownBluetoothPin = '565656';

  /// باسورد واي فاي الشاشة الثابت (من 1 لـ 8). NConnect بياخده من QR الخريطة
  /// ويحفظه، ومش لاقي الرقم مكتوب لوحده في ملف النصوص.
  static const knownDashWifiPassword = '12345678';

  /// بعد تشغيل الدراجة قبل أن يكون Wi‑Fi الشاشة جاهزاً (من UI NConnect).
  static const dashWifiBootDelay = Duration(seconds: 60);
}