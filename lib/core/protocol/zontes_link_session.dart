import 'dart:async';
import 'dart:io';

import 'package:wifi_iot/wifi_iot.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/platform/device_permissions.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

/// نفس ترتيب NConnect 0.14.3 للوصول لشاشة Zontes (من سلاسل `classes.dex`):
///
/// 1. اقبل شبكة الشاشة فقط: `^(ylfk|zt[_-]?|zontes)`
/// 2. ادخل الـ Wi‑Fi (مش Wi‑Fi Direct / مش المنفذ 10711)
/// 3. استكشف عنوان الشاشة (`carbit_scout`)
/// 4. افتح **TCP 10930** — مسار Carbit PXC
/// 5. انتظر ACK حتى 6 ثوانٍ (`carbit-accept` / `carbit-beat`)
class ZontesLinkSession {
  ZontesLinkSession();

  static final bikeSsid = RegExp(r'^(ylfk|zt[_-]?|zontes)', caseSensitive: false);

  /// عناوين ظهرت حرفياً في NConnect؛ الأولوية لبوابة الشبكة الحالية ثم 192.168.3.1
  static const scoutHosts = <String>[
    '192.168.3.1',
    '192.168.49.1',
    '192.168.43.1',
    '192.168.4.1',
    '192.168.0.1',
    '192.168.10.1',
    '192.168.100.1',
    '192.168.2.1',
  ];

  final _steps = StreamController<LinkStep>.broadcast();
  Socket? _mirror;
  Timer? _beat;

  Stream<LinkStep> get steps => _steps.stream;

  Future<void> connect(ZontesDashWifiCredentials creds) async {
    final allowed = await requestDevicePermissions();
    if (!allowed) {
      _emit(LinkPhase.failed, 'محتاج صلاحية البلوتوث والمكان والواي فاي');
      return;
    }
    _emit(LinkPhase.checkSsid, 'فحص اسم الشبكة ${creds.ssid}');
    if (!bikeSsid.hasMatch(creds.ssid.trim())) {
      _emit(
        LinkPhase.failed,
        'NConnect يتجاهل أي Wi‑Fi مش بتاع الشاشة (ZT_ / ylfk / zontes). امسح QR الـ iOS.',
      );
      return;
    }

    if (Platform.isIOS) {
      _emit(
        LinkPhase.joiningWifi,
        'الآيفون بيدخل شبكة ${creds.ssid} من الإعدادات. الباسورد ${creds.password}. بعد الدخول التطبيق يدور على الشاشة.',
      );
    } else {
      _emit(LinkPhase.joiningWifi, 'دخول ${creds.ssid}');
      try {
        final joined = await WiFiForIoTPlugin.connect(
          creds.ssid,
          password: creds.password,
          security: NetworkSecurity.WPA,
          joinOnce: false,
          withInternet: false,
        );
        if (joined != true) {
          _emit(LinkPhase.failed, 'الموبايل رفض شبكة الشاشة');
          return;
        }
        await WiFiForIoTPlugin.forceWifiUsage(true);
      } catch (e) {
        _emit(LinkPhase.failed, 'أندرويد رفض دخول شبكة الشاشة. ($e)');
        return;
      }
      _emit(
        LinkPhase.waitingDash,
        'انتظار تشغيل واي فاي الشاشة (حتى ${NConnectZontesConstants.dashWifiBootDelay.inSeconds} ث)',
      );
      await Future<void>.delayed(NConnectZontesConstants.dashWifiBootDelay);
    }

    final hosts = await _scoutOrder();
    _emit(LinkPhase.scouting, 'بحث عن الشاشة على المنفذ ${NConnectZontesConstants.carbitMirrorPort}');

    Socket? socket;
    String? hit;
    for (final host in hosts) {
      _emit(LinkPhase.scouting, 'تجربة $host:${NConnectZontesConstants.carbitMirrorPort}');
      try {
        socket = await Socket.connect(
          host,
          NConnectZontesConstants.carbitMirrorPort,
          timeout: const Duration(milliseconds: 1200),
        );
        hit = host;
        break;
      } catch (_) {}
    }

    if (socket == null || hit == null) {
      _emit(
        LinkPhase.failed,
        'مفيش حد فاتح 10930. استنى دقيقة بعد تدوير السكوتر وحاول تاني.',
      );
      return;
    }

    _mirror = socket;
    _emit(LinkPhase.waitingAck, 'متصل بـ $hit:10930 — انتظار ACK (6 ث)');

    final ack = await _readAck(socket);
    if (ack.isEmpty) {
      _emit(
        LinkPhase.waitingAck,
        'السوكت مفتوح ومفيش ACK لسه. NConnect بيفشل الخطوة دي بعد 6 ث لو الشاشة ما ردتش.',
      );
    } else {
      _emit(LinkPhase.linked, 'الشاشة ردت ${ack.length} بايت من $hit:10930');
    }

    _beat?.cancel();
    _beat = Timer.periodic(const Duration(seconds: 1), (_) {
      // carbit-beat: نبضة الإبقاء. البايتات بتيجي من الـ ACK الفعلي، مش هنبعّت تخمين.
    });
  }

  Future<void> close() async {
    _beat?.cancel();
    await _mirror?.close();
    _mirror = null;
    _emit(LinkPhase.idle, 'اتقفل');
  }

  Future<List<String>> _scoutOrder() async {
    final ordered = <String>[];
    try {
      final ip = await WiFiForIoTPlugin.getIP();
      final gateway = _gatewayFrom(ip);
      if (gateway != null) ordered.add(gateway);
    } catch (_) {}
    for (final host in scoutHosts) {
      if (!ordered.contains(host)) ordered.add(host);
    }
    return ordered;
  }

  String? _gatewayFrom(String? ip) {
    if (ip == null) return null;
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.1';
  }

  Future<List<int>> _readAck(Socket socket) async {
    final completer = Completer<List<int>>();
    final bytes = <int>[];
    late final StreamSubscription<List<int>> sub;
    sub = socket.listen(
      (chunk) {
        bytes.addAll(chunk);
        if (!completer.isCompleted) completer.complete(List<int>.from(bytes));
      },
      onError: (Object _) {
        if (!completer.isCompleted) completer.complete(bytes);
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(bytes);
      },
      cancelOnError: true,
    );
    final result = await completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => bytes,
    );
    await sub.cancel();
    return result;
  }

  void _emit(LinkPhase phase, String message) {
    if (!_steps.isClosed) {
      _steps.add(LinkStep(phase, message));
    }
  }
}

enum LinkPhase {
  idle,
  checkSsid,
  joiningWifi,
  waitingDash,
  scouting,
  waitingAck,
  linked,
  failed,
}

class LinkStep {
  const LinkStep(this.phase, this.message);

  final LinkPhase phase;
  final String message;
}
