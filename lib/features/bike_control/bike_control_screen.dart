import 'package:flutter/material.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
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
        const SnackBar(content: Text('امسح QR التحكم الأول')),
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
    final linked = _qr != null;
    return Scaffold(
      appBar: AppBar(title: const Text('قفل E368')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'امسح QR التحكم مرة واحدة. المرات الجاية الأوامر تتبعت على طول، والرقم السري محفوظ.',
            style: TextStyle(color: ZcColors.sub, height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(linked ? 'تغيير الـ QR' : 'امسح QR التحكم مرة واحدة'),
          ),
          const SizedBox(height: 10),
          Text(
            linked ? 'الـ QR اتمسح. تقدر تبعت الأمر.' : 'لسه مفيش QR.',
            style: TextStyle(color: linked ? ZcColors.ok : ZcColors.gold),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => _send(widget.client.unlock, 'طلب فتح السكوتر'),
                child: const Text('فتح'),
              ),
              FilledButton(
                onPressed: () => _send(widget.client.lock, 'طلب قفل السكوتر'),
                child: const Text('قفل'),
              ),
              OutlinedButton(
                onPressed: () => _send(widget.client.openTrunk, 'طلب فتح الشنطة'),
                child: const Text('الشنطة'),
              ),
              OutlinedButton(
                onPressed: () => _send(widget.client.openFuelCap, 'طلب فتح التانك'),
                child: const Text('التانك'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
