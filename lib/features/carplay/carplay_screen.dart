import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';

class CarPlayScreen extends StatelessWidget {
  const CarPlayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final password = NConnectZontesConstants.knownDashWifiPassword;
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
              ],
            ),
          ),
          const SizedBox(height: 14),
          ListTile(
            tileColor: ZcColors.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.wifi_password_rounded, color: ZcColors.cyan),
            title: Text(lang.t('dashWifi'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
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
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => RideConnectScreen(store: CredentialsStore())),
            ),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(lang.t('connectDash')),
          ),
        ],
      ),
    );
  }
}
