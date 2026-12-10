import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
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
  var _onDash = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _link.dispose();
    if (_onDash) clearCarPlayOnDash();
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
    final params = Platform.isIOS
        ? WebKitWebViewControllerCreationParams(
            allowsInlineMediaPlayback: true,
            mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
          )
        : const PlatformWebViewControllerCreationParams();
    final web = _web ??
        WebViewController.fromPlatformCreationParams(params)
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..setUserAgent(
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1',
          );
    await web.loadHtmlString(youtubeEmbedHtml(id), baseUrl: youtubeEmbedBase);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, raw.trim());
    if (!mounted) return;
    _onDash = true;
    showCarPlayOnDash('youtube', id);
    setState(() {
      _web = web;
      _id = id;
    });
  }

  Future<void> _openApp() async {
    final id = _id;
    if (id == null) return;
    final scheme = youtubeAppScheme(id);
    if (!await launchUrl(scheme, mode: LaunchMode.externalApplication)) {
      await launchUrl(youtubeAppUri(id), mode: LaunchMode.externalApplication);
    }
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
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _open(_link.text),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(lang.t('ytPlay')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _id == null ? null : () => unawaited(_openApp()),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: Text(lang.t('ytOpen')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => unawaited(presentDashAirPlay()),
                icon: const Icon(Icons.airplay_rounded),
                label: Text(lang.t('ytAirPlay')),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: Colors.black, child: _video(lang))),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: gaugeFace(
                  style: remote.dash,
                  compact: true,
                  battery: ScooterRemote.phoneBattery,
                  tyreFront: ScooterRemote.tyreFront,
                  tyreRear: ScooterRemote.tyreRear,
                  photoPath: remote.photoPath,
                  photoScale: remote.photoScale,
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
