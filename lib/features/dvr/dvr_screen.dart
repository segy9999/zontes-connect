import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';
import 'package:zontes_connect/core/platform/dash_lan.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

class DvrScreen extends StatefulWidget {
  const DvrScreen({super.key});

  @override
  State<DvrScreen> createState() => _DvrScreenState();
}

class _DvrScreenState extends State<DvrScreen> {
  final _dvr = DashDvr();
  var _camera = 'front';
  var _photosMode = false;
  var _busy = false;
  String? _error;
  String? _where;
  String? _saving;
  List<String> _dates = const [];
  List<String> _times = const [];
  List<DashClip> _clips = const [];
  String? _date;
  String? _time;

  @override
  void initState() {
    super.initState();
    unawaited(_probeLan());
  }

  Future<void> _probeLan() async {
    final hosts = await dashDvrHostCandidates();
    if (!mounted || hosts.isEmpty) return;
    setState(() => _where = hosts.take(3).join(' · '));
  }

  Future<void> _wake() async {
    try {
      await zontesBike.connect();
    } catch (_) {}
  }

  Future<void> _loadPhotos() async {
    setState(() {
      _busy = true;
      _error = null;
      _where = null;
      _photosMode = true;
      _times = const [];
      _clips = const [];
      _time = null;
    });
    await _wake();
    try {
      final clips = await _dvr.pictures();
      final days = clips.map((clip) => clipDay(clip.name)).whereType<String>().toSet().toList();
      if (!mounted) return;
      setState(() {
        _clips = clips;
        _dates = days;
        _busy = false;
        if (clips.isEmpty) _error = 'dvrEmpty';
      });
    } on DashDvrException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.code;
        _where = error.detail;
      });
    }
  }

  Future<void> _datesFor(String camera) async {
    setState(() {
      _photosMode = false;
      _busy = true;
      _error = null;
      _where = null;
      _camera = camera;
      _dates = const [];
      _times = const [];
      _clips = const [];
      _date = null;
      _time = null;
    });
    await _wake();
    try {
      final dates = await _dvr.dates(camera);
      if (!mounted) return;
      setState(() {
        _dates = dates;
        _busy = false;
        if (dates.isEmpty) _error = 'dvrEmpty';
      });
    } on DashDvrException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.code;
        _where = error.detail;
      });
    }
  }

  Future<void> _pickDate(String date) async {
    setState(() {
      _busy = true;
      _date = date;
      _time = null;
      _times = const [];
      _clips = const [];
      _error = null;
      _where = null;
    });
    try {
      final times = await _dvr.times(_camera, date);
      if (!mounted) return;
      setState(() {
        _times = times;
        _busy = false;
        if (times.isEmpty) _error = 'dvrEmpty';
      });
    } on DashDvrException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.code;
        _where = error.detail;
      });
    }
  }

  Future<void> _pickTime(String time) async {
    final date = _date;
    if (date == null) return;
    setState(() {
      _busy = true;
      _time = time;
      _clips = const [];
      _error = null;
      _where = null;
    });
    try {
      final clips = await _dvr.clips(_camera, date, time);
      if (!mounted) return;
      setState(() {
        _clips = clips;
        _busy = false;
        if (clips.isEmpty) _error = 'dvrEmpty';
      });
    } on DashDvrException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.code;
        _where = error.detail;
      });
    }
  }

  Future<void> _save(DashClip clip) async {
    final lang = ZcLang.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = clip.playUrl);
    try {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/DVR');
      await folder.create(recursive: true);
      final safe = clip.name.replaceAll(RegExp(r'[^0-9A-Za-z_.-]'), '_');
      final file = File('${folder.path}/${_camera}_${_date ?? ''}_$safe');
      final client = HttpClient();
      try {
        final request = await client.getUrl(Uri.parse(clip.playUrl));
        final response = await request.close();
        if (response.statusCode != 200) throw DashDvrException('dvrOffline');
        final sink = file.openWrite();
        await response.pipe(sink);
        await sink.close();
      } finally {
        client.close(force: true);
      }
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(lang.t('dvrSaved'))));
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(lang.t('dvrOffline'))));
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('dvrTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(lang.t('dvrBody'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _cam(lang.t('dvrFront'), 'front')),
              const SizedBox(width: 8),
              Expanded(child: _cam(lang.t('dvrRear'), 'rear')),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _datesFor(_camera),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _photosMode ? Colors.white : Colors.black,
                    backgroundColor: _photosMode ? Colors.transparent : ZcColors.cyan,
                    side: BorderSide(color: _photosMode ? ZcColors.line : ZcColors.cyan),
                  ),
                  child: Text(lang.t('dvrVideos')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : _loadPhotos,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _photosMode ? Colors.black : Colors.white,
                    backgroundColor: _photosMode ? ZcColors.gold : Colors.transparent,
                    side: BorderSide(color: _photosMode ? ZcColors.gold : ZcColors.line),
                  ),
                  child: Text(lang.t('dvrPhotos')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => _photosMode ? _loadPhotos() : _datesFor(_camera),
            icon: const Icon(Icons.video_library_outlined),
            label: Text(_busy ? lang.t('dvrWake') : lang.t('dvrLoad')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(lang.t(_error!), style: const TextStyle(color: ZcColors.gold)),
            if (_where != null) Text(_where!, style: const TextStyle(color: ZcColors.sub)),
          ],
          if (_dates.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(lang.t('dvrPickDate'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final date in _dates)
                  ChoiceChip(
                    label: Text(date),
                    selected: _date == date,
                    onSelected: (_) => _photosMode ? setState(() => _date = date) : _pickDate(date),
                  ),
              ],
            ),
          ],
          if (_times.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(lang.t('dvrPickTime'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final time in _times)
                  ChoiceChip(
                    label: Text(time),
                    selected: _time == time,
                    onSelected: (_) => _pickTime(time),
                  ),
              ],
            ),
          ],
          for (final clip in (_photosMode && _date != null) ? _clips.where((clip) => clipDay(clip.name) == _date) : _clips)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_circle_fill_rounded, color: ZcColors.cyan),
              title: Text(clip.name, style: const TextStyle(color: Colors.white)),
              subtitle: Text(_saving == clip.playUrl ? lang.t('dvrSaving') : lang.t('dvrSave'), style: const TextStyle(color: ZcColors.sub)),
              onTap: () => launchUrl(Uri.parse(clip.playUrl), mode: LaunchMode.externalApplication),
              trailing: IconButton(
                onPressed: _saving == null ? () => _save(clip) : null,
                icon: const Icon(Icons.download_rounded, color: ZcColors.gold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cam(String label, String value) {
    final selected = _camera == value;
    return OutlinedButton(
      onPressed: _busy ? null : () => _datesFor(value),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? Colors.black : Colors.white,
        backgroundColor: selected ? ZcColors.cyan : Colors.transparent,
        side: BorderSide(color: selected ? ZcColors.cyan : ZcColors.line),
      ),
      child: Text(label),
    );
  }
}
