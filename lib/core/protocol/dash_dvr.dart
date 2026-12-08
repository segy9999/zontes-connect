import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:zontes_connect/core/platform/dash_lan.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

class DashClip {
  const DashClip({required this.name, required this.playUrl, required this.thumbUrl});

  final String name;
  final String playUrl;
  final String thumbUrl;
}

class DashDvrException implements Exception {
  DashDvrException(this.code, {this.detail});
  final String code;
  final String? detail;
}

/// نفس طلبات NConnect على كاميرا الشاشة: POST JSON على منفذ 7686 لبوابة الواي فاي.
class DashDvr {
  DashDvr({this.endpoint});

  final String? endpoint;
  String? lastEndpoint;
  List<String> tried = const [];

  Future<List<String>> dates(String camera) async {
    final body = await _postRaw(dvrDateBody(camera));
    if (body == null) throw DashDvrException('dvrOffline', detail: tried.join(' · '));
    return dvrDateList(body);
  }

  Future<List<String>> times(String camera, String date) async {
    final body = await _postRaw(dvrTimeBody(camera, date));
    if (body == null) throw DashDvrException('dvrOffline', detail: tried.join(' · '));
    return dvrTimeList(body);
  }

  Future<List<DashClip>> clips(String camera, String date, String time) async {
    final body = await _postRaw(dvrListBody(camera, date, time));
    if (body == null) throw DashDvrException('dvrOffline', detail: tried.join(' · '));
    return dvrClipList(body, base: lastEndpoint ?? _fallback);
  }

  Future<List<DashClip>> pictures() async {
    final body = await _postRaw(dvrPictureBody());
    if (body == null) throw DashDvrException('dvrOffline', detail: tried.join(' · '));
    return dvrPictureList(body, base: lastEndpoint ?? _fallback);
  }

  Future<String?> _postRaw(String body) async {
    final hosts = await _hosts();
    tried = [for (final host in hosts) '$host:${NConnectZontesConstants.dvrPort}'];
    try {
      for (final host in hosts) {
        final target = 'http://$host:${NConnectZontesConstants.dvrPort}';
        final text = await _post(target, body);
        if (text != null) {
          lastEndpoint = target;
          unawaited(rememberDashGateway(Uri.parse(target).host));
          return text;
        }
      }
      return null;
    } finally {
      await _unbindWifi();
    }
  }

  Future<List<String>> _hosts() async {
    final fixed = endpoint;
    if (fixed != null) {
      final host = Uri.parse(fixed).host;
      return [host.isEmpty ? NConnectZontesConstants.dvrHost : host];
    }
    return dashDvrHostCandidates();
  }

  Future<void> _unbindWifi() async {
    if (endpoint != null) return;
    await releaseDashLan();
  }

