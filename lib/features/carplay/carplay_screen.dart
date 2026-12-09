import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';

class CarPlayScreen extends StatefulWidget {
  const CarPlayScreen({super.key});

  @override
  State<CarPlayScreen> createState() => _CarPlayScreenState();
}

class _CarPlayScreenState extends State<CarPlayScreen> {
  final _store = CredentialsStore();
  ZontesDashWifiCredentials? _creds;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await _store.loadWifi();
    if (!mounted) return;
    setState(() => _creds = saved);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final creds = _creds;
    final ssid = creds?.ssid ?? lang.t('needQr');
    final password = creds?.password ?? '12345678';
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('carplay'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(colors: [Color(0xFF0C2C58), Color(0xFF071426)]),
              border: Border.all(color: ZcColors.cyan.withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.phone_iphone_rounded, color: ZcColors.cyan, size: 36),
                const SizedBox(height: 12),
                Text(lang.t('carplay'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Text(lang.t('carplayBody'), style: const TextStyle(color: ZcColors.sub, height: 1.45)),
                const SizedBox(height: 8),
                Text(lang.t('carplayLimit'), style: const TextStyle(color: ZcColors.gold, height: 1.4)),
                const SizedBox(height: 10),
                Text(lang.t('dashWait'), style: const TextStyle(color: ZcColors.gold, height: 1.4)),
                const SizedBox(height: 6),
                Text(lang.t('dashData'), style: const TextStyle(color: Colors.white, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ListTile(
            tileColor: ZcColors.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.wifi_rounded, color: ZcColors.cyan),
            title: Text(ssid, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            subtitle: Text(password, style: const TextStyle(color: ZcColors.cyan, fontWeight: FontWeight.w800)),
            trailing: IconButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: password));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('copied'))));
              },
              icon: const Icon(Icons.copy_rounded, color: Colors.white),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => RideConnectScreen(store: _store)),
              );
              await _load();
            },
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(lang.t('connectDash')),
          ),
          if (Platform.isIOS && creds != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: openIosWifiSettings,
              icon: const Icon(Icons.settings_rounded),
              label: const Text('افتح واي فاي الآيفون'),
            ),
          ],
        ],
      ),
    );
  }
}
