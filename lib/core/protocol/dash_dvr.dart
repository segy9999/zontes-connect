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

  Future<List<DashClip>> load() async {
    final datesBody = await _post('{"previewType":"front","METHOD":"VIDEO.DATE"}');
    if (datesBody == null) throw DashDvrException('dvrOffline');
    final dates = dvrDateList(datesBody);
    final clips = <DashClip>[];
    for (final date in dates.take(8)) {
      final timesBody = await _post('{"METHOD":"VIDEO.TIME","date":"$date","previewType":"front"}');
      if (timesBody == null) continue;
      for (final time in dvrTimeList(timesBody).take(8)) {
        final listBody = await _post(
          '{"date":"$date","index":0,"num":40,"previewType":"front","sort":"des","time":"$time","METHOD":"VIDEO.INFO.LIST"}',
        );
        if (listBody == null) continue;
        clips.addAll(dvrClipList(listBody));
        if (clips.length >= 40) return clips;
      }
    }
    return clips;
  }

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

String _abs(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  if (value.startsWith('http://') || value.startsWith('https://')) return value;
  final base = 'http://${NConnectZontesConstants.dvrHost}:${NConnectZontesConstants.dvrPort}';
  if (value.startsWith('/')) return '$base$value';
  return '$base/$value';
}
