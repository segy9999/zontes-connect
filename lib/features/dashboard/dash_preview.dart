import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class DashPreview extends StatelessWidget {
  const DashPreview({
    super.key,
    required this.style,
    required this.selected,
    this.photoPath,
    this.photoScale = 1,
    this.compact = true,
    this.onTap,
  });

  final DashStyle style;
  final bool selected;
  final String? photoPath;
  final double photoScale;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final speed = ScooterRemote.speed.toString();
    final battery = ScooterRemote.battery;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(compact ? 14 : 22),
          border: Border.all(color: selected ? ZcColors.cyan : ZcColors.line, width: selected ? 1.6 : 1),
          boxShadow: selected
              ? [BoxShadow(color: ZcColors.blue.withValues(alpha: 0.45), blurRadius: 16)]
              : const [],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(compact ? 13 : 21),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _face(speed, battery),
              if (selected)
                const Positioned(
                  top: 4,
                  right: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: ZcColors.blue, shape: BoxShape.circle),
                    child: Icon(Icons.check, color: Colors.white, size: 14),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _face(String speed, int battery) {
    return switch (style) {
      DashStyle.digital => _Digital(speed: speed, battery: battery, compact: compact),
      DashStyle.round => _Round(speed: speed, compact: compact),
      DashStyle.hud => _Hud(speed: speed, battery: battery, compact: compact),
      DashStyle.minimal => _Minimal(speed: speed, compact: compact),
      DashStyle.photo => _Photo(speed: speed, battery: battery, path: photoPath, scale: photoScale, compact: compact),
    };
  }
}

class _Digital extends StatelessWidget {
  const _Digital({required this.speed, required this.battery, required this.compact});

  final String speed;
  final int battery;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF08284A), Color(0xFF04101F)]),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 6 : 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(speed, style: TextStyle(color: ZcColors.cyan, fontSize: compact ? 22 : 64, fontWeight: FontWeight.w800, height: 1)),
            Text('km/h', style: TextStyle(color: ZcColors.sub, fontSize: compact ? 8 : 14)),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: battery / 100,
                minHeight: compact ? 3 : 6,
                backgroundColor: const Color(0xFF16304A),
                color: ZcColors.ok,
              ),
            ),
            Text('$battery%', style: TextStyle(color: ZcColors.ok, fontSize: compact ? 8 : 13, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.speed, required this.compact});

  final String speed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF07111E),
      child: CustomPaint(
        painter: _ArcPainter(),
        child: Center(
          child: Text(speed, style: TextStyle(color: Colors.white, fontSize: compact ? 18 : 52, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) * 0.34;
    final track = Paint()
      ..color = const Color(0xFF1C3358)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final glow = Paint()
      ..color = ZcColors.cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, track);
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), math.pi * 0.85, math.pi * 1.05, false, glow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Hud extends StatelessWidget {
  const _Hud({required this.speed, required this.battery, required this.compact});

  final String speed;
  final int battery;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10243F), Color(0xFF1A0E33)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(speed, style: TextStyle(color: ZcColors.cyan, fontSize: compact ? 20 : 56, fontWeight: FontWeight.w200, letterSpacing: 2)),
            Text('$battery%', style: TextStyle(color: ZcColors.purple, fontSize: compact ? 9 : 16, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _Minimal extends StatelessWidget {
  const _Minimal({required this.speed, required this.compact});

  final String speed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF070D18),
      child: Center(child: _MinimalText()),
    );
  }
}

class _MinimalText extends StatelessWidget {
  const _MinimalText();

  @override
  Widget build(BuildContext context) {
    final preview = context.findAncestorWidgetOfExactType<_Minimal>();
    final compact = preview?.compact ?? true;
    final speed = preview?.speed ?? '0';
    return Text(speed, style: TextStyle(color: Colors.white, fontSize: compact ? 26 : 72, fontWeight: FontWeight.w200));
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.speed, required this.battery, required this.path, required this.scale, required this.compact});

  final String speed;
  final int battery;
  final String? path;
  final double scale;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final file = path == null ? null : File(path!);
    final ready = file != null && file.existsSync();
    return Stack(
      fit: StackFit.expand,
      children: [
        if (ready)
          Transform.scale(
            scale: scale,
            child: Image.file(file, fit: BoxFit.cover),
          )
        else
          const ColoredBox(
            color: Color(0xFF0B1428),
            child: Icon(Icons.photo_outlined, color: ZcColors.sub),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withValues(alpha: 0.15), Colors.black.withValues(alpha: 0.72)],
            ),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(speed, style: TextStyle(color: Colors.white, fontSize: compact ? 20 : 56, fontWeight: FontWeight.w800)),
              Text('$battery%', style: TextStyle(color: ZcColors.ok, fontSize: compact ? 9 : 16, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ],
    );
  }
}
