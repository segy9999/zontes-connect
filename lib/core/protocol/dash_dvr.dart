import 'dart:convert';
import 'dart:io';

import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

class DashClip {
  const DashClip({required this.name, required this.playUrl, required this.thumbUrl});

  final String name;
  final String playUrl;
  final String thumbUrl;
}

class DashDvrException implements Exception {
  DashDvrException(this.code);
  final String code;
}

/// نفس طلبات NConnect على كاميرا الشاشة: POST JSON على المنفذ 7686.
class DashDvr {
  DashDvr({String? endpoint}) : endpoint = endpoint ?? 'http://${NConnectZontesConstants.dvrHost}:${NConnectZontesConstants.dvrPort}';

  final String endpoint;

  Future<List<String>> dates(String camera) async {
    final body = await _postJson({'previewType': camera, 'METHOD': 'VIDEO.DATE'});
    if (body == null) throw DashDvrException('dvrOffline');
    return dvrDateList(body);
  }

  Future<List<String>> times(String camera, String date) async {
    final body = await _postJson({'METHOD': 'VIDEO.TIME', 'date': date, 'previewType': camera});
    if (body == null) throw DashDvrException('dvrOffline');
    return dvrTimeList(body);
  }

  Future<List<DashClip>> clips(String camera, String date, String time) async {
    final body = await _postJson({
      'date': date,
      'index': 0,
      'num': 120,
      'previewType': camera,
      'sort': 'des',
      'time': time,
      'METHOD': 'VIDEO.INFO.LIST',
    });
    if (body == null) throw DashDvrException('dvrOffline');
    return dvrClipList(body);
  }

  Future<List<DashClip>> pictures(String camera) async {
    final body = await _postJson({
      'index': 0,
      'num': 100,
      'previewType': camera,
      'sort': 'des',
      'METHOD': 'PICTURE.INFO.LIST',
    });
    if (body == null) throw DashDvrException('dvrOffline');
    return dvrPictureList(body);
  }

  Future<String?> _postJson(Map<String, Object> body) => _post(jsonEncode(body));

  Future<String?> _post(String body) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse(endpoint)).timeout(const Duration(seconds: 8));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.add(utf8.encode(body));
      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      return await response.transform(utf8.decoder).join();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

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

List<DashClip> dvrClipList(String body) {
  final list = jsonDecode(body);
  if (list is! Map) return const [];
  final videos = list['videoBeanList'];
  if (videos is! List) return const [];
  final clips = <DashClip>[];
  for (final item in videos) {
    if (item is! Map) continue;
    final play = _abs(item['playUrl']?.toString() ?? '');
    if (play.isEmpty) continue;
    final name = item['name']?.toString();
    clips.add(DashClip(
      name: (name == null || name.isEmpty) ? 'video.mp4' : name,
      playUrl: play,
      thumbUrl: _abs(item['thumbUrl']?.toString() ?? ''),
    ));
  }
  return clips;
}

List<DashClip> dvrPictureList(String body) {
  final list = jsonDecode(body);
  if (list is! Map) return const [];
  final photos = list['pictureBeanList'];
  if (photos is! List) return const [];
  final clips = <DashClip>[];
  for (final item in photos) {
    if (item is! Map) continue;
    final play = _abs(item['pictureUrl']?.toString() ?? '');
    if (play.isEmpty) continue;
    final name = item['name']?.toString();
    clips.add(DashClip(
      name: (name == null || name.isEmpty) ? play.split('/').last : name,
      playUrl: play,
      thumbUrl: _abs(item['thumbUrl']?.toString() ?? ''),
    ));
  }
  return clips;
}

String? clipDay(String name) {
  final match = RegExp(r'(20\d{2})[-_]?(\d{2})[-_]?(\d{2})').firstMatch(name);
  if (match == null) return null;
  return '${match[1]}-${match[2]}-${match[3]}';
}

String _abs(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  if (value.startsWith('http://') || value.startsWith('https://')) return value;
  final base = 'http://${NConnectZontesConstants.dvrHost}:${NConnectZontesConstants.dvrPort}';
  if (value.startsWith('/')) return '$base$value';
  return '$base/$value';
}
