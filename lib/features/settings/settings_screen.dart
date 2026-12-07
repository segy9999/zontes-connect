import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/map_wifi_client.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/bike_control/bike_control_screen.dart';
import 'package:zontes_connect/features/dashboard/dashboard_screen.dart';
import 'package:zontes_connect/features/gauges/gauge_screen.dart';
import 'package:zontes_connect/features/map_wifi/map_wifi_screen.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return ListenableBuilder(
      listenable: remote,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(lang.t('navSettings'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            _Tile(
              icon: Icons.language_rounded,
              title: lang.t('language'),
              subtitle: lang.t('lang'),
              onTap: lang.toggle,
            ),
            const SizedBox(height: 14),
            Text(lang.t('linkSection'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(lang.t('simHint'), style: const TextStyle(color: ZcColors.sub, fontSize: 12, height: 1.4)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final state in LinkState.values)
                  ChoiceChip(
                    label: Text(_linkLabel(lang, state)),
                    selected: remote.link == state,
                    onSelected: (_) => remote.setLink(state),
                    selectedColor: ZcColors.blue,
                    labelStyle: TextStyle(color: remote.link == state ? Colors.white : ZcColors.sub),
                    backgroundColor: ZcColors.card,
                    side: const BorderSide(color: ZcColors.line),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _Tile(
              icon: Icons.wifi_rounded,
              title: lang.t('menuConnect'),
              subtitle: lang.t('dashWifi'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RideConnectScreen(store: CredentialsStore()))),
            ),
            _Tile(
              icon: Icons.qr_code_scanner_rounded,
              title: lang.t('menuMap'),
              subtitle: lang.t('scanOnce'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => MapWifiScreen(store: CredentialsStore(), client: StubMapWifiClient())),
              ),
            ),
            _Tile(
              icon: Icons.lock_outline_rounded,
              title: lang.t('menuBike'),
              subtitle: lang.t('lockSub'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => BikeControlScreen(client: StubBikeControlClient(), store: CredentialsStore())),
              ),
            ),
            _Tile(
              icon: Icons.speed_rounded,
              title: lang.t('dashPage'),
              subtitle: lang.t('dashSub'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DashboardScreen())),
            ),
            _Tile(
              icon: Icons.dashboard_customize_outlined,
              title: lang.t('clusterThemes'),
              subtitle: lang.t('gaugeSub'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GaugeScreen())),
            ),
          ],
        );
      },
    );
  }

  String _linkLabel(ZcLang lang, LinkState state) {
    return switch (state) {
      LinkState.connected => lang.t('connected'),
      LinkState.connecting => lang.t('connecting'),
      LinkState.disconnected => lang.t('disconnected'),
      LinkState.error => lang.t('linkError'),
    };
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: ZcColors.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ZcColors.line),
            ),
            child: Row(
              children: [
                Icon(icon, color: ZcColors.cyan),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      Text(subtitle, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: ZcColors.sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
