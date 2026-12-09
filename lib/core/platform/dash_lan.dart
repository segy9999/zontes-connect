import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/protocol/dash_movie.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

const _dashHostKey = 'zc_dash_gateway';

const _channel = MethodChannel('zontes_connect/lan');

const dashLanPrefixes = [
  '192.168.3.',
  '192.168.2.',
  '192.168.49.',
  '192.168.43.',
  '192.168.10.',
  '192.168.4.',
  '192.72.1.',
];

String? dashPeerHost;

bool isDashPrefix(String ip) => dashLanPrefixes.any(ip.startsWith);

/// بوابة الكاميرا في NConnect دائماً آخر خانة = 1 لشبكة الشاشة.
String? dashSubnetGateway(String host) {
  final value = host.startsWith('::ffff:') ? host.substring(7) : host;
  if (!isDashPrefix(value)) return null;
  final parts = value.split('.');
  if (parts.length != 4) return null;
  return '${parts[0]}.${parts[1]}.${parts[2]}.1';
}

void rememberDashPeer(String host) {
  final gateway = dashSubnetGateway(host);
  if (gateway == null) return;
  dashPeerHost = gateway;
  unawaited(_saveDashHost(gateway));
}

Future<void> rememberDashGateway(String host) async {
  if (!isDashPrefix(host)) return;
  dashPeerHost = host;
  await _saveDashHost(host);
}

Future<void> _saveDashHost(String host) async {
  await (await SharedPreferences.getInstance()).setString(_dashHostKey, host);
}

Future<String?> _loadDashHost() async {
  final saved = (await SharedPreferences.getInstance()).getString(_dashHostKey);
  if (saved != null && isDashPrefix(saved)) return saved;
  return null;
}

class DashLan {
  const DashLan(this.host, {required this.fromRoute});

  final String host;
  final bool fromRoute;
}

/// بوابة واي فاي الشاشة من جدول التوجيه، بنفس اختيار NConnect في `C5006j91.m9468q`.
Future<DashLan> readDashLan({bool bind = false}) async {
  try {
    final host = await _channel.invokeMethod<String>(bind ? 'bind' : 'gateway');
    if (host != null && isDashPrefix(host)) {
      await rememberDashGateway(host);
      return DashLan(host, fromRoute: true);
    }
  } catch (_) {}
  final local = await _interfaceGateway();
  if (local != null) {
    await rememberDashGateway(local);
    return DashLan(local, fromRoute: true);
  }
  final peer = dashPeerHost;
  if (peer != null) return DashLan(peer, fromRoute: true);
  final saved = await _loadDashHost();
  if (saved != null) return DashLan(saved, fromRoute: true);
  return const DashLan(NConnectZontesConstants.dvrHost, fromRoute: false);
}

/// ترتيب NConnect: بوابة المسار، ثم عنوان الاتصال المحفوظ، ثم الافتراضي.
Future<List<String>> dashDvrHostCandidates() async {
  final seen = <String>{};
  final out = <String>[];
  void add(String? host) {
    if (host == null || !isDashPrefix(host)) return;
    if (seen.add(host)) out.add(host);
  }

  try {
    add(await _channel.invokeMethod<String>('gateway'));
  } catch (_) {}
  add(await _interfaceGateway());
  add(dashPeerHost);
  add(await _loadDashHost());
  add(NConnectZontesConstants.dvrHost);
  return out;
}

/// على iOS: POST للكاميرا من غير 5G — نفس ربط NConnect بشبكة الواي فاي.
Future<String?> dashDvrPost(String host, String body) async {
  if (!Platform.isIOS) return null;
  try {
    return await _channel.invokeMethod<String>('dvrPost', {'host': host, 'body': body});
  } catch (_) {
    return null;
  }
}

class DashFetch {
  const DashFetch.ok([this.path]) : ok = true, error = null, offline = false;
  const DashFetch.fail(this.error, {this.offline = true}) : ok = false, path = null;

