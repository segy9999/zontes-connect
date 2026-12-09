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
  String? _detail;
  var _busy = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final dir = await getTemporaryDirectory();
      final image = dashClipIsImage(widget.clip);
      final name = dvrLocalName(widget.clip.name, widget.clip.playUrl, image: image);
      final dest = File('${dir.path}/$name');
      final fetched = await fetchDashFile(widget.clip.playUrl, dest.path);
      if (!fetched.ok) {
        throw DashDvrException(fetched.offline ? 'dvrOffline' : 'dvrBadFile', detail: fetched.error);
      }
      final movie = File(fetched.path ?? dest.path);
      final length = await movie.length();
      if (!mounted) return;
      if (image) {
        setState(() {
          _image = movie;
          _busy = false;
        });
        return;
      }
      final controller = VideoPlayerController.file(movie);
      try {
        await controller.initialize();
      } catch (error) {
        await controller.dispose();
        throw DashDvrException('dvrBadFile', detail: '$error ($length bytes)');
      }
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
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'dvrOffline';
        _detail = error is DashDvrException ? error.detail : '$error';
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
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(lang.t(_error!), textAlign: TextAlign.center, style: const TextStyle(color: ZcColors.gold, height: 1.4)),
                        if (_detail != null && _detail!.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(_detail!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.35)),
                        ],
                      ],
                    ),
                  )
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
