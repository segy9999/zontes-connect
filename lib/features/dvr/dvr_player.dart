import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/platform/dash_lan.dart';
import 'package:zontes_connect/core/protocol/dash_dvr.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

bool dashClipIsImage(DashClip clip) {
  final value = '${clip.playUrl} ${clip.name}'.toLowerCase();
  return value.contains('.jpg') || value.contains('.jpeg') || value.contains('.png') || value.contains('.webp');
}

/// تشغيل المقطع جوه التطبيق بعد تنزيله من واي فاي الشاشة فقط.
class DvrPlayerPage extends StatefulWidget {
  const DvrPlayerPage({super.key, required this.clip});

  final DashClip clip;

  @override
  State<DvrPlayerPage> createState() => _DvrPlayerPageState();
}

class _DvrPlayerPageState extends State<DvrPlayerPage> {
  VideoPlayerController? _video;
  File? _image;
  String? _error;
  var _busy = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final dir = await getTemporaryDirectory();
      final safe = widget.clip.name.replaceAll(RegExp(r'[^0-9A-Za-z_.-]'), '_');
      final dest = File('${dir.path}/play_$safe');
      final ok = await downloadDashFile(widget.clip.playUrl, dest.path);
      if (!ok) throw DashDvrException('dvrOffline');
      if (!mounted) return;
      if (dashClipIsImage(widget.clip)) {
        setState(() {
          _image = dest;
          _busy = false;
        });
        return;
      }
      final controller = VideoPlayerController.file(dest);
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _video = controller;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'dvrOffline';
      });
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final video = _video;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.clip.name)),
      body: Center(
        child: _busy
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: ZcColors.cyan),
                  const SizedBox(height: 12),
                  Text(lang.t('dvrPlaying'), style: const TextStyle(color: Colors.white)),
                ],
              )
            : _error != null
                ? Text(lang.t(_error!), style: const TextStyle(color: ZcColors.gold))
                : _image != null
                    ? InteractiveViewer(child: Image.file(_image!, fit: BoxFit.contain))
                    : video != null && video.value.isInitialized
                        ? GestureDetector(
                            onTap: () {
                              video.value.isPlaying ? video.pause() : video.play();
                              setState(() {});
                            },
                            child: AspectRatio(
                              aspectRatio: video.value.aspectRatio == 0 ? 16 / 9 : video.value.aspectRatio,
                              child: VideoPlayer(video),
                            ),
                          )
                        : Text(lang.t('dvrOffline'), style: const TextStyle(color: ZcColors.gold)),
      ),
    );
  }
}