  final bool ok;
  final String? error;
  final String? path;
  final bool offline;
}

Future<String?> pollDashTelem(String host) async {
  if (!Platform.isIOS || !isDashPrefix(host)) return null;
  try {
    return await _channel.invokeMethod<String>('telem', {'host': host});
  } catch (_) {
    return null;
  }
}

/// GET للفيديو أو الصورة. على iOS من واجهة الواي فاي، من غير بيانات الموبايل.
Future<DashFetch> fetchDashFile(String url, String dest) async {
  if (Platform.isIOS) {
    try {
      final raw = await _channel.invokeMethod<Object?>('dvrDownload', {'url': url, 'path': dest});
      if (raw is Map) {
        final path = raw['path'] as String?;
        final error = raw['error'] as String?;
        if (path != null && path.isNotEmpty) {
          final file = File(path);
          if (await file.exists() && await file.length() > 32) return _settleMovie(path);
          return DashFetch.fail(error ?? 'empty file', offline: error == null);
        }
        return DashFetch.fail(error ?? 'no file');
      }
      if (raw is String && raw.isNotEmpty) {
        final file = File(raw);
        if (await file.exists() && await file.length() > 32) return _settleMovie(raw);
        return const DashFetch.fail('empty file');
      }
      return const DashFetch.fail('no reply');
    } catch (error) {
      return DashFetch.fail('$error');
    }
  }
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 20));
    final response = await request.close().timeout(const Duration(minutes: 3));
    if (response.statusCode != 200) return DashFetch.fail('http ${response.statusCode}');
    final file = File(dest);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    await response.pipe(sink);
    await sink.close();
    if (!await file.exists() || await file.length() < 32) return const DashFetch.fail('empty file');
    return _settleMovie(file.path);
  } catch (error) {
    return DashFetch.fail('$error');
  } finally {
    client.close(force: true);
  }
}

/// ملف HTML أو JSON مش فيديو. MPEG-TS بيتحول لـ MP4. MP4 من غير moov ملف مقطوع.
Future<DashFetch> _settleMovie(String path) async {
  final file = File(path);
  final length = await file.length();
  final headEnd = length < 4096 ? length : 4096;
  final head = await file.openRead(0, headEnd).fold<BytesBuilder>(BytesBuilder(), (builder, chunk) {
    builder.add(chunk);
    return builder;
  });
  final sniff = sniffDashMedia(head.toBytes());
  if (sniff.kind == DashContainer.text) {
    return DashFetch.fail(sniff.detail ?? 'not a video ($length bytes)', offline: false);
  }
  if (sniff.kind == DashContainer.transport) {
    final outPath = '$path.play.mp4';
    final ok = await remuxTransportFile(file, File(outPath));
    if (!ok) return DashFetch.fail('MPEG-TS $length bytes', offline: false);
    try {
      await file.delete();
      await File(outPath).rename(path);
      return DashFetch.ok(path);
    } catch (_) {
      return DashFetch.ok(outPath);
    }
  }
  if (sniff.kind == DashContainer.mp4 && !await fileContainsAscii(file, 'moov')) {
    return DashFetch.fail('truncated $length bytes, no moov', offline: false);
  }
  return DashFetch.ok(path);
}

Future<bool> downloadDashFile(String url, String dest) async {
  return (await fetchDashFile(url, dest)).ok;
}

/// نفس فرع `C5006j91.m9468q` لما المسار من غير بوابة: آخر خانة من عنوان الواجهة تبقى 1.
Future<String?> _interfaceGateway() async {
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLinkLocal: false);
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!isDashPrefix(address.address)) continue;
        final parts = address.address.split('.');
        if (parts.length != 4) continue;
        return '${parts[0]}.${parts[1]}.${parts[2]}.1';
      }
    }
  } catch (_) {}
  return null;
}

Future<void> releaseDashLan() async {
  try {
    await _channel.invokeMethod<void>('unbind');
  } catch (_) {}
}
