import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/dashboard/dashboard_screen.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';

/// واجهة CarPlay زي NConnect: معاينة على الموبايل، إعادة تفعيل، وإعادة ضبط الواي فاي.
class CarPlayScreen extends StatefulWidget {
  const CarPlayScreen({super.key});

  @override
  State<CarPlayScreen> createState() => _CarPlayScreenState();
}

class _CarPlayScreenState extends State<CarPlayScreen> {
  final _store = CredentialsStore();
  StreamSubscription<LinkStep>? _steps;
  ZontesDashWifiCredentials? _creds;
  LinkStep? _step;
  var _inUse = true;
  var _connectingSheet = false;

  @override
  void initState() {
    super.initState();
    _step = zontesLink.lastStep;
    _steps = zontesLink.steps.listen((step) {
      if (!mounted) return;
      setState(() => _step = step);
      if (step.phase == LinkPhase.scouting ||
          step.phase == LinkPhase.joiningWifi ||
          step.phase == LinkPhase.waitingDash ||
          step.phase == LinkPhase.waitingAck ||
          step.phase == LinkPhase.checkSsid) {
        _showConnecting();
      }
      if (step.phase == LinkPhase.linked || step.phase == LinkPhase.failed || step.phase == LinkPhase.idle) {
        _hideConnecting();
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _steps?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final saved = await _store.loadWifi();
    if (!mounted) return;
    setState(() => _creds = saved);
  }

  void _showConnecting() {
    if (_connectingSheet || !mounted) return;
    setState(() => _connectingSheet = true);
    showModalBottomSheet<void>(
      context: context,
      isDismissible: true,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (context) {
        final lang = ZcLang.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
                Text(lang.t('carplayConnecting'), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Text(lang.t('carplayPairHint'), textAlign: TextAlign.center, style: const TextStyle(color: ZcColors.sub, height: 1.4)),
                const SizedBox(height: 18),
                Container(
                  height: 120,
                  width: 180,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C2C2E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF48484A)),
                  ),
                  child: const Icon(Icons.directions_car_filled_rounded, color: Color(0xFF8E8E93), size: 54),
                ),
                const SizedBox(height: 18),
                const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      if (mounted) setState(() => _connectingSheet = false);
    });
  }

  void _hideConnecting() {
    if (!_connectingSheet || !mounted) return;
    Navigator.of(context, rootNavigator: false).pop();
  }

  Future<void> _reactivate() async {
    final lang = ZcLang.of(context);
    final creds = _creds ?? await _store.loadWifi();
    if (creds == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('needQr'))));
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RideConnectScreen(store: _store)));
      await _load();
      return;
    }
    setState(() => _creds = creds);
    _showConnecting();
    if (zontesLink.linked) await zontesLink.close();
    await zontesLink.connect(creds);
    if (mounted) setState(() {});
  }

  Future<void> _resetWifi() async {
    final lang = ZcLang.of(context);
    await zontesLink.close();
    if (Platform.isIOS) await openIosWifiSettings();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('carplayResetWifiHint'))));
    final creds = _creds ?? await _store.loadWifi();
    if (creds == null || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    await zontesLink.connect(creds);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final linked = zontesLink.linked;
    final ssid = _creds?.ssid;
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('carplay'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1220),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFF24324A)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.directions_car_filled_rounded, color: ZcColors.red, size: 26),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(lang.t('carplayOnPhone'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RideConnectScreen(store: _store))),
                      icon: const Icon(Icons.settings_rounded, color: ZcColors.sub),
                      tooltip: lang.t('dashWifi'),
                    ),
                    TextButton.icon(
                      onPressed: _reactivate,
                      icon: const Icon(Icons.open_in_full_rounded, color: ZcColors.red, size: 18),
                      label: Text(lang.t('carplayFull'), style: const TextStyle(color: ZcColors.red, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF101820),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF2A3A52)),
                    ),
                    child: linked
                        ? _CarPlayPreview(ssid: ssid)
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                ssid == null ? lang.t('carplayNeedWifi') : lang.t('carplayTapPreview'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: ZcColors.sub, height: 1.35),
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(lang.t('carplayTapPreview'), style: const TextStyle(color: ZcColors.sub, fontSize: 13)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _reactivate,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(lang.t('carplayReactivate')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _resetWifi,
                        style: OutlinedButton.styleFrom(foregroundColor: ZcColors.gold, side: const BorderSide(color: ZcColors.gold)),
                        icon: const Icon(Icons.sync_rounded),
                        label: Text(lang.t('carplayResetWifi')),
                      ),
                    ),
                  ],
                ),
                if (_step != null && _step!.message.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(_step!.message, style: const TextStyle(color: ZcColors.sub, height: 1.35)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: ZcColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ZcColors.line),
            ),
            child: Row(
              children: [
                const Icon(Icons.phone_iphone_rounded, color: ZcColors.cyan),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(lang.t('carplay'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
                Text(lang.t('carplayInUse'), style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                Switch(
                  value: _inUse,
                  activeThumbColor: ZcColors.red,
                  onChanged: (value) => setState(() => _inUse = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ListTile(
            tileColor: ZcColors.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.speed_rounded, color: ZcColors.cyan),
            title: Text(lang.t('dashTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            subtitle: Text(lang.t('dashSub'), style: const TextStyle(color: ZcColors.sub)),
            trailing: const Icon(Icons.chevron_right, color: ZcColors.sub),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DashboardScreen())),
          ),
          const SizedBox(height: 8),
          ListTile(
            tileColor: ZcColors.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.wifi_rounded, color: ZcColors.cyan),
            title: Text(lang.t('dashLink'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            subtitle: Text(ssid ?? lang.t('needQr'), style: const TextStyle(color: ZcColors.sub)),
            trailing: const Icon(Icons.chevron_right, color: ZcColors.sub),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RideConnectScreen(store: _store)));
              await _load();
            },
          ),
        ],
      ),
    );
  }
}

class _CarPlayPreview extends StatelessWidget {
  const _CarPlayPreview({this.ssid});

  final String? ssid;

  @override
  Widget build(BuildContext context) {
    final apps = const [
      (Icons.phone_rounded, 'Phone'),
      (Icons.music_note_rounded, 'Music'),
      (Icons.map_rounded, 'Maps'),
      (Icons.message_rounded, 'Messages'),
      (Icons.podcasts_rounded, 'Podcasts'),
      (Icons.menu_book_rounded, 'Books'),
      (Icons.calendar_month_rounded, 'Calendar'),
      (Icons.settings_rounded, 'Settings'),
    ];
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Container(
            width: 54,
            decoration: BoxDecoration(
              color: const Color(0xFF1A2230),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Text(TimeOfDay.now().format(context), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                const Icon(Icons.navigation_rounded, color: Colors.white70, size: 18),
                const Icon(Icons.music_note_rounded, color: Colors.white70, size: 18),
                const Icon(Icons.home_rounded, color: Colors.white, size: 20),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final app in apps)
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFF243044),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(app.$1, color: Colors.white, size: 18),
                      ),
                      const SizedBox(height: 2),
                      Text(app.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 9)),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
