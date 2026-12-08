import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/core/qr/wifi_qr_parser.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/scan/qr_scan_screen.dart';

Future<void> openIosWifiSettings() async {
  for (final raw in ['App-Prefs:WIFI', 'App-Prefs:root=WIFI', 'prefs:root=WIFI']) {
    final uri = Uri.parse(raw);
    if (await canLaunchUrl(uri) && await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  }
}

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
          hint: 'امسح كود الشاشة الرئيسية. ده كار بلاي والخريطة وشكل العداد. لو ظاهر كودان اختَر iOS.',
        ),
      ),
    );
    if (raw == null || !mounted) return;

    final creds = _parser.parse(raw);
    if (creds == null) {
      final lockCode = ZontesIdentity.parse(raw) != null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lockCode
                ? 'ده كود الفتح والقفل. كار بلاي من كود الشاشة الرئيسية اللي مكتوب عليه Zontes Smart APP.'
                : 'الكود ده مش فيه اسم شبكة الشاشة.',
          ),
        ),
      );
      return;
    }

    await widget.store.saveWifi(creds);
    await Clipboard.setData(ClipboardData(text: creds.password));
    if (!mounted) return;
    setState(() => _ssid = creds.ssid);
    if (Platform.isIOS) {
      await openIosWifiSettings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ادخل شبكة ${creds.ssid} من الواي فاي. الباسورد ${creds.password} واتسجل. كار بلاي بيبدأ من شاشة السكوتر بعد الاتصال.')),
      );
      return;
    }
    await _run(creds);
  }

  void _emitLocal(String message) {
    if (mounted) setState(() => _step = LinkStep(LinkPhase.waitingDash, message));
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
      if (Platform.isIOS) {
        _emitLocal('لو ظهر طلب تسجيل الشاشة، اضغط اسمح عشان الصورة تطلع على العداد.');
      }
      await _link.connect(creds);
    } finally {
      await sub.cancel();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(lang.t('rideTitle'))),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ZcPhotoBanner(
              asset: ZcPhotos.qr,
              title: lang.t('dashLink'),
              subtitle: _ssid == null ? lang.t('rideFirst') : '${lang.t('rideSaved')} $_ssid',
            ),
            const SizedBox(height: 12),
            if (_ssid != null) ...[
              const SizedBox(height: 10),
              Text(lang.t('carplayReady'), style: const TextStyle(color: ZcColors.gold, height: 1.35)),
            ],
            if (_step != null && _step!.message != 'carplayReady') ...[
              const SizedBox(height: 10),
              Text(_step!.message, style: const TextStyle(color: ZcColors.sub)),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy ? null : (_ssid == null ? _scanAndConnect : _connectSaved),
              icon: Icon(_ssid == null ? Icons.qr_code_2 : Icons.wifi_tethering),
              label: Text(
                _busy
                    ? lang.t('scanning')
                    : _ssid == null
                        ? lang.t('scanFirstBtn')
                        : lang.t('connect'),
              ),
            ),
            if (_ssid != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _scanAndConnect,
                child: Text(lang.t('rescan')),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final copied = lang.t('copied');
                final creds = await widget.store.loadWifi();
                if (creds == null || !mounted) return;
                await Clipboard.setData(ClipboardData(text: creds.password));
                if (!mounted) return;
                messenger.showSnackBar(SnackBar(content: Text(copied)));
              },
              child: Text(lang.t('copyPass')),
            ),
          ],
        ),
      ),
    );
  }
}
