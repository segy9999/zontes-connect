import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/carplay/carplay_screen.dart';
import 'package:zontes_connect/features/dashboard/dashboard_screen.dart';
import 'package:zontes_connect/features/dashboard/dash_preview.dart';
import 'package:zontes_connect/features/home/power_button.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

String _dashName(DashStyle style) {
  return switch (style) {
    DashStyle.vice => 'Vice Glass',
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
            const Positioned.fill(child: CustomPaint(painter: _StagePainter())),
            ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
          children: [
            _Header(link: remote.link, onBluetooth: remote.connectScooter),
            const SizedBox(height: 12),
            const _Hero(),
            Center(
              child: PowerButton(
                power: remote.power,
                enabled: remote.canStart,
                onPressed: () async {
                  if (!remote.canStart) {
                    await remote.connectScooter();
                    if (!context.mounted || remote.lastError == null) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t(remote.lastError!))));
                    return;
                  }
                  await remote.togglePower();
                  if (!context.mounted || remote.lastError == null) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t(remote.lastError!))));
                },
              ),
            ),
            Center(child: StatusPill(power: remote.power, linked: remote.canStart)),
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
              title: lang.t('carplay'),
              subtitle: lang.t('dashWifi'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CarPlayScreen())),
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

class _StagePainter extends CustomPainter {
  const _StagePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A3A72), Color(0xFF04101F), Color(0xFF020814)],
          stops: [0, 0.38, 1],
        ).createShader(rect),
    );
    final center = Offset(size.width * 0.42, size.height * 0.2);
    canvas.drawCircle(
      center,
      size.width * 0.72,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFF1C8CFF).withValues(alpha: 0.42), Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.72)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
      LinkState.disconnected => (lang.t('disconnected'), ZcColors.sub),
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
    return SizedBox(
      height: 198,
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const CustomPaint(painter: _RayPainter(), child: SizedBox.expand()),
                ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => const RadialGradient(
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0.42, 0.72, 1],
                  ).createShader(rect),
                  child: ColorFiltered(
                    colorFilter: const ColorFilter.matrix(<double>[
                      0.75, 0, 0, 0, 8,
                      0, 0.85, 0, 0, 18,
                      0, 0, 1.35, 0, 36,
                      0, 0, 0, 1, 0,
                    ]),
                    child: Image.asset(ZcPhotos.scooter, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x6610182C),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0x553A7DFF)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Stat(icon: Icons.battery_charging_full_rounded, color: ZcColors.ok, value: '${ScooterRemote.phoneBattery}%', label: lang.t('battery')),
                    _Stat(icon: Icons.speed_rounded, color: ZcColors.cyan, value: '${ScooterRemote.speed} ${lang.t('speedUnit')}', label: lang.t('speed')),
                    _Stat(icon: Icons.route_rounded, color: ZcColors.blue, value: '${ScooterRemote.rangeKm} ${lang.t('rangeUnit')}', label: lang.t('range')),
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
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              Text(label, style: const TextStyle(color: ZcColors.sub, fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }
}

class _RayPainter extends CustomPainter {
  const _RayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.45, size.height * 0.62);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [ZcColors.blue.withValues(alpha: 0.55), Colors.transparent],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.7));
    canvas.drawCircle(center, size.width * 0.7, glow);
    final ray = Paint()
      ..shader = LinearGradient(
        colors: [ZcColors.cyan.withValues(alpha: 0.0), ZcColors.cyan.withValues(alpha: 0.35), Colors.transparent],
      ).createShader(Offset.zero & size);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    for (var i = 0; i < 7; i++) {
      canvas.save();
      canvas.rotate(i * 0.32 - 0.8);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-6, -size.height, 10, size.height * 0.9), const Radius.circular(8)),
        ray,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
            boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.38), blurRadius: 18)],
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF071426),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              children: [
                Icon(widget.icon, color: widget.color, size: 30, shadows: [Shadow(color: widget.color, blurRadius: 14)]),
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
  const _CarPlayCard({required this.title, required this.subtitle, required this.onTap});

  final String title;
  final String subtitle;
  final VoidCallback onTap;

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
              const Icon(Icons.phone_iphone_rounded, color: ZcColors.cyan, size: 28),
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
