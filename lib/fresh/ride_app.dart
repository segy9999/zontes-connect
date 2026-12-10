import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/ble_bike_client.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/core/qr/wifi_qr_parser.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/bike_control/bike_control_screen.dart';
import 'package:zontes_connect/features/dvr/dvr_screen.dart';
import 'package:zontes_connect/features/gauges/gauge_screen.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';
import 'package:zontes_connect/features/scan/qr_scan_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

/// تطبيق الرحلة لـ Zontes فقط. الشاشة بتعرض اللي الموبايل بيرسمه بعد الاتصال.
class RideApp extends StatefulWidget {
  const RideApp({super.key});

  @override
  State<RideApp> createState() => _RideAppState();
}

class _RideAppState extends State<RideApp> {
  final _lang = ZcLang();
  final _remote = ScooterRemote();
  final _store = CredentialsStore();

  @override
  void initState() {
    super.initState();
    _lang.load();
    unawaited(startSavedDashLink());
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
          child: RemoteScope(
            remote: _remote,
            child: MaterialApp(
              title: 'Zontes Connect',
              debugShowCheckedModeBanner: false,
              locale: _lang.locale,
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: ThemeData(
                brightness: Brightness.dark,
                scaffoldBackgroundColor: ZcColors.bg,
                colorScheme: const ColorScheme.dark(primary: ZcColors.cyan, surface: ZcColors.bg),
              ),
              home: RideHome(store: _store),
            ),
          ),
        );
      },
    );
  }
}

class RideHome extends StatefulWidget {
  const RideHome({super.key, required this.store});

  final CredentialsStore store;

  @override
  State<RideHome> createState() => _RideHomeState();
}

class _RideHomeState extends State<RideHome> {
  final _parser = WifiQrParser();
  StreamSubscription<LinkStep>? _steps;
  LinkStep? _step;
  var _tab = 0;

  @override
  void initState() {
    super.initState();
    _step = zontesLink.lastStep;
    _steps = zontesLink.steps.listen((step) {
      if (mounted) setState(() => _step = step);
    });
  }

  @override
  void dispose() {
    _steps?.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScanScreen(title: 'QR الشاشة', hint: 'امسح QR الخريطة على العداد')),
    );
    if (raw == null || !mounted) return;
    final creds = _parser.parse(raw);
    if (creds == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الرمز ده مش شبكة الشاشة')));
      return;
    }
    await widget.store.saveWifi(creds);
    await zontesLink.connect(creds);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _RidePage(step: _step, onScan: _scan, onOpenMap: () => _open(RideConnectScreen(store: widget.store))),
      const GaugeScreen(),
      BikeControlScreen(client: zontesBike, store: widget.store),
      const DvrScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wifi_rounded), label: 'الرحلة'),
          NavigationDestination(icon: Icon(Icons.speed_rounded), label: 'العداد'),
          NavigationDestination(icon: Icon(Icons.lock_rounded), label: 'القفل'),
          NavigationDestination(icon: Icon(Icons.videocam_rounded), label: 'الكاميرا'),
        ],
      ),
    );
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}

class _RidePage extends StatelessWidget {
  const _RidePage({required this.step, required this.onScan, required this.onOpenMap});

  final LinkStep? step;
  final VoidCallback onScan;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    final linked = zontesLink.linked;
    final message = step?.message ?? 'امسح QR الخريطة على شاشة السكوتر، وبعدها الصورة تترسل للعداد.';
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Zontes', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(linked ? 'الشاشة متصلة' : 'الشاشة لسه مش متصلة', style: const TextStyle(color: ZcColors.sub)),
          const SizedBox(height: 16),
          Text(message, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: onScan, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('مسح QR الشاشة')),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: onOpenMap, icon: const Icon(Icons.map_rounded), label: const Text('الخريطة على الشاشة')),
        ],
      ),
    );
  }
}