  Future<String?> _post(String target, String body) async {
    final uri = Uri.parse(target);
    if (Platform.isIOS) {
      final native = await dashDvrPost(uri.host, body);
      if (native != null) return native;
    }
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri).timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.add(utf8.encode(body));
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      return await response.transform(utf8.decoder).join();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

const _fallback = 'http://${NConnectZontesConstants.dvrHost}:${NConnectZontesConstants.dvrPort}';

String dvrDateBody(String camera) => '{"previewType": "$camera","METHOD": "VIDEO.DATE"}';

String dvrTimeBody(String camera, String date) => '{"METHOD": "VIDEO.TIME","date": "$date","previewType": "$camera"}';

String dvrListBody(String camera, String date, String time) =>
    '{"date": "$date","index": 0,"num": 120,"previewType": "$camera","sort": "des","time": "$time","METHOD": "VIDEO.INFO.LIST"}';

String dvrPictureBody() => '{"index": 0,"num": 100,"previewType": "all","sort": "des","METHOD": "PICTURE.INFO.LIST"}';

List<String> dvrDateList(String body) {
  final list = jsonDecode(body);
  if (list is! Map) return const [];
  final dates = list['dateList'];
  if (dates is! List) return const [];
  return [for (final item in dates) item.toString()];
}

List<String> dvrTimeList(String body) {
  final list = jsonDecode(body);
  if (list is! Map) return const [];
  final times = list['timeBeanList'];
  if (times is! List) return const [];
  final result = <String>[];
  for (final item in times) {
    if (item is Map && item['time'] != null && item['time'].toString().isNotEmpty) {
      result.add(item['time'].toString());
    }
  }
  return result;
}

List<DashClip> dvrClipList(String body, {String base = _fallback}) {
  final list = jsonDecode(body);
  if (list is! Map) return const [];
  final videos = list['videoBeanList'];
  if (videos is! List) return const [];
  final clips = <DashClip>[];
  for (final item in videos) {
    if (item is! Map) continue;
    final play = dvrAbs(item['playUrl']?.toString() ?? '', base);
    if (play.isEmpty) continue;
    final name = item['name']?.toString();
    clips.add(DashClip(
      name: (name == null || name.isEmpty) ? 'video.mp4' : name,
      playUrl: play,
      thumbUrl: dvrAbs(item['thumbUrl']?.toString() ?? '', base),
    ));
  }
  return clips;
}

List<DashClip> dvrPictureList(String body, {String base = _fallback}) {
  final list = jsonDecode(body);
  if (list is! Map) return const [];
  final photos = list['pictureBeanList'];
  if (photos is! List) return const [];
  final clips = <DashClip>[];
  for (final item in photos) {
    if (item is! Map) continue;
    final play = dvrAbs(item['pictureUrl']?.toString() ?? '', base);
    if (play.isEmpty) continue;
    final name = item['name']?.toString();
    clips.add(DashClip(
      name: (name == null || name.isEmpty) ? play.split('/').last : name,
      playUrl: play,
      thumbUrl: dvrAbs(item['thumbUrl']?.toString() ?? '', base),
    ));
  }
  return clips;
}

String? clipDay(String name) {
  final match = RegExp(r'(20\d{2})[-_]?(\d{2})[-_]?(\d{2})').firstMatch(name);
  if (match == null) return null;
  return '${match[1]}-${match[2]}-${match[3]}';
}

/// Absolute camera URLs stay as they are. A path is joined to [base] once.
/// A value that already contains `http://host:port` is not prefixed again.
/// A dash host with a different port is rewritten onto [base], the gateway we already reached.
String dvrAbs(String raw, String base) {
  var value = raw.trim();
  if (value.isEmpty) return '';
  final String resolved;
  final marks = RegExp(r'https?://').allMatches(value).toList();
  if (marks.isNotEmpty) {
    resolved = value.substring(marks.last.start);
  } else if (value.startsWith('//')) {
    resolved = 'http:$value';
  } else if (RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?(?:/|$)').hasMatch(value)) {
    resolved = 'http://$value';
  } else {
    final root = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    resolved = value.startsWith('/') ? '$root$value' : '$root/$value';
  }
  return _onDashOrigin(resolved, base);
}

/// اسم ملف محلي بامتداد، عشان المشغّل يعرف نوع المقطع.
String dvrLocalName(String name, String playUrl, {required bool image}) {
  final pathName = Uri.tryParse(playUrl)?.path.split('/').where((part) => part.isNotEmpty).lastOrNull ?? '';
  final raw = pathName.contains('.') ? pathName : name;
  var safe = raw.replaceAll(RegExp(r'[^0-9A-Za-z_.-]'), '_');
  if (safe.isEmpty || safe == '.' || safe == '_') safe = image ? 'photo.jpg' : 'clip.mp4';
  if (!safe.contains('.')) safe = image ? '$safe.jpg' : '$safe.mp4';
  if (safe.length > 64) safe = safe.substring(safe.length - 64);
  return safe;
}

String _onDashOrigin(String resolved, String base) {
  final uri = Uri.tryParse(resolved);
  final root = Uri.tryParse(base);
  if (uri == null || root == null || uri.host.isEmpty || root.host.isEmpty) return resolved;
  if (!isDashPrefix(uri.host) || !isDashPrefix(root.host)) return resolved;
  final port = root.hasPort ? root.port : NConnectZontesConstants.dvrPort;
  return Uri(
    scheme: root.scheme.isEmpty ? 'http' : root.scheme,
    host: root.host,
    port: port,
    path: uri.path.isEmpty ? '/' : uri.path,
    query: uri.query.isEmpty ? null : uri.query,
  ).toString();
}
