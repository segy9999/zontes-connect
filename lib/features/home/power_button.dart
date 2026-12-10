import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

/// الكلمة اللي بتظهر على زر التشغيل نفسه.
String powerButtonKey(ScooterPower power) {
  return switch (power) {
    ScooterPower.off => 'powerOn',
    ScooterPower.starting => 'starting',
    ScooterPower.running => 'running',
    ScooterPower.stopping => 'stopping',
  };
}

/// شريط الحالة تحت الزر: مقفول، بيشتغل، أو السكوتر شغال.
String powerStatusKey(
    {required ScooterPower power,
    required bool linked,
    required bool connecting}) {
  if (connecting) return 'connecting';
  if (!linked) return 'needBt';
  return switch (power) {
    ScooterPower.off => 'powerIdle',
    ScooterPower.starting => 'starting',
    ScooterPower.running => 'powerLive',
    ScooterPower.stopping => 'stopping',
  };
}

class PowerButton extends StatefulWidget {
  const PowerButton(
      {super.key,
      required this.power,
      required this.onPressed,
      this.enabled = true});

  final ScooterPower power;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  State<PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<PowerButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rings = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..repeat();
  var _down = false;

  @override
  void dispose() {
    _rings.dispose();
    super.dispose();
  }

  Color _accent(ScooterPower power) {
    return switch (power) {
      ScooterPower.off => const Color(0xFF1A3DFF),
      ScooterPower.starting => ZcColors.orange,
      ScooterPower.running => ZcColors.ok,
      ScooterPower.stopping => ZcColors.red,
    };
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final power = widget.power;
    final accent = _accent(power);
    final hot = power == ScooterPower.running || power == ScooterPower.starting;
    final busy =
        power == ScooterPower.starting || power == ScooterPower.stopping;
    final on = power == ScooterPower.running;
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.mediumImpact();
        setState(() => _down = true);
      },
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onPressed,
      child: Opacity(
        opacity: widget.enabled ? 1 : 0.72,
        child: SizedBox(
          width: 280,
          height: 280,
          child: AnimatedBuilder(
            animation: _rings,
            builder: (context, _) {
              return CustomPaint(
                painter: _RingPainter(t: _rings.value, hot: hot, color: accent),
                child: Center(
                  child: AnimatedScale(
                    scale: _down ? 0.9 : 1,
                    duration: const Duration(milliseconds: 120),
                    child: Container(
                      width: 132,
                      height: 132,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            on
                                ? const Color(0xFF0C3A28)
                                : const Color(0xFF0C2048),
                            const Color(0xFF050B16),
                          ],
                        ),
                        border: Border.all(color: accent, width: on ? 8 : 6),
                        boxShadow: [
                          BoxShadow(
                              color: accent.withValues(alpha: on ? 0.85 : 0.45),
                              blurRadius: on ? 28 : 16,
                              spreadRadius: on ? 2 : 0),
                          BoxShadow(
                              color: accent.withValues(alpha: 0.35),
                              blurRadius: 40,
                              spreadRadius: 4),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (busy)
                            SizedBox(
                              width: 36,
                              height: 36,
                              child: CircularProgressIndicator(
                                  strokeWidth: 3, color: accent),
                            )
                          else
                            Icon(
                              on
                                  ? Icons.check_rounded
                                  : Icons.power_settings_new_rounded,
                              color: on ? accent : Colors.white,
                              size: 42,
                            ),
                          const SizedBox(height: 4),
                          Text(
                            lang.t(powerButtonKey(power)),
                            style: TextStyle(
                                color: on ? accent : Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.t, required this.hot, required this.color});

  final double t;
  final bool hot;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      118,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22)
        ..color = color.withValues(alpha: hot ? 0.4 : 0.22),
    );
    for (var i = 0; i < 4; i++) {
      final wave = (math.sin((t * math.pi * 2) + i * 0.8) + 1) / 2;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hot ? 8 : 7
        ..color = color.withValues(alpha: (hot ? 0.45 : 0.22) + wave * 0.28);
      canvas.drawCircle(center, 78 + i * 16, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.hot != hot ||
      oldDelegate.color != color;
}

class StatusPill extends StatelessWidget {
  const StatusPill(
      {super.key,
      required this.power,
      required this.linked,
      this.connecting = false});

  final ScooterPower power;
  final bool linked;
  final bool connecting;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final key =
        powerStatusKey(power: power, linked: linked, connecting: connecting);
    final color = switch (key) {
      'powerLive' => ZcColors.ok,
      'starting' || 'connecting' => ZcColors.orange,
      'stopping' => ZcColors.red,
      'needBt' || 'powerIdle' => ZcColors.sub,
      _ => ZcColors.cyan,
    };
    final icon = switch (key) {
      'powerLive' => Icons.check_circle_rounded,
      'starting' || 'stopping' => Icons.hourglass_top_rounded,
      'connecting' => Icons.bluetooth_searching_rounded,
      'needBt' => Icons.bluetooth_disabled_rounded,
      _ => Icons.power_settings_new_rounded,
    };
    final busy = key == 'starting' || key == 'stopping' || key == 'connecting';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF071426).withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color, width: key == 'powerLive' ? 2 : 1.2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              SizedBox(
                  width: 16,
                  height: 16,
                  child:
                      CircularProgressIndicator(strokeWidth: 2.4, color: color))
            else
              Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(lang.t(key),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }
}
