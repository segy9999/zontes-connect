import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:wifi_iot/wifi_iot.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_lan.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/platform/device_permissions.dart';
import 'package:zontes_connect/core/protocol/carbit_frame.dart';
import 'package:zontes_connect/core/protocol/carbit_phone.dart';
import 'package:zontes_connect/core/protocol/carbit_video.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

/// ترتيب NConnect 0.14.10 في `C0429Go.start` و `C0303Eo`:
///
/// 1. اسم الشبكة والباسورد من QR الشاشة (رابط Carbit، action بدون Wi-Fi Direct).
/// 2. ادخل واي فاي الشاشة. مش Wi-Fi Direct ومش المنفذ 10711.
/// 3. الموبايل يفتح 10922 و10921 و10920 ثم 10923–10925 عشان الشاشة تتصل به.
/// 4. الموبايل ينادي الشاشة على 10930 ويبعث إطار الترحيب ثم يقفل النداء.
/// 5. لما الشاشة تبعت فحص الرقم على 10922، الرد هو نفس رد NConnect.
/// جلسة واحدة للتطبيق. الخروج من صفحة الاتصال ما يقفلهاش.
final zontesLink = ZontesLinkSession();

var _autoStarting = false;

/// يبدأ اتصال الشاشة المحفوظ من غير ما يستنى ضغطة. لو الجلسة متوصلة أو بتتصل، ما يعيدش.
Future<void> startSavedDashLink() async {
  if (_autoStarting || zontesLink.connecting || zontesLink.linked) return;
  _autoStarting = true;
  try {
    final creds = CredentialsStore.cachedWifi ?? await CredentialsStore().loadWifi();
    if (creds == null || zontesLink.connecting || zontesLink.linked) return;
    await zontesLink.connect(creds);
  } finally {
    _autoStarting = false;
  }
}

class ZontesLinkSession {
  ZontesLinkSession();

  final _steps = StreamController<LinkStep>.broadcast();
  final _servers = <ServerSocket>[];
  final _open = <Socket>[];
  final _phone = CarbitPhone();
  var _closed = false;
  var _dashCalled = false;
  var _syncClock = false;
  var _channel = '';
  var _askTires = true;
  Timer? _tires;
  var _videoIndexed = false;
  var _videoIndex = 0;
  var _connecting = false;
  var _userStopped = false;
  var _retries = 0;
  Timer? _retry;
  ZontesDashWifiCredentials? _creds;
  LinkStep? lastStep;

  Stream<LinkStep> get steps => _steps.stream;

  /// السوكيتات والمشفّر لسه شغالين.
  bool get alive => !_closed && _servers.isNotEmpty;

  bool get connecting => _connecting;

  /// الشاشة ردت أو فتحت قناة. في الحالة دي ما نعيدش الاتصال وما نفضلش على «جاري الاتصال».
  bool get linked => !_closed && _servers.isNotEmpty && (_dashCalled || lastStep?.phase == LinkPhase.linked);

  Future<void> connect(ZontesDashWifiCredentials creds) async {
    if (_connecting || linked) return;
    _userStopped = false;
    _creds = creds;
    _retry?.cancel();
    _connecting = true;
    _closed = false;
    try {
      await _connect(creds);
    } finally {
      _connecting = false;
      final step = lastStep;
      if (step != null && !_steps.isClosed) _steps.add(step);
      if (linked) {
        _retries = 0;
      } else if (!_userStopped && !_closed) {
        _armRetry();
      }
    }
  }

  /// لو الشاشة لسه ما ردتش، نعيد النداء لوحدنا. الإلغاء اليدوي يوقف المحاولات.
  void _armRetry() {
    final creds = _creds;
    if (creds == null || _userStopped || linked || _retries >= 4) return;
    _retry?.cancel();
    final wait = Duration(seconds: 8 + _retries * 6);
    _retries++;
    _retry = Timer(wait, () {
      if (_userStopped || linked || _connecting) return;
      unawaited(connect(creds));
    });
  }

