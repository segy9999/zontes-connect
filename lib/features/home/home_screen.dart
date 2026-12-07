import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/map_wifi_client.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/about/about_screen.dart';
import 'package:zontes_connect/features/bike_control/bike_control_screen.dart';
import 'package:zontes_connect/features/gauges/gauge_screen.dart';
import 'package:zontes_connect/features/map_wifi/map_wifi_screen.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _store = CredentialsStore();
  final _map = StubMapWifiClient();
  final _bike = StubBikeControlClient();
  var _hasWifi = false;
  GaugeSkin? _gauge;
  String? _gaugePhoto;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final wifi = await _store.loadWifi();
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('zc_gauge_skin');
    if (!mounted) return;
    setState(() {
      _hasWifi = wifi != null;
      _gauge = GaugeSkin.values.where((skin) => skin.name == name).firstOrNull;
      _gaugePhoto = prefs.getString('zc_gauge_photo');
    });
  }

  void _open(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A1014), ZcColors.bg],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _Hero(
                wifiReady: _hasWifi,
                onConnect: () => _open(RideConnectScreen(store: _store)),
                onLang: () => lang.toggle(),
                onAbout: () => _open(const AboutScreen()),
              ),
              const SizedBox(height: 22),
              _SectionTitle(lang.t('gauges')),
              const SizedBox(height: 10),
              _SkinRow(
                selected: _gauge,
                photoPath: _gaugePhoto,
                onOpen: (skin) async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => GaugeScreen(initial: skin)),
                  );
                  await _load();
                },
              ),
              const SizedBox(height: 22),
              _SectionTitle(lang.t('controls')),
              const SizedBox(height: 10),
              _ControlGrid(onOpen: () => _open(BikeControlScreen(client: _bike, store: _store))),
              const SizedBox(height: 22),
              _SectionTitle(lang.t('ride')),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.78,
                children: [
                  ZcPhotoCard(
                    asset: ZcPhotos.qr,
                    title: lang.t('dashLink'),
                    subtitle: lang.t('scanMapQr'),
                    onTap: () => _open(RideConnectScreen(store: _store)),
                  ),
                  ZcPhotoCard(
                    asset: ZcPhotos.map,
                    title: lang.t('mapQr'),
                    subtitle: _hasWifi ? lang.t('savedNet') : lang.t('scanOnce'),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => MapWifiScreen(store: _store, client: _map)),
                      );
                      await _load();
                    },
                  ),
                  ZcPhotoCard(
                    asset: ZcPhotos.lock,
                    title: lang.t('bikeLock'),
                    subtitle: lang.t('lockSub'),
                    onTap: () => _open(BikeControlScreen(client: _bike, store: _store)),
                  ),
                  ZcPhotoCard(
                    asset: ZcPhotos.gauge,
                    title: lang.t('gaugeLook'),
                    subtitle: lang.t('gaugeSub'),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GaugeScreen()));
                      await _load();
                    },
                  ),
                  ZcPhotoCard(
                    asset: ZcPhotos.phone,
                    title: lang.t('carplay'),
                    subtitle: lang.t('dashWifi'),
                    onTap: () => _open(_InfoScreen(asset: ZcPhotos.phone, title: lang.t('carplay'), body: lang.t('carplayBody'))),
                  ),
                  ZcPhotoCard(
                    asset: ZcPhotos.camera,
                    title: lang.t('dvr'),
                    subtitle: lang.t('dvrSub'),
                    onTap: () => _open(_InfoScreen(asset: ZcPhotos.camera, title: lang.t('dvr'), body: lang.t('dvrBody'))),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.wifiReady,
    required this.onConnect,
    required this.onLang,
    required this.onAbout,
  });

  final bool wifiReady;
  final VoidCallback onConnect;
  final VoidCallback onLang;
  final VoidCallback onAbout;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        height: 300,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(ZcPhotos.scooter, fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Color(0xF0090B0E)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(lang.t('brand'), style: const TextStyle(color: Colors.white, letterSpacing: 3, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      _MiniButton(label: lang.t('lang'), onTap: onLang),
                      const SizedBox(width: 8),
                      _MiniButton(label: 'neuro', onTap: onAbout),
                    ],
                  ),
                  const Spacer(),
                  const Text('E368', style: TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.w900, height: 0.9)),
                  const SizedBox(height: 6),
                  Text(wifiReady ? lang.t('wifiSaved') : lang.t('needQr'), style: const TextStyle(color: Color(0xFFE7E9EE))),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: onConnect,
                    style: FilledButton.styleFrom(backgroundColor: ZcColors.red, foregroundColor: Colors.white),
                    child: Text(lang.t('connectDash')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xCC090B0E),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(color: ZcColors.sub, fontWeight: FontWeight.w700, fontSize: 13));
  }
}

class _SkinRow extends StatelessWidget {
  const _SkinRow({required this.selected, required this.photoPath, required this.onOpen});

  final GaugeSkin? selected;
  final String? photoPath;
  final ValueChanged<GaugeSkin> onOpen;

  @override
  Widget build(BuildContext context) {
    const names = {
      GaugeSkin.vice: 'Vice',
      GaugeSkin.spy: 'Berlint',
      GaugeSkin.sport: 'Carbon',
      GaugeSkin.photo: 'Photo',
    };
    return SizedBox(
      height: 132,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final skin in GaugeSkin.values)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: SizedBox(
                width: 168,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onOpen(skin),
                    borderRadius: BorderRadius.circular(16),
                    child: Ink(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: selected == skin ? ZcColors.gold : ZcColors.line, width: selected == skin ? 2 : 1),
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                              child: GaugePicture(skin: skin, photoPath: skin == GaugeSkin.photo ? photoPath : null),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(names[skin]!, style: const TextStyle(color: ZcColors.text, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ControlGrid extends StatelessWidget {
  const _ControlGrid({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final items = [
      (ZcPhotos.powerOn, lang.t('powerOn')),
      (ZcPhotos.powerOff, lang.t('powerOff')),
      (ZcPhotos.trunk, lang.t('trunk')),
      (ZcPhotos.fuel, lang.t('tank')),
    ];
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.72,
      children: [
        for (final item in items)
          Material(
            color: ZcColors.card,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onOpen,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: Image.asset(item.$1, fit: BoxFit.cover)),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(item.$2, textAlign: TextAlign.center, style: const TextStyle(color: ZcColors.text, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _InfoScreen extends StatelessWidget {
  const _InfoScreen({required this.asset, required this.title, required this.body});

  final String asset;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ZcPhotoBanner(asset: asset, title: title, subtitle: body),
        ],
      ),
    );
  }
}
