import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

/// يحلّل محتوى QR الخريطة من شاشة Zontes.
/// التنسيق الفعلي يُستخرج من الهندسة العكسية — هنا تخمينات شائعة لـ WIFI:T:…
class WifiQrParser {
  ZontesDashWifiCredentials? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // WIFI:T:WPA;S:ZT_xxxxx;P:password;;
    if (trimmed.startsWith('WIFI:')) {
      final ssid = _extract(trimmed, 'S:');
      final password = _extract(trimmed, 'P:');
      if (ssid != null && ssid.isNotEmpty) {
        final pass = (password == null || password.isEmpty)
            ? NConnectZontesConstants.knownDashWifiPassword
            : password;
        return ZontesDashWifiCredentials(
          ssid: ssid,
          password: pass,
          scannedAt: DateTime.now(),
        );
      }
    }

    // JSON احتياطي
    if (trimmed.startsWith('{')) {
      try {
        // تجنّب استيراد dart:convert في المستقبل إن أردت توسيعه
        return null;
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  String? _extract(String wifi, String key) {
    final start = wifi.indexOf(key);
    if (start < 0) return null;
    final from = start + key.length;
    final end = wifi.indexOf(';', from);
    if (end < 0) return wifi.substring(from);
    return wifi.substring(from, end);
  }
}