import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/carplay/carplay_screen.dart';
import 'package:zontes_connect/features/ride/ride_pulse.dart';
import 'package:zontes_connect/features/dvr/dvr_screen.dart';
import 'package:zontes_connect/features/map/google_dest_screen.dart';
import 'package:zontes_connect/features/status/status_screen.dart';
import 'package:zontes_connect/features/youtube/youtube_split_screen.dart';
import 'package:zontes_connect/features/dashboard/dashboard_screen.dart';
import 'package:zontes_connect/features/dashboard/dash_preview.dart';
import 'package:zontes_connect/features/home/power_button.dart';
import 'package:zontes_connect/core/platform/ride_place.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/features/ride/ride_connect_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

String _dashName(DashStyle style) {
  return switch (style) {
    DashStyle.vice => 'Vice Glass',
    DashStyle.night => 'Night',
    DashStyle.amber => 'Amber',
    DashStyle.shore => 'Shore',
    DashStyle.berlint => 'Berlint',
    DashStyle.carbon => 'Carbon Sport',
    DashStyle.horizon => 'Horizon',
    DashStyle.orbit => 'Orbit',
    DashStyle.bars => 'Bars',
    DashStyle.radar => 'Radar',
    DashStyle.photo => 'صورتي',
  };
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return ListenableBuilder(
      listenable: remote,
      builder: (context, _) {
        return Stack(
          children: [
            const Positioned.fill(
              child: Image(image: AssetImage(ZcPhotos.stage), fit: BoxFit.cover),
            ),
            ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
          children: [
            _Header(link: remote.link, onBluetooth: remote.connectScooter),
            if (remote.leftOpen) ...[
              const SizedBox(height: 10),
              _Note(text: lang.t('leftOpen'), color: ZcColors.red),
            ],
            if (remote.leaveHint?.rain == true) ...[
              const SizedBox(height: 10),
              _Note(text: '${lang.t('rainLine')}${remote.leaveHint?.temp == null ? '' : ' · ${remote.leaveHint!.temp}°'}', color: ZcColors.cyan),
            ] else if (remote.leaveHint?.hot == true) ...[
              const SizedBox(height: 10),
              _Note(text: '${lang.t('hotLine')} · ${remote.leaveHint?.temp}°', color: ZcColors.gold),
            ],
            const SizedBox(height: 12),
            RidePulse(
              onOpen: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => RideConnectScreen(store: CredentialsStore())),
                );
              },
            ),
            const SizedBox(height: 12),
            _Hero(),
            Center(
              child: PowerButton(
                power: remote.power,
                enabled: remote.canStart,
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  if (!remote.canStart) {
                    await remote.connectScooter();
                    if (!context.mounted || !remote.canStart) {
                      messenger.showSnackBar(SnackBar(content: Text(lang.t(remote.lastError ?? 'noReply'))));
                      return;
                    }
                  }
                  if (remote.power == ScooterPower.starting || remote.power == ScooterPower.stopping) {
                    return;
                  }
                  final turningOn = remote.power == ScooterPower.off;
                  await remote.togglePower();
                  if (!context.mounted) {
                    return;
                  }
                  if (remote.lastError != null) {
                    messenger.showSnackBar(SnackBar(content: Text(lang.t(remote.lastError!))));
                    return;
                  }
                  final on = remote.power == ScooterPower.running;
                  if (turningOn != on) {
                    return;
                  }
                  final mark = on ? ZcColors.ok : ZcColors.red;
                  messenger.showSnackBar(
                    SnackBar(
                      backgroundColor: mark,
                      duration: const Duration(seconds: 3),
                      content: Row(
                        children: [
                          Icon(on ? Icons.check_circle_rounded : Icons.power_settings_new_rounded, color: Colors.black),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              lang.t(on ? 'powerOnDone' : 'powerOffDone'),
                              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            StatusPill(power: remote.power, linked: remote.canStart, connecting: remote.link == LinkState.connecting),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ActionCard(
                    icon: Icons.local_gas_station_rounded,
                    color: ZcColors.orange,
                    title: lang.t('openTank'),
                    subtitle: lang.t('fuelTank'),
                    onSend: remote.openFuelCap,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionCard(
                    icon: Icons.inventory_2_outlined,
                    color: ZcColors.purple,
                    title: lang.t('openTrunk'),
                    subtitle: lang.t('storageBox'),
                    onSend: remote.openTrunk,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _FindCard(
              title: lang.t('findScooter'),
              subtitle: lang.t('findSub'),
              onSend: remote.findScooter,
            ),
            const SizedBox(height: 12),
            _CarPlayCard(
              title: lang.t('statusTitle'),
              subtitle: lang.t('statusSub'),
              icon: Icons.monitor_heart_outlined,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatusScreen())),
            ),
            const SizedBox(height: 12),
            _LockDone(
              title: lang.t('lockDone'),
              subtitle: lang.t('lockDoneSub'),
              onSend: () async {
                await remote.lockDown();
                if (!context.mounted || remote.lastError != null) {
                  if (context.mounted && remote.lastError != null) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t(remote.lastError!))));
                  }
                  return;
                }
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('lockDoneOk'))));
              },
            ),
            if (remote.lastSeen != null) ...[
              const SizedBox(height: 12),
              _SeenLine(spot: remote.lastSeen!, label: lang.t('seenLine')),
            ],
            const SizedBox(height: 12),
            _ParkCard(
              spot: remote.parking,
              onSave: () async {
                final spot = await remote.saveParking();
                if (!context.mounted) return;
                final message = ZcLang.of(context).t(spot == null ? 'parkFail' : 'parkDone');
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
              },
            ),
            const SizedBox(height: 12),
            _CarPlayCard(
              title: lang.t('carplayOnPhone'),
              subtitle: lang.t('carplayHomeSub'),
              icon: Icons.directions_car_filled_rounded,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CarPlayScreen())),
            ),
            const SizedBox(height: 12),
            _CarPlayCard(
              title: lang.t('gmapTitle'),
              subtitle: lang.t('gmapOpen'),
              icon: Icons.map_rounded,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GoogleDestScreen())),
            ),
            const SizedBox(height: 12),
            _CarPlayCard(
              title: lang.t('dvrTitle'),
              subtitle: lang.t('dvrSub'),
              icon: Icons.video_library_rounded,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DvrScreen())),
            ),
            const SizedBox(height: 12),
            _CarPlayCard(
              title: lang.t('ytTitle'),
              subtitle: lang.t('ytSub'),
              icon: Icons.smart_display_rounded,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const YoutubeSplitScreen())),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xCC071426),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF1B4E86)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                child: Column(
                  children: [
                    _DashHeader(onOpen: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DashboardScreen()))),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 128,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: DashStyle.values.length,
                        separatorBuilder: (context, index) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final style = DashStyle.values[index];
                          return SizedBox(
                            width: 210,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DashPreview(
                                  style: style,
                                  selected: remote.dash == style,
                                  compact: false,
                                  photoPath: remote.photoPath,
                                  photoScale: remote.photoScale,
                                  onTap: () => remote.setDash(style),
                                ),
                                Positioned(
                                  left: 8,
                                  bottom: 6,
                                  child: Text(
                                    _dashName(style),
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 6)]),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.link, required this.onBluetooth});

  final LinkState link;
  final VoidCallback onBluetooth;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final (label, color) = switch (link) {
      LinkState.connected => (lang.t('connected'), ZcColors.ok),
      LinkState.connecting => (lang.t('connecting'), ZcColors.orange),
      LinkState.disconnected => (lang.t('nearWait'), ZcColors.sub),
      LinkState.error => (lang.t('linkError'), ZcColors.red),
    };
    return Row(
      children: [
        IconButton(
          onPressed: () => Scaffold.of(context).openDrawer(),
          icon: const Icon(Icons.menu_rounded, color: Colors.white),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${lang.t('titleA')} '),
                    TextSpan(text: lang.t('titleB'), style: const TextStyle(color: ZcColors.blue)),
                  ],
                ),
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
              ),
              Text(lang.t('subtitle'), style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
            ],
          ),
        ),
        GestureDetector(
          onTap: onBluetooth,
          child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF0B2144),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFF2B7DFF), width: 1.2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.bluetooth_rounded, color: ZcColors.cyan, size: 16),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              _LiveDot(color: color, active: link == LinkState.connected || link == LinkState.connecting),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color, required this.active});

  final Color color;
  final bool active;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final wave = widget.active ? 0.45 + math.sin(_pulse.value * math.pi * 2) * 0.35 : 0.4;
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: widget.color.withValues(alpha: wave), blurRadius: 8)],
          ),
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final range = ScooterRemote.rangeKm;
    return SizedBox(
      height: 236,
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.asset(ZcPhotos.hero, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xCC07182E),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFF3D8CFF), width: 1.4),
                boxShadow: [BoxShadow(color: const Color(0xFF1C8CFF).withValues(alpha: 0.45), blurRadius: 18)],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Stat(icon: Icons.battery_charging_full_rounded, color: ZcColors.ok, value: '${ScooterRemote.phoneBattery}%', label: lang.t('battery')),
                    _Stat(icon: Icons.speed_rounded, color: ZcColors.cyan, value: '${ScooterRemote.speed} ${lang.t('speedUnit')}', label: lang.t('speed')),
                    _Stat(
                      icon: Icons.route_rounded,
                      color: ZcColors.blue,
                      value: range == null ? '-- ${lang.t('rangeUnit')}' : '$range ${lang.t('rangeUnit')}',
                      label: lang.t('range'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.value, required this.label});

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 28, shadows: [Shadow(color: color, blurRadius: 12)]),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
              Text(label, style: const TextStyle(color: ZcColors.sub, fontSize: 11)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionCard extends StatefulWidget {
  const _ActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onSend,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Future<void> Function() onSend;

  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard> {
  var _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) async {
        setState(() => _down = false);
        final messenger = ScaffoldMessenger.of(context);
        final lang = ZcLang.of(context);
        try {
          await widget.onSend();
          messenger.showSnackBar(SnackBar(content: Text(lang.t('cmdSent'))));
        } on BikeCommandException catch (error) {
          messenger.showSnackBar(SnackBar(content: Text(lang.t(error.code))));
        }
      },
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 120),
        child: Container(
          padding: const EdgeInsets.all(1.6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [widget.color, widget.color.withValues(alpha: 0.2)],
            ),
            boxShadow: [
              BoxShadow(color: widget.color.withValues(alpha: 0.72), blurRadius: 22, spreadRadius: 1),
              BoxShadow(color: widget.color.withValues(alpha: 0.28), blurRadius: 36),
            ],
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0xFF071426),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              children: [
                Icon(widget.icon, color: widget.color, size: 46, shadows: [Shadow(color: widget.color, blurRadius: 22), Shadow(color: widget.color, blurRadius: 8)]),
                const SizedBox(height: 8),
                Text(widget.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                Text(widget.subtitle, style: const TextStyle(color: ZcColors.sub, fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FindCard extends StatefulWidget {
  const _FindCard({required this.title, required this.subtitle, required this.onSend});

  final String title;
  final String subtitle;
  final Future<void> Function() onSend;

  @override
  State<_FindCard> createState() => _FindCardState();
}

class _FindCardState extends State<_FindCard> {
  var _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) async {
        setState(() => _down = false);
        final messenger = ScaffoldMessenger.of(context);
        final lang = ZcLang.of(context);
        try {
          await widget.onSend();
          messenger.showSnackBar(SnackBar(content: Text(lang.t('sentFind'))));
        } on BikeCommandException catch (error) {
          messenger.showSnackBar(SnackBar(content: Text(lang.t(error.code))));
        }
      },
      child: AnimatedScale(
        scale: _down ? 0.98 : 1,
        duration: const Duration(milliseconds: 120),
        child: Container(
          padding: const EdgeInsets.all(1.6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: [ZcColors.gold, ZcColors.gold.withValues(alpha: 0.25)],
            ),
            boxShadow: [BoxShadow(color: ZcColors.gold.withValues(alpha: 0.35), blurRadius: 16)],
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF071426),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                const Icon(Icons.campaign_rounded, color: ZcColors.gold, size: 30, shadows: [Shadow(color: ZcColors.gold, blurRadius: 14)]),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                      Text(widget.subtitle, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CarPlayCard extends StatelessWidget {
  const _CarPlayCard({required this.title, required this.subtitle, required this.onTap, this.icon = Icons.phone_iphone_rounded});

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF071426),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: ZcColors.cyan.withValues(alpha: 0.7)),
            boxShadow: [BoxShadow(color: ZcColors.blue.withValues(alpha: 0.28), blurRadius: 16)],
          ),
          child: Row(
            children: [
              Icon(icon, color: ZcColors.cyan, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(subtitle, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: ZcColors.cyan),
            ],
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.8)),
      ),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, height: 1.35)),
    );
  }
}

class _LockDone extends StatelessWidget {
  const _LockDone({required this.title, required this.subtitle, required this.onSend});

  final String title;
  final String subtitle;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF071426),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onSend,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: ZcColors.gold.withValues(alpha: 0.8)),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_rounded, color: ZcColors.gold, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(subtitle, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeenLine extends StatelessWidget {
  const _SeenLine({required this.spot, required this.label});

  final ParkingSpot spot;
  final String label;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final minutes = DateTime.now().difference(spot.at).inMinutes;
    final when = minutes < 1
        ? lang.t('parkNow')
        : minutes < 60
            ? '${lang.t('parkMins')} $minutes ${lang.t('parkMinUnit')}'
            : '${lang.t('parkMins')} ${minutes ~/ 60} ${lang.t('parkHours')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF071426),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1B4E86)),
      ),
      child: Row(
        children: [
          const Icon(Icons.bluetooth_searching_rounded, color: ZcColors.cyan, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text('$label · $when', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }
}

class _ParkCard extends StatelessWidget {
  const _ParkCard({required this.spot, required this.onSave});

  final ParkingSpot? spot;
  final Future<void> Function() onSave;

  String _since(ZcLang lang, DateTime at) {
    final minutes = DateTime.now().difference(at).inMinutes;
    if (minutes < 1) return lang.t('parkNow');
    if (minutes < 60) return '${lang.t('parkMins')} $minutes ${lang.t('parkMinUnit')}';
    final hours = minutes ~/ 60;
    return '${lang.t('parkMins')} $hours ${lang.t('parkHours')}';
  }

  void _walk(ParkingSpot saved) {
    launchUrl(
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${saved.latitude},${saved.longitude}&travelmode=walking'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final saved = spot;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF071426),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ZcColors.gold.withValues(alpha: 0.85)),
        boxShadow: [BoxShadow(color: ZcColors.gold.withValues(alpha: 0.28), blurRadius: 16)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_parking_rounded, color: ZcColors.gold, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lang.t('parkTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(
                      saved == null ? lang.t('parkEmpty') : _since(lang, saved.at),
                      style: const TextStyle(color: ZcColors.sub, fontSize: 12, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onSave,
                  style: FilledButton.styleFrom(backgroundColor: ZcColors.gold, foregroundColor: Colors.black),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(lang.t('parkSave')),
                ),
              ),
              if (saved != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _walk(saved),
                    style: OutlinedButton.styleFrom(foregroundColor: ZcColors.gold, side: const BorderSide(color: ZcColors.gold)),
                    icon: const Icon(Icons.directions_walk_rounded, size: 18),
                    label: Text(lang.t('parkWalk')),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _DashHeader extends StatelessWidget {
  const _DashHeader({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const Icon(Icons.speed_rounded, color: ZcColors.cyan, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lang.t('dashTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  Text(lang.t('dashSub'), style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                ],
              ),
            ),
            Icon(rtl ? Icons.chevron_left : Icons.chevron_right, color: ZcColors.sub),
          ],
        ),
      ),
    );
  }
}
