import 'dart:async';

import 'package:zontes_connect/core/models/wifi_credentials.dart';

/// واجهة عرض الخريطة على شاشة Zontes عبر Wi‑Fi.
/// املأ التنفيذ بعد تحليل حركة NConnect / الشاشة.
abstract class MapWifiClient {
  Future<void> connectToDash(ZontesDashWifiCredentials creds);

  Future<void> startMapStream();

  Future<void> disconnect();

  Stream<MapWifiStatus> get status;
}

enum MapWifiPhase {
  idle,
  waitingDashWifiBoot,
  joiningWifi,
  handshaking,
  streaming,
  error,
}

class MapWifiStatus {
  const MapWifiStatus(this.phase, {this.message});

  final MapWifiPhase phase;
  final String? message;
}

class StubMapWifiClient implements MapWifiClient {
  StubMapWifiClient() {
    _statusController.add(const MapWifiStatus(MapWifiPhase.idle));
  }

  final _statusController = StreamController<MapWifiStatus>.broadcast();

  @override
  Stream<MapWifiStatus> get status => _statusController.stream;

  void _emit(MapWifiPhase phase, [String? message]) {
    _statusController.add(MapWifiStatus(phase, message: message));
  }

  @override
  Future<void> connectToDash(ZontesDashWifiCredentials creds) async {
    _emit(MapWifiPhase.joiningWifi, 'اتصال بـ ${creds.ssid} — stub');
    await Future<void>.delayed(const Duration(seconds: 1));
    _emit(MapWifiPhase.handshaking, 'بانتظار بروتوكول حقيقي');
  }

  @override
  Future<void> startMapStream() async {
    _emit(MapWifiPhase.streaming, 'لا يوجد بث للشاشة بعد');
  }

  @override
  Future<void> disconnect() async {
    _emit(MapWifiPhase.idle);
  }
}