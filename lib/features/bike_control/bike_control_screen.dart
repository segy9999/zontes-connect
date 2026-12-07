import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/scan/qr_scan_screen.dart';

/// أوامر القفل على بلوتوث، بعد مسح QR بتاع SET › Information.
class BikeControlScreen extends StatefulWidget {
  const BikeControlScreen({super.key, required this.client, required this.store});

  final BikeControlClient client;
  final CredentialsStore store;

  @override
  State<BikeControlScreen> createState() => _BikeControlScreenState();
}

class _BikeControlScreenState extends State<BikeControlScreen> {
  String? _qr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await widget.store.loadBikeQr();
    if (!mounted || saved == null) return;
    setState(() => _qr = saved);
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScanScreen(
          title: 'QR التحكم · E368',
          hint: 'SET ثم Setting ثم Information. ده كود فتح وقفل السكوتر على البلوتوث، مش كود الشاشة الرئيسية.',
        ),
      ),
    );
    if (raw == null || !mounted) return;
    if (ZontesIdentity.parse(raw) == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t('badQr'))));
      return;
    }
    await widget.store.saveBikeQr(raw);
    setState(() => _qr = raw);
  }

  Future<void> _send(Future<void> Function() action, String label) async {
    final qr = _qr;
    if (qr == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ZcLang.of(context).t('scanFirst'))),
      );
      return;
    }
    try {
      await widget.client.pairFromQrPayload(
        qr,
        pin6: NConnectZontesConstants.knownBluetoothPin,
      );
      await action();
    } on BikeCommandException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t(error.code))));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final linked = _qr != null;
    final actions = [
      (Icons.power_settings_new_rounded, ZcColors.cyan, lang.t('powerOn'), lang.t('powerOnSub'), () => _send(widget.client.unlock, lang.t('sentOn'))),
      (Icons.power_settings_new_rounded, ZcColors.red, lang.t('powerOff'), lang.t('powerOffSub'), () => _send(widget.client.lock, lang.t('sentOff'))),
      (Icons.local_gas_station_rounded, ZcColors.orange, lang.t('openTank'), lang.t('fuelTank'), () => _send(widget.client.openFuelCap, lang.t('sentTank'))),
      (Icons.inventory_2_outlined, ZcColors.purple, lang.t('openTrunk'), lang.t('storageBox'), () => _send(widget.client.openTrunk, lang.t('sentTrunk'))),
    ];
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('bikeTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(lang.t('bikeHint'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              for (final action in actions)
                _LockCard(
                  icon: action.$1,
                  color: action.$2,
                  title: action.$3,
                  subtitle: action.$4,
                  onTap: action.$5,
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 108,
            child: _LockCard(
              icon: Icons.campaign_rounded,
              color: ZcColors.gold,
              title: lang.t('findScooter'),
              subtitle: lang.t('findSub'),
              onTap: () => _send(widget.client.findInParkingLot, lang.t('sentFind')),
            ),
          ),
          const SizedBox(height: 14),
          Text(linked ? lang.t('qrReady') : lang.t('qrMissing'), style: TextStyle(color: linked ? ZcColors.ok : ZcColors.gold)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _scan, child: Text(linked ? lang.t('changeQr') : lang.t('scanControl'))),
        ],
      ),
    );
  }
}

class _LockCard extends StatelessWidget {
  const _LockCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color, color.withValues(alpha: 0.25)],
            ),
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 16)],
          ),
          child: Padding(
            padding: const EdgeInsets.all(1.6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF071426),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: 36, shadows: [Shadow(color: color, blurRadius: 16)]),
                  const SizedBox(height: 10),
                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(color: ZcColors.sub, fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