  Future<void> _connect(ZontesDashWifiCredentials creds) async {
    if (linked) {
      _emit(LinkPhase.linked, 'الاتصال لسه شغّال');
      return;
    }
    _emit(LinkPhase.checkSsid, 'شبكة الشاشة ${creds.ssid}');
    final allowed = await requestDevicePermissions();
    if (!allowed || _closed) {
      if (!_closed) _emit(LinkPhase.failed, 'محتاج صلاحية البلوتوث والمكان والواي فاي');
      return;
    }
    if (_closed || linked) return;
    await _join(creds);
    if (_closed || linked) return;

    final phoneIp = await _phoneIp();
    if (_servers.isEmpty) {
      _emit(LinkPhase.scouting, 'فتح منافذ الشاشة');
      final bound = await _listen(phoneIp);
      if (_closed) return;
      if (!bound) {
        _emit(LinkPhase.failed, 'الموبايل ما قدرش يفتح منفذ التحكم 10922');
        return;
      }
    } else if (_dashCalled) {
      _emit(LinkPhase.linked, 'الاتصال لسه شغّال');
      return;
    }

    String? shown;
    for (var attempt = 0; attempt < 12 && !_closed && !_dashCalled; attempt++) {
      if (_closed || _dashCalled) return;
      final lan = await readDashLan(bind: Platform.isAndroid);
      final where = lan.fromRoute ? 'بوابة الواي فاي ${lan.host}' : 'مفيش بوابة واي فاي، ${lan.host}';
      final line = '$where، منفذ ${NConnectZontesConstants.carbitMirrorPort}';
      if (line != shown) {
        shown = line;
        _emit(LinkPhase.waitingAck, line);
      }
      final answered = await _hello(lan.host);
      if (_closed) return;
      if (answered || _dashCalled) {
        _emit(LinkPhase.linked, _dashCalled ? 'الاتصال شغّال' : 'الشاشة ردت على النداء. مستني تكمل الاتصال على 10922');
        return;
      }
      for (var tick = 0; tick < 10 && !_closed && !_dashCalled; tick++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (!_closed && !_dashCalled) {
      _emit(
        LinkPhase.waitingDash,
        'المنافذ مفتوحة والنداء اتبعت. الشاشة لسه ما ردتش. استنى دقيقة بعد فتح السكوتر وسيّب الـ 5G شغّال.',
      );
    }
  }

  Future<void> close() async {
    _userStopped = true;
    _retries = 0;
    _retry?.cancel();
    _retry = null;
    _tires?.cancel();
    _tires = null;
    _closed = true;
    _dashCalled = false;
    _syncClock = false;
    _channel = '';
    _askTires = false;
    _videoIndexed = false;
    _videoIndex = 0;
    for (final socket in _open) {
      try {
        await socket.close();
      } catch (_) {}
    }
    _open.clear();
    for (final server in _servers) {
      try {
        await server.close();
      } catch (_) {}
    }
    _servers.clear();
    await releaseDashLan();
    if (Platform.isIOS) await stopCarbitCapture();
    await stopDashMeter();
    _emit(LinkPhase.idle, 'اتقفل');
  }

  Future<void> _join(ZontesDashWifiCredentials creds) async {
    if (!Platform.isAndroid) {
      _emit(LinkPhase.joiningWifi, 'اتأكد إن الآيفون داخل شبكة ${creds.ssid}، والباسورد ${creds.password}');
      return;
    }
    _emit(LinkPhase.joiningWifi, 'دخول ${creds.ssid}');
    try {
      await WiFiForIoTPlugin.connect(
        creds.ssid,
        password: creds.password,
        security: NetworkSecurity.WPA,
        joinOnce: false,
        withInternet: false,
      );
      await WiFiForIoTPlugin.forceWifiUsage(true);
    } catch (_) {}
    await Future<void>.delayed(const Duration(seconds: 2));
  }

  Future<bool> _listen(String? phoneIp) async {
    final address = phoneIp == null ? InternetAddress.anyIPv4 : InternetAddress(phoneIp);
    var control = false;
    for (final port in carbitListenPorts) {
      ServerSocket? server;
      try {
        server = await ServerSocket.bind(address, port, shared: true);
      } catch (_) {
        try {
          server = await ServerSocket.bind(InternetAddress.anyIPv4, port, shared: true);
        } catch (_) {
          server = null;
        }
      }
      if (server == null) continue;
      _servers.add(server);
      if (_closed) {
        _servers.remove(server);
        await server.close();
        continue;
      }
      if (port == carbitControlPort) control = true;
      server.listen((socket) {
        _prepare(socket);
        _open.add(socket);
        _dashCalled = true;
        final peer = _peer(socket.remoteAddress.address);
        if (peer != null) rememberDashPeer(peer);
        _emit(LinkPhase.linked, peer == null ? 'الشاشة اتصلت بالموبايل على المنفذ $port' : 'الشاشة $peer اتصلت على المنفذ $port');
        if (port == carbitControlPort) {
          unawaited(_serveControl(socket));
        } else {
          unawaited(_serveVideo(socket, dataPort: port == carbitVideoDataPort));
        }
      });
    }
    return control;
  }

  Future<bool> _hello(String host) async {
    Socket? socket;
    try {
      socket = await Socket.connect(host, NConnectZontesConstants.carbitMirrorPort, timeout: const Duration(milliseconds: 2500));
      _prepare(socket);
      _open.add(socket);
      socket.add(carbitFrame(carbitHelloCmd, utf8.encode(carbitHelloJson())));
      await socket.flush();
      final reader = _FrameReader(socket);
      final reply = await reader.next().timeout(const Duration(seconds: 3));
      final status = reply == null ? null : carbitJsonField(reply.text, 'status');
      if (status == 'false') {
        _emit(LinkPhase.failed, 'الشاشة رفضت الاتصال. جرب تاني.');
        return false;
      }
      return reply != null;
    } catch (_) {
      return false;
    } finally {
      if (socket != null) {
        _open.remove(socket);
        try {
          await socket.close();
        } catch (_) {}
      }
    }
  }

  /// `0x204b0` state 1. NConnect يكرر الطلب لأن الرد بيتأخر عن فتح القناة.
  void _pumpTires(Socket socket) {
    if (_closed || !_askTires) return;
    void send() {
      if (_closed) return;
      try {
        socket.add(carbitFrame(carbitTireAskCmd, utf8.encode(carbitTireAskJson)));
      } catch (_) {}
    }

    send();
    _tires?.cancel();
    var left = 8;
    _tires = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (_closed || !_askTires || left <= 0) {
        timer.cancel();
        return;
      }
      left -= 1;
      send();
    });
  }

