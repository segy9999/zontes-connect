import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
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
          hint: 'على السكوتر: SET ثم Setting ثم Information، وامسح الـ QR اللي هناك.',
        ),
      ),
    );
    if (raw == null || !mounted) return;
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
    await widget.client.pairFromQrPayload(
      qr,
      pin6: NConnectZontesConstants.knownBluetoothPin,
    );
    await action();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final linked = _qr != null;
    final actions = [
      (ZcPhotos.powerOn, lang.t('powerOn'), () => _send(widget.client.unlock, lang.t('sentOn'))),
      (ZcPhotos.powerOff, lang.t('powerOff'), () => _send(widget.client.lock, lang.t('sentOff'))),
      (ZcPhotos.trunk, lang.t('trunk'), () => _send(widget.client.openTrunk, lang.t('sentTrunk'))),
      (ZcPhotos.fuel, lang.t('tank'), () => _send(widget.client.openFuelCap, lang.t('sentTank'))),
    ];
    return Scaffold(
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
            childAspectRatio: 0.92,
            children: [
              for (final action in actions)
                Material(
                  color: const Color(0xFF14161A),
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: action.$3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: Image.asset(action.$1, fit: BoxFit.cover)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                          child: Text(action.$2, style: const TextStyle(color: ZcColors.text, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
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
