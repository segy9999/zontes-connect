import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

/// QR الشاشة الرئيسية. NConnect بيقبل WIFI: ورابط Carbit اللي فيه ssid و pwd.
class WifiQrParser {
  ZontesDashWifiCredentials? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.toUpperCase().startsWith('WIFI:')) {
      final ssid = _extract(trimmed, 'S:');
      final password = _extract(trimmed, 'P:');
      if (ssid != null && ssid.isNotEmpty) {
        return _creds(ssid, password);
      }
    }

    final query = _query(trimmed);
    if (query == null) return null;
    final ssid = _filled(query['ssid']) ?? _filled(query['name']);
    if (ssid == null) return null;
    return _creds(ssid, _filled(query['pwd']) ?? _filled(query['password']));
  }

  ZontesDashWifiCredentials _creds(String ssid, String? password) {
    final pass = (password == null || password.isEmpty) ? NConnectZontesConstants.knownDashWifiPassword : password;
    return ZontesDashWifiCredentials(ssid: ssid, password: pass, scannedAt: DateTime.now());
  }

  Map<String, String>? _query(String raw) {
    final mark = raw.indexOf('?');
    if (mark < 0) return null;
    var body = raw.substring(mark + 1);
    final hash = body.indexOf('#');
    if (hash >= 0) body = body.substring(0, hash);
    if (body.isEmpty) return null;
    final map = <String, String>{};
    for (final part in body.split('&')) {
      final split = part.indexOf('=');
      if (split <= 0) continue;
      final key = part.substring(0, split).toLowerCase();
      var value = part.substring(split + 1);
      try {
        value = Uri.decodeComponent(value);
      } catch (_) {}
      map[key] = value;
    }
    return map.isEmpty ? null : map;
  }

  String? _filled(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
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
