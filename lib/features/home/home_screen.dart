import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/map_wifi_client.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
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
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1A0C0E), ZcColors.bg, ZcColors.bg],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              const _TopBar(),
              const SizedBox(height: 18),
              _Hero(wifiReady: _hasWifi),
              const SizedBox(height: 18),
              const _SectionTitle('شكل العداد'),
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
              const SizedBox(height: 18),
              const _SectionTitle('التحكم السريع'),
              const SizedBox(height: 10),
              _QuickRow(
                onOpen: () => _open(BikeControlScreen(client: _bike, store: _store)),
              ),
              const SizedBox(height: 22),
              const _SectionTitle('الشاشة والرحلة'),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.15,
                children: [
                  _DashTile(
                    icon: Icons.wifi_tethering,
                    title: 'اتصال الشاشة',
                    subtitle: 'امسح QR الخريطة',
                    tint: ZcColors.red,
                    onTap: () => _open(RideConnectScreen(store: _store)),
                  ),
                  _DashTile(
                    icon: Icons.qr_code_2,
                    title: 'QR الخريطة',
                    subtitle: _hasWifi ? 'الشبكة محفوظة' : 'امسح مرة واحدة',
                    tint: ZcColors.gold,
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              MapWifiScreen(store: _store, client: _map),
                        ),
                      );
                      await _load();
                    },
                  ),
                  _DashTile(
                    icon: Icons.bluetooth_connected,
                    title: 'قفل الدراجة',
                    subtitle: 'فتح · قفل · شنطة · تانك',
                    tint: const Color(0xFF7EB6FF),
                    onTap: () => _open(BikeControlScreen(client: _bike, store: _store)),
                  ),
                  _DashTile(
                    icon: Icons.speed,
                    title: 'شكل العداد',
                    subtitle: 'لون السرعة وتقسيم الشاشة',
                    tint: const Color(0xFFC084FC),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const GaugeScreen()),
                      );
                      await _load();
                    },
                  ),
                  _DashTile(
                    icon: Icons.phone_iphone,
                    title: 'CarPlay',
                    subtitle: 'واي فاي الشاشة',
                    tint: const Color(0xFF5EEAD4),
                    onTap: () => _open(const _InfoScreen(
                      title: 'CarPlay',
                      icon: Icons.phone_iphone,
                      body:
                          'على E368 كار بلاي بيمشي على واي فاي الشاشة. الباسورد الثابت 12345678. ادخل الشبكة الأول وبعدين فعّل CarPlay.',
                    )),
                  ),
                  _DashTile(
                    icon: Icons.videocam_outlined,
                    title: 'كاميرا DVR',
                    subtitle: 'تسجيلات الشاشة',
                    tint: const Color(0xFFFB923C),
                    onTap: () => _open(const _InfoScreen(
                      title: 'كاميرا الرحلة',
                      icon: Icons.videocam_outlined,
                      body:
                          'بعد الاتصال بواي فاي E368 التسجيلات على 192.168.3.1 منفذ 7686. نفس شبكة الخريطة.',
                    )),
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

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Icon(Icons.two_wheeler, color: ZcColors.red, size: 28),
        SizedBox(width: 10),
        Text(
          'ZONTES',
          style: TextStyle(
            color: ZcColors.text,
            fontWeight: FontWeight.w800,
            letterSpacing: 2.4,
            fontSize: 16,
          ),
        ),
        Spacer(),
        _Chip(label: 'E368'),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: ZcColors.red.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: ZcColors.red.withValues(alpha: 0.7)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: ZcColors.red,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.wifiReady});

  final bool wifiReady;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF3A1216), Color(0xFF14181E)],
        ),
        border: Border.all(color: ZcColors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'E368',
                  style: TextStyle(
                    color: ZcColors.text,
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'سكوتر Zontes · شاشة TFT',
                  style: TextStyle(color: ZcColors.sub, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      wifiReady ? Icons.check_circle : Icons.wifi_off,
                      size: 16,
                      color: wifiReady ? ZcColors.ok : ZcColors.gold,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      wifiReady ? 'شبكة الشاشة محفوظة' : 'لسه محتاج QR الخريطة',
                      style: const TextStyle(color: ZcColors.text, fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ZcColors.red.withValues(alpha: 0.12),
              border: Border.all(color: ZcColors.red.withValues(alpha: 0.45)),
            ),
            child: const Icon(Icons.sports_motorsports, color: ZcColors.red, size: 36),
          ),
        ],
      ),
    );
  }
}

class _SkinRow extends StatelessWidget {
  const _SkinRow({required this.selected, required this.photoPath, required this.onOpen});

  final GaugeSkin? selected;
  final String? photoPath;
  final ValueChanged<GaugeSkin> onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 118,
      child: Row(
        children: [
          for (final skin in GaugeSkin.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onOpen(skin),
                    borderRadius: BorderRadius.circular(14),
                    child: Ink(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected == skin ? ZcColors.gold : ZcColors.line,
                          width: selected == skin ? 2 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: GaugePicture(
                          skin: skin,
                          photoPath: skin == GaugeSkin.photo ? photoPath : null,
                        ),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: ZcColors.sub,
        fontWeight: FontWeight.w700,
        fontSize: 13,
        letterSpacing: 0.4,
      ),
    );
  }
}

class _QuickRow extends StatelessWidget {
  const _QuickRow({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _QuickButton(icon: Icons.lock_open, label: 'فتح', onTap: onOpen),
        _QuickButton(icon: Icons.lock, label: 'قفل', onTap: onOpen),
        _QuickButton(icon: Icons.luggage, label: 'الشنطة', onTap: onOpen),
        _QuickButton(icon: Icons.local_gas_station, label: 'التانك', onTap: onOpen),
      ],
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: ZcColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ZcColors.line),
              ),
              child: Column(
                children: [
                  Icon(icon, color: ZcColors.gold, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(color: ZcColors.text, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashTile extends StatelessWidget {
  const _DashTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ZcColors.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ZcColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: tint, size: 22),
              ),
              const Spacer(),
              Text(
                title,
                style: const TextStyle(
                  color: ZcColors.text,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: ZcColors.sub, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoScreen extends StatelessWidget {
  const _InfoScreen({
    required this.title,
    required this.icon,
    required this.body,
  });

  final String title;
  final IconData icon;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: ZcColors.red, size: 42),
            const SizedBox(height: 16),
            Text(body, style: const TextStyle(color: ZcColors.text, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
