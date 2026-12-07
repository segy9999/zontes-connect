import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/shell/main_shell.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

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
    _remote.load();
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
            home: const MainShell(),
          ),
        );
      },
    );
  }
}