  Future<void> _serveControl(Socket socket) async {
    final reader = _FrameReader(socket);
    try {
      while (!_closed) {
        final frame = await reader.next();
        if (frame == null) return;
        ingestCarbitFrame(frame.cmd, frame.body);
        if (frame.cmd == 65536) {
          _ack(socket, frame.cmd);
          await socket.flush();
          _emit(LinkPhase.linked, 'قناة التحكم اتفتحت');
        } else if (frame.cmd == carbitCarDataCmd) {
          _ack(socket, frame.cmd);
          socket.add(carbitFrame(carbitMapJsonCmd, utf8.encode(carbitMapJson)));
          socket.add(carbitFrame(carbitMapAskCmd, const []));
          _pumpTires(socket);
          await socket.flush();
          _emit(LinkPhase.linked, 'قناة بيانات الشاشة اتفتحت');
        } else if (frame.cmd == 65552) {
          final huid = carbitJsonField(frame.text, 'HUID') ?? '';
          final name = carbitJsonField(frame.text, 'HUName') ?? '';
          _syncClock = carbitJsonField(frame.text, 'supportSyncCorrectTime') == 'true';
          _channel = carbitJsonField(frame.text, 'channel') ?? '';
          // الشاشة أحيانًا ما تعلنش بت ضغط الإطارات، والعداد لسه فاضي. نطلب 0x204b0 برضه.
          _askTires = true;
          _pumpTires(socket);
          socket.add(carbitFrame(frame.cmd + 1, utf8.encode(_phone.intro(huid))));
          await socket.flush();
          _emit(LinkPhase.linked, name.isEmpty ? 'الشاشة عرّفت نفسها' : 'اتصلت شاشة $name');
        } else if (frame.cmd == carbitTimeCmd) {
          socket.add(carbitFrame(frame.cmd + 1, utf8.encode(carbitTimeReply(sync: _syncClock, channel: _channel))));
          await socket.flush();
          _emit(LinkPhase.linked, 'الساعة اتبعتت للشاشة');
        } else if (frame.cmd == carbitSnCmd) {
          _ack(socket, frame.cmd);
          final id = carbitJsonField(frame.text, 'sn') ?? '';
          final client = carbitJsonField(frame.text, 'client_set') ?? 'easy_conn';
          socket.add(carbitFrame(carbitSnResultCmd, utf8.encode(carbitSnJson(id, client))));
          await socket.flush();
          _emit(LinkPhase.linked, 'الشاشة قبلت الرقم. الاتصال شغّال.');
        } else if (frame.cmd == carbitNetCmd) {
          _ack(socket, frame.cmd);
          await socket.flush();
        } else if ((frame.cmd & 1) == 0) {
          _ack(socket, frame.cmd);
          await socket.flush();
        }
      }
    } catch (_) {}
  }

