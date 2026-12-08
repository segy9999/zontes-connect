import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';

/// بيانات QR الخريطة تُخزَّن محلياً فقط (كما في دليل NConnect).
class CredentialsStore {
  CredentialsStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _wifiKey = 'zontes_dash_wifi';
  static const _bikeKey = 'zontes_bike_qr';
  static const _pinKey = 'zontes_bt_pin';

  /// آخر شبكة اتقرأت. الشاشة تعرضها من غير ما تستنى قراءة الخزنة.
  static ZontesDashWifiCredentials? cachedWifi;

  Future<void> saveWifi(ZontesDashWifiCredentials creds) async {
    cachedWifi = creds;
    await _storage.write(key: _wifiKey, value: jsonEncode(creds.toJson()));
  }

  Future<ZontesDashWifiCredentials?> loadWifi() async {
    final raw = await _storage.read(key: _wifiKey);
    if (raw == null) {
      cachedWifi = null;
      return null;
    }
    final creds = ZontesDashWifiCredentials.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    cachedWifi = creds;
    return creds;
  }

  Future<void> clearWifi() async {
    cachedWifi = null;
    await _storage.delete(key: _wifiKey);
  }

  Future<void> saveBikeQr(String raw) => _storage.write(key: _bikeKey, value: raw);

  Future<String?> loadBikeQr() => _storage.read(key: _bikeKey);

  Future<void> savePin(String pin) => _storage.write(key: _pinKey, value: pin);

  Future<String?> loadPin() => _storage.read(key: _pinKey);
}