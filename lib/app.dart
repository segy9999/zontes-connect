import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/maps/shared_maps.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/features/shell/main_shell.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class _BootSplash extends StatefulWidget {
  const _BootSplash({required this.child});

  final Widget child;

  @override
  State<_BootSplash> createState() => _BootSplashState();
}

class _BootSplashState extends State<_BootSplash> {
  var _on = true;
  var _gone = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _on = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_gone)
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _on ? 1 : 0,
              duration: const Duration(milliseconds: 420),
              onEnd: () {
                if (!_on && mounted) setState(() => _gone = true);
              },
              child: const ColoredBox(
                color: Color(0xFF020814),
                child: SizedBox.expand(child: Image(image: AssetImage(ZcPhotos.splash), fit: BoxFit.cover)),
              ),
            ),
          ),
      ],
    );
  }
}

class ZontesConnectApp extends StatefulWidget {
  const ZontesConnectApp({super.key});

  @override
  State<ZontesConnectApp> createState() => _ZontesConnectAppState();
}

class _ZontesConnectAppState extends State<ZontesConnectApp> {
  final _lang = ZcLang();
  final _remote = ScooterRemote();

  @override
  void initState() {
    super.initState();
    _lang.load();
    unawaited(startSavedDashLink());
    unawaited(listenSharedGoogleMaps());
    _remote.load().whenComplete(_remote.watchNearby);
  }

  @override
  void dispose() {
    _lang.dispose();
    _remote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _lang,
      builder: (context, _) {
        return ZcScope(
          lang: _lang,
          child: MaterialApp(
            title: 'Zontes E368',
            debugShowCheckedModeBanner: false,
            locale: _lang.locale,
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: zcTheme(),
            builder: (context, child) {
              return RemoteScope(
                remote: _remote,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: SystemUiOverlayStyle.light,
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            home: const _BootSplash(child: MainShell()),
          ),
        );
      },
    );
  }
}
