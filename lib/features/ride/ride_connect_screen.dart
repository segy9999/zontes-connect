import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/core/qr/wifi_qr_parser.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/scan/qr_scan_screen.dart';

class RideConnectScreen extends StatefulWidget {
  const RideConnectScreen({super.key, required this.store});

  final CredentialsStore store;

  @override
  State<RideConnectScreen> createState() => _RideConnectScreenState();
}

class _RideConnectScreenState extends State<RideConnectScreen> {
  final _link = ZontesLinkSession();
  final _parser = WifiQrParser();
  LinkStep? _step;
  var _busy = false;
  String? _ssid;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final saved = await widget.store.loadWifi();
    if (!mounted || saved == null) return;
    setState(() => _ssid = saved.ssid);
  }

  @override
  void dispose() {
    _link.close();
    super.dispose();
  }

  Future<void> _connectSaved() async {
    final creds = await widget.store.loadWifi();
    if (creds == null) {
      await _scanAndConnect();
      return;
    }
    await _run(creds);
  }

  Future<void> _scanAndConnect() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScanScreen(
          title: 'QR شاشة E368',
          hint: 'امسح QR الخريطة على الشاشة الرئيسية. لو ظاهر كودان اختَر كود iOS.',
        ),
      ),
    );
    if (raw == null || !mounted) return;

    final creds = _parser.parse(raw);
    if (creds == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الـ QR ده مش بتاع واي فاي الشاشة. امسح كود الخريطة.')),
      );
      return;
    }

    await widget.store.saveWifi(creds);
    await _run(creds);
  }

  Future<void> _run(ZontesDashWifiCredentials creds) async {
    setState(() {
      _busy = true;
      _ssid = creds.ssid;
    });
    final sub = _link.steps.listen((step) {
      if (mounted) setState(() => _step = step);
    });
    try {
      await _link.connect(creds);
    } finally {
      await sub.cancel();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اتصال شاشة E368')),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.qr_code_scanner, color: ZcColors.red, size: 48),
            const SizedBox(height: 12),
            Text(
              _ssid == null
                  ? 'أول مرة بس: امسح QR الخريطة على الشاشة. بعد كده الاتصال يبقى مباشر من غير مسح.'
                  : 'الشبكة محفوظة: $_ssid. مش محتاج تمسح تاني.',
              style: const TextStyle(color: ZcColors.text, height: 1.45),
            ),
            if (_step?.message != null) ...[
              const SizedBox(height: 10),
              Text(_step!.message, style: const TextStyle(color: ZcColors.sub)),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy ? null : (_ssid == null ? _scanAndConnect : _connectSaved),
              icon: Icon(_ssid == null ? Icons.qr_code_2 : Icons.wifi_tethering),
              label: Text(
                _busy
                    ? 'جاري الاتصال…'
                    : _ssid == null
                        ? 'امسح QR أول مرة'
                        : 'اتصل',
              ),
            ),
            if (_ssid != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _scanAndConnect,
                child: const Text('مسح QR من جديد'),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                final creds = await widget.store.loadWifi();
                if (creds == null || !mounted) return;
                await Clipboard.setData(ClipboardData(text: creds.password));
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('باسورد الواي فاي اتاخد من الـ QR واتنسخ')),
                );
              },
              child: const Text('نسخ باسورد الواي فاي'),
            ),
          ],
        ),
      ),
    );
  }
}
