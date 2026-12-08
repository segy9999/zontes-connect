import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  String? _ssid;

  @override
  void initState() {
    super.initState();
    CredentialsStore().loadWifi().then((creds) {
      if (mounted) setState(() => _ssid = creds?.ssid);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(lang.t('statusTitle'))),
      body: ListenableBuilder(
        listenable: remote,
        builder: (context, _) {
          final seen = remote.lastSeen;
          final lock = remote.lastLock;
          final bt = remote.canStart
              ? lang.t('statusBtOn')
              : remote.link == LinkState.connecting
                  ? lang.t('statusBtSearch')
                  : lang.t('statusBtOff');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(lang.t('statusSub'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
              const SizedBox(height: 14),
              _Row(label: lang.t('statusBt'), value: bt),
              _Row(label: lang.t('statusWifi'), value: _ssid ?? lang.t('statusWifiOff')),
              _Row(label: lang.t('statusLock'), value: lock == null ? lang.t('statusLockNone') : _ago(lang, lock)),
              _Row(label: lang.t('battery'), value: '${ScooterRemote.phoneBattery}%'),
              _Row(label: lang.t('statusSeen'), value: seen == null ? lang.t('statusSeenNone') : _ago(lang, seen.at)),
              if (seen != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${seen.latitude},${seen.longitude}&travelmode=walking'),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.directions_walk_rounded),
                  label: Text(lang.t('parkWalk')),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _ago(ZcLang lang, DateTime at) {
    final minutes = DateTime.now().difference(at).inMinutes;
    if (minutes < 1) return lang.t('parkNow');
    if (minutes < 60) return '${lang.t('parkMins')} $minutes ${lang.t('parkMinUnit')}';
    return '${lang.t('parkMins')} ${minutes ~/ 60} ${lang.t('parkHours')}';
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1730),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1B4E86)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: ZcColors.sub))),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
        ],
      ),
    );
  }
}