  Future<void> _serveVideo(Socket socket, {required bool dataPort}) async {
    if (Platform.isIOS) {
      await startDashMeter();
      await startCarbitCapture(800, 480);
      _emit(LinkPhase.linked, 'عداد الشاشة بيتحضّر');
    }
    final reader = _VideoReader(socket);
    try {
      while (!_closed) {
        final command = await reader.next(timeout: dataPort ? const Duration(seconds: 20) : null);
        if (command == null) return;
        final answer = carbitVideoAnswer(command);
        if (answer.kind == CarbitVideoKind.frame) {
          if (!Platform.isIOS) {
            _emit(LinkPhase.linked, 'الشاشة طلبت إطار صورة؛ الترميز متاح على الآيفون فقط.');
            continue;
          }
          final frame = await _nextFrame(socket);
          if (frame == null) {
            _emit(LinkPhase.linked, 'الشاشة طلبت صورة ولسه الإطار مش جاهز');
            continue;
          }
          _writeVideoFrame(socket, frame);
          await socket.flush();
          _emit(LinkPhase.linked, 'الصورة بتتبعت للشاشة');
          continue;
        }
        if (answer.kind == CarbitVideoKind.ignore || answer.bytes == null) continue;
        socket.add(answer.bytes!);
        await socket.flush();
        if (command.cmd == 16) {
          _videoIndexed = command.body.length > 29 && command.body[29] == 1;
          if (Platform.isIOS && answer.width > 0 && answer.height > 0) {
            await startCarbitCapture(answer.width, answer.height);
          }
          _emit(LinkPhase.linked, 'الشاشة طلبت صورة ${answer.width}×${answer.height}');
        } else if (command.cmd == 112) {
          if (Platform.isIOS) await syncCarbitCapture();
          _emit(LinkPhase.linked, 'الشاشة طلبت بدء الصورة');
        }
      }
    } catch (_) {}
  }

  void _ack(Socket socket, int cmd) {
    socket.add(carbitFrame(cmd + 1, const []));
  }

