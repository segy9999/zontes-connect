import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/core/youtube_link.dart';
import 'package:zontes_connect/features/dashboard/gauge_faces.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class YoutubeSplitScreen extends StatefulWidget {
  const YoutubeSplitScreen({super.key});

  @override
  State<YoutubeSplitScreen> createState() => _YoutubeSplitScreenState();
}

class _YoutubeSplitScreenState extends State<YoutubeSplitScreen> {
  static const _key = 'zc_youtube';
  final _link = TextEditingController();
  WebViewController? _web;
  String? _id;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved == null || !mounted) return;
    _link.text = saved;
    _open(saved, quiet: true);
  }

  Future<void> _open(String raw, {bool quiet = false}) async {
    final lang = ZcLang.of(context);
    final id = youtubeId(raw);
    if (id == null) {
      if (!quiet) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('ytBad'))));
      }
      return;
    }
    final web = _web ??
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..setUserAgent(
            'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
          );
    await web.loadRequest(
      Uri.parse('https://www.youtube-nocookie.com/embed/$id?autoplay=1&playsinline=1&rel=0'),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, raw.trim());
    if (!mounted) return;
    setState(() {
      _web = web;
      _id = id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('ytTitle'))),
      body: ListenableBuilder(
        listenable: remote,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(lang.t('ytBody'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
              const SizedBox(height: 12),
              TextField(
                controller: _link,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(hintText: lang.t('ytHint')),
                onSubmitted: _open,
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _open(_link.text),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(lang.t('ytPlay')),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ColoredBox(
                    color: Colors.black,
                    child: Row(
                      children: [
                        Expanded(child: _video(lang)),
                        const VerticalDivider(width: 2, thickness: 2, color: Color(0xFF163A66)),
                        Expanded(
                          child: gaugeFace(
                            style: remote.dash,
                            compact: false,
                            battery: ScooterRemote.phoneBattery,
                            tyreFront: ScooterRemote.tyreFront,
                            tyreRear: ScooterRemote.tyreRear,
                            photoPath: remote.photoPath,
                            photoScale: remote.photoScale,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _video(ZcLang lang) {
    final web = _web;
    if (web == null || _id == null) {
      return ColoredBox(
        color: const Color(0xFF05070C),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(lang.t('ytEmpty'), textAlign: TextAlign.center, style: const TextStyle(color: ZcColors.sub)),
          ),
        ),
      );
    }
    return WebViewWidget(controller: web);
  }
}
