import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

class DvrScreen extends StatefulWidget {
  const DvrScreen({super.key});

  @override
  State<DvrScreen> createState() => _DvrScreenState();
}

class _DvrScreenState extends State<DvrScreen> {
  final _dvr = DashDvr();
  var _busy = false;
  String? _error;
  List<DashClip> _clips = const [];

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final clips = await _dvr.load();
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
      });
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
          FilledButton.icon(
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.video_library_outlined),
            label: Text(_busy ? lang.t('scanning') : lang.t('dvrLoad')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(lang.t(_error!), style: const TextStyle(color: ZcColors.gold)),
          ],
          const SizedBox(height: 8),
          for (final clip in _clips)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_circle_fill_rounded, color: ZcColors.cyan),
              title: Text(clip.name, style: const TextStyle(color: Colors.white)),
              onTap: () => launchUrl(Uri.parse(clip.playUrl), mode: LaunchMode.externalApplication),
            ),
        ],
      ),
    );
  }
}
