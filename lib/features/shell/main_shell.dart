import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/map_wifi_client.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/about/about_screen.dart';
import 'package:zontes_connect/features/bike_control/bike_control_screen.dart';
import 'package:zontes_connect/features/history/history_screen.dart';
import 'package:zontes_connect/features/home/home_screen.dart';
import 'package:zontes_connect/features/map_wifi/map_wifi_screen.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';
import 'package:zontes_connect/features/settings/settings_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _remote = ScooterRemote();
  var _tab = 0;

  @override
  void initState() {
    super.initState();
    _remote.load();
  }

  @override
  void dispose() {
    _remote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return RemoteScope(
      remote: _remote,
      child: Scaffold(
        backgroundColor: ZcColors.bg,
        drawer: const _AppDrawer(),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: const [
                    HomeScreen(),
                    HistoryScreen(),
                    SettingsScreen(),
                    AboutScreen(),
                  ],
                ),
              ),
              _Nav(
                index: _tab,
                labels: [lang.t('navHome'), lang.t('navHistory'), lang.t('navSettings'), lang.t('navAbout')],
                icons: const [Icons.home_rounded, Icons.history_rounded, Icons.settings_rounded, Icons.info_outline_rounded],
                onTap: (index) => setState(() => _tab = index),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav({required this.index, required this.labels, required this.icons, required this.onTap});

  final int index;
  final List<String> labels;
  final List<IconData> icons;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFF070E1C),
        border: Border(top: BorderSide(color: Color(0xFF16304F))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icons[i], color: i == index ? ZcColors.blue : ZcColors.sub, size: 22),
                        const SizedBox(height: 2),
                        Text(
                          labels[i],
                          style: TextStyle(
                            color: i == index ? ZcColors.blue : ZcColors.sub,
                            fontSize: 11,
                            fontWeight: i == index ? FontWeight.w800 : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 3,
                          width: i == index ? 22 : 0,
                          decoration: BoxDecoration(color: ZcColors.blue, borderRadius: BorderRadius.circular(3)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer();

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return Drawer(
      backgroundColor: ZcColors.card2,
      child: SafeArea(
        child: ListView(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('E368', style: TextStyle(color: ZcColors.cyan, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2)),
            ),
            ListTile(
              leading: const Icon(Icons.wifi_rounded, color: ZcColors.cyan),
              title: Text(lang.t('menuConnect'), style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => RideConnectScreen(store: CredentialsStore())));
              },
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner_rounded, color: ZcColors.cyan),
              title: Text(lang.t('menuMap'), style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => MapWifiScreen(store: CredentialsStore(), client: StubMapWifiClient())),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline_rounded, color: ZcColors.cyan),
              title: Text(lang.t('menuBike'), style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => BikeControlScreen(client: StubBikeControlClient(), store: CredentialsStore())),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.language_rounded, color: ZcColors.cyan),
              title: Text(lang.t('language'), style: const TextStyle(color: Colors.white)),
              subtitle: Text(lang.t('lang'), style: const TextStyle(color: ZcColors.sub)),
              onTap: () {
                lang.toggle();
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}
