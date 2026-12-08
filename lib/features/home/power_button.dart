import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class PowerButton extends StatefulWidget {
  const PowerButton({super.key, required this.power, required this.onPressed, this.enabled = true});

  final ScooterPower power;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  State<PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<PowerButton> with SingleTickerProviderStateMixin {
  late final AnimationController _rings = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();

  @override
  void dispose() {
    _rings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final hot = widget.power == ScooterPower.running || widget.power == ScooterPower.starting;
    return GestureDetector(
      onTap: widget.onPressed,
      child: SizedBox(
        width: 280,
        height: 280,
        child: AnimatedBuilder(
          animation: _rings,
          builder: (context, _) {
            return CustomPaint(
              painter: _RingPainter(t: _rings.value, hot: hot),
              child: Center(
                child: AnimatedScale(
                  scale: widget.power == ScooterPower.starting || widget.power == ScooterPower.stopping ? 0.96 : 1,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    width: 124,
                    height: 124,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(colors: [Color(0xFF0C2048), Color(0xFF050B16)]),
                      border: Border.all(color: const Color(0xFF1A3DFF), width: 6),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF1A3DFF).withValues(alpha: hot ? 0.55 : 0.4), blurRadius: 16, spreadRadius: 0),
                        BoxShadow(color: const Color(0xFF0C246E).withValues(alpha: 0.7), blurRadius: 32, spreadRadius: 2),
                        BoxShadow(color: const Color(0xFF071433).withValues(alpha: 0.85), blurRadius: 48, spreadRadius: 6),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.power_settings_new_rounded, color: Colors.white, size: 42),
                        const SizedBox(height: 4),
                        Text(lang.t('startStop'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.t, required this.hot});

  final double t;
  final bool hot;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const color = Color(0xFF1A3DFF);
    canvas.drawCircle(
      center,
      118,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22)
        ..color = const Color(0xFF0C246E).withValues(alpha: 0.45),
    );
    for (var i = 0; i < 4; i++) {
      final wave = (math.sin((t * math.pi * 2) + i * 0.8) + 1) / 2;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = color.withValues(alpha: (hot ? 0.4 : 0.28) + wave * 0.22);
      canvas.drawCircle(center, 78 + i * 16, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.t != t || oldDelegate.hot != hot;
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.power, required this.linked});

  final ScooterPower power;
  final bool linked;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final (label, color) = !linked
        ? (lang.t('needBt'), ZcColors.sub)
        : switch (power) {
            ScooterPower.off => (lang.t('ready'), ZcColors.ok),
            ScooterPower.starting => (lang.t('starting'), ZcColors.orange),
            ScooterPower.running => (lang.t('running'), ZcColors.cyan),
            ScooterPower.stopping => (lang.t('stopping'), ZcColors.purple),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: color, blurRadius: 8)]),
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ),
    );
  }
}