  Future<Uint8List?> _nextFrame(Socket socket) async {
    final deadline = DateTime.now().add(const Duration(seconds: 6));
    var open = true;
    unawaited(socket.done.then((_) {
      open = false;
    }, onError: (Object _, StackTrace __) {
      open = false;
    }));
    while (!_closed && open && DateTime.now().isBefore(deadline)) {
      final frame = await pollCarbitFrame(timeoutMs: 250);
      if (frame != null && frame.isNotEmpty) return frame;
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero || !open || _closed) break;
      await Future<void>.delayed(
        left < const Duration(milliseconds: 250) ? left : const Duration(milliseconds: 250),
      );
    }
    return null;
  }

  void _writeVideoFrame(Socket socket, Uint8List frame) {
    if (_videoIndexed) {
      final head = ByteData(8);
      head.setUint32(0, frame.length + 4, Endian.little);
      head.setUint32(4, _videoIndex, Endian.little);
      _videoIndex = (_videoIndex + 1) & 0x7fffffff;
      socket.add(head.buffer.asUint8List());
    } else {
      final head = ByteData(4);
      head.setUint32(0, frame.length, Endian.little);
      socket.add(head.buffer.asUint8List());
    }
    socket.add(frame);
  }

  void _prepare(Socket socket) {
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {}
  }

  String? _peer(String host) {
    final value = host.startsWith('::ffff:') ? host.substring(7) : host;
    return isDashPrefix(value) ? value : null;
  }

  Future<String?> _phoneIp() async {
    try {
      final ip = await WiFiForIoTPlugin.getIP();
      final parts = ip?.split('.') ?? const <String>[];
      if (parts.length == 4 && parts.every((part) => int.tryParse(part) != null)) return ip;
    } catch (_) {}
    return null;
  }

  void _emit(LinkPhase phase, String message) {
    final step = LinkStep(phase, message);
    lastStep = step;
    if (!_steps.isClosed) _steps.add(step);
  }
}

class _FrameReader {
  _FrameReader(Socket socket) {
    socket.listen(
      (chunk) {
        _buf.addAll(chunk);
        _wake();
      },
      onError: (Object _) {
        _done = true;
        _wake();
      },
      onDone: () {
        _done = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  final _buf = <int>[];
  var _done = false;
  Completer<void>? _wait;

  Future<CarbitFrame?> next() async {
    final header = await _take(16);
    if (header == null) return null;
    final length = ByteData.sublistView(header).getUint32(4, Endian.little);
    if (length < 16 || length > 4194304) return null;
    final body = await _take(length - 16);
    if (body == null) return null;
    return carbitParse(header, body);
  }

  Future<Uint8List?> _take(int count) async {
    while (_buf.length < count && !_done) {
      final wait = _wait ??= Completer<void>();
      try {
        await wait.future.timeout(const Duration(seconds: 20));
      } catch (_) {
        if (identical(_wait, wait)) _wait = null;
        break;
      }
    }
    if (_buf.length < count) return null;
    final out = Uint8List.fromList(_buf.sublist(0, count));
    _buf.removeRange(0, count);
    return out;
  }

  void _wake() {
    final wait = _wait;
    _wait = null;
    if (wait != null && !wait.isCompleted) wait.complete();
  }
}

class _VideoReader {
  _VideoReader(Socket socket) {
    socket.listen(
      (chunk) {
        _buf.addAll(chunk);
        _wake();
      },
      onError: (Object _) {
        _done = true;
        _wake();
      },
      onDone: () {
        _done = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  final _buf = <int>[];
  var _done = false;
  Completer<void>? _wait;

  Future<CarbitVideoCommand?> next({Duration? timeout}) async {
    final header = await _take(8, timeout);
    if (header == null) return null;
    final length = ByteData.sublistView(header).getUint16(2, Endian.little);
    final body = await _take(length, timeout);
    if (body == null) return null;
    return carbitVideoParse(header, body);
  }

  Future<Uint8List?> _take(int count, Duration? timeout) async {
    while (_buf.length < count && !_done) {
      final wait = _wait ??= Completer<void>();
      try {
        if (timeout == null) {
          await wait.future;
        } else {
          await wait.future.timeout(timeout);
        }
      } catch (_) {
        if (identical(_wait, wait)) _wait = null;
        break;
      }
    }
    if (_buf.length < count) return null;
    final out = Uint8List.fromList(_buf.sublist(0, count));
    _buf.removeRange(0, count);
    return out;
  }

  void _wake() {
    final wait = _wait;
    _wait = null;
    if (wait != null && !wait.isCompleted) wait.complete();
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
