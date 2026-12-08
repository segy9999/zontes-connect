import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

/// معاينات العداد. أرقام العينة من NConnect (86 / 10:13 / 38.6) مش قراءة حية.
const gaugeSampleSpeed = '86';
const gaugeSampleClock = '10:13';
const gaugeSampleTrip = '38.6 km';
const gaugeSampleAlt = '12 m';
const gaugeSampleEta = '1:12';

Widget gaugeFace({
  required DashStyle style,
  required bool compact,
  required int battery,
  String tyreFront = '--',
  String tyreRear = '--',
  String? photoPath,
  double photoScale = 1,
}) {
  final face = switch (style) {
    DashStyle.vice => _ArtFace(asset: 'assets/gauges/gauge_vice.jpg', accent: const Color(0xFFFF4FA3), compact: compact, arc: true),
    DashStyle.night => _ArtFace(asset: 'assets/gauges/gauge_night.jpg', accent: const Color(0xFF7AD7FF), compact: compact),
    DashStyle.amber => _ArtFace(asset: 'assets/gauges/gauge_amber.jpg', accent: const Color(0xFFE8B84B), compact: compact),
    DashStyle.shore => _ArtFace(asset: 'assets/gauges/gauge_cyan.jpg', accent: const Color(0xFF3EF0E0), compact: compact),
    DashStyle.berlint => _Berlint(compact: compact),
    DashStyle.carbon => _Carbon(compact: compact),
    DashStyle.horizon => _Horizon(compact: compact),
    DashStyle.orbit => _Orbit(compact: compact, battery: battery),
    DashStyle.bars => _Bars(compact: compact, battery: battery),
    DashStyle.radar => _Radar(compact: compact),
    DashStyle.photo => _PhotoFace(compact: compact, battery: battery, path: photoPath, scale: photoScale),
  };
  if (compact) {
    return Stack(
      fit: StackFit.expand,
      children: [
        face,
        const Positioned(left: 2, bottom: 1, child: _BrandMark(compact: true)),
      ],
    );
  }
  return ColoredBox(
    color: const Color(0xFF07080C),
    child: FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: 360,
        height: 200,
        child: Stack(
          fit: StackFit.expand,
          children: [
            face,
            const Positioned(left: 0, right: 0, top: 0, child: _BrandMark(compact: false)),
            Positioned(
              left: 10,
              right: 10,
              top: 32,
              child: _StatsLine(fallback: '$battery%    F $tyreFront    R $tyreRear'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StatsLine extends StatelessWidget {
  const _StatsLine({required this.fallback});

  final String fallback;

  @override
  Widget build(BuildContext context) {
    final remote = context.dependOnInheritedWidgetOfExactType<RemoteScope>()?.notifier;
    final text = remote?.statsLine ?? fallback;
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(
      text,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 6)]),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      'neuro codeing',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: const Color(0xFF5CFFF0),
        fontSize: compact ? 8 : 16,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        height: 1.1,
      ),
    );
    final plate = ColoredBox(
      color: const Color(0xFF071018),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 10, vertical: compact ? 1 : 5),
        child: label,
      ),
    );
    if (compact) return plate;
    return SizedBox(width: double.infinity, child: plate);
  }
}

class _ArtFace extends StatelessWidget {
  const _ArtFace({required this.asset, required this.accent, required this.compact, this.arc = false});

  final String asset;
  final Color accent;
  final bool compact;
  final bool arc;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(asset, fit: BoxFit.cover),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x22000000), Color(0x00000000), Color(0xE005060A)],
              stops: [0, 0.42, 1],
            ),
          ),
        ),
        if (arc)
          Positioned(
            left: 10,
            right: 10,
            top: compact ? 2 : 22,
            height: compact ? 28 : 72,
            child: CustomPaint(painter: _GlassArcPainter()),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: compact ? 0 : 8,
          child: Text(
            gaugeSampleSpeed,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: accent,
              fontSize: compact ? 26 : 62,
              fontWeight: FontWeight.w900,
              height: 0.9,
              shadows: const [Shadow(color: Colors.black, blurRadius: 14)],
            ),
          ),
        ),
      ],
    );
  }
}

class _GlassArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height * 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(6, size.height * 0.22)
      ..shader = const LinearGradient(colors: [Color(0xFF00E8FF), Color(0xFFFF4FA3)]).createShader(rect);
    canvas.drawArc(rect, math.pi, math.pi, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Berlint extends StatelessWidget {
  const _Berlint({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A120C), Color(0xFF3A2418), Color(0xFF100C0A)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 4 : 14),
        child: Column(
          children: [
            CustomPaint(size: Size(compact ? 10 : 22, compact ? 10 : 22), painter: _StarPainter()),
            Text(
              gaugeSampleSpeed,
              style: TextStyle(color: const Color(0xFFE8B84B), fontSize: compact ? 18 : 54, fontWeight: FontWeight.w800, height: 1),
            ),
            if (!compact) ...[
            const Spacer(),
            Row(
              children: [
                _Chamfer(compact ? gaugeSampleClock : 'الساعة $gaugeSampleClock'),
                const SizedBox(width: 4),
                _Chamfer(compact ? '38.6' : gaugeSampleTrip),
                const SizedBox(width: 4),
                const _Chamfer(gaugeSampleEta),
              ],
            ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Chamfer extends StatelessWidget {
  const _Chamfer(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: ClipPath(
        clipper: _ChamferClip(),
        child: ColoredBox(
          color: const Color(0xFF2A1C10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFE8B84B), fontSize: 9, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChamferClip extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const c = 7.0;
    return Path()
      ..moveTo(c, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - c)
      ..lineTo(size.width - c, size.height)
      ..lineTo(0, size.height)
      ..lineTo(0, c)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _StarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = (i * 45 - 90) * math.pi / 180;
      final rad = i.isEven ? size.width / 2 : size.width / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * rad;
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFE8B84B));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Carbon extends StatelessWidget {
  const _Carbon({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0A0C10),
      child: CustomPaint(
        painter: _CarbonLines(),
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: CustomPaint(
              painter: _NeedlePainter(),
              child: Center(
                child: Text(
                  gaugeSampleSpeed,
                  style: TextStyle(color: const Color(0xFF00AEEF), fontSize: compact ? 16 : 28, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CarbonLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x14FFFFFF)
      ..strokeWidth = 7;
    for (var x = -size.height; x < size.width; x += 16) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NeedlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.38;
    final track = Paint()
      ..color = const Color(0xFF243040)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    final arc = Paint()
      ..color = const Color(0xFF00AEEF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.butt;
    const start = 140 * math.pi / 180;
    const sweep = 260 * math.pi / 180;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, sweep, false, track);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, sweep * 0.45, false, arc);
    final angle = start + sweep * 0.45;
    final needle = Paint()
      ..color = Colors.white
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(c, c + Offset(math.cos(angle), math.sin(angle)) * (r - 2), needle);
    canvas.drawCircle(c, 3, Paint()..color = const Color(0xFF00AEEF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Horizon extends StatelessWidget {
  const _Horizon({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF070604),
      child: Stack(
        children: [
          Center(
            child: Container(height: 2, color: const Color(0xFFFFB020)),
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 6 : 16),
            child: Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      gaugeSampleSpeed,
                      style: TextStyle(color: const Color(0xFFFFB020), fontSize: compact ? 22 : 80, fontWeight: FontWeight.w200, height: 0.9),
                    ),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(gaugeSampleClock, style: TextStyle(color: Colors.white, fontSize: 16)),
                      Text(gaugeSampleTrip, style: TextStyle(color: Color(0xFFFFB020), fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(gaugeSampleAlt, style: TextStyle(color: Color(0xFFB9A48A), fontSize: 16)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Orbit extends StatelessWidget {
  const _Orbit({required this.compact, required this.battery});
  final bool compact;
  final int battery;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF04121C),
      child: CustomPaint(
        painter: _OrbitPainter(battery: battery),
        child: Center(
          child: Text(
            gaugeSampleSpeed,
            style: TextStyle(color: Colors.white, fontSize: compact ? 22 : 48, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter({required this.battery});
  final int battery;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final base = size.shortestSide * 0.22;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFF7C5CFF);
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(c, base * i, ring);
    }
    final live = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF21E6A0);
    canvas.drawArc(Rect.fromCircle(center: c, radius: base * 2.4), -math.pi / 2, math.pi * 2 * (battery / 100), false, live);
    canvas.drawCircle(c + Offset(base * 3, 0), 3.5, Paint()..color = const Color(0xFF7C5CFF));
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) => oldDelegate.battery != battery;
}

class _Bars extends StatelessWidget {
  const _Bars({required this.compact, required this.battery});
  final bool compact;
  final int battery;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF121418),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 18, vertical: compact ? 8 : 16),
        child: Row(
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  gaugeSampleSpeed,
                  style: TextStyle(color: Colors.white, fontSize: compact ? 32 : 68, fontWeight: FontWeight.w900, letterSpacing: -1),
                ),
              ),
            ),
            SizedBox(width: compact ? 8 : 18),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Bar(label: compact ? '' : 'شحن', value: battery / 100, color: const Color(0xFF21E6A0)),
                  const SizedBox(height: 4),
                  const _Bar(label: '', value: 0.42, color: Color(0xFFFFFFFF)),
                  if (!compact) ...[
                    const SizedBox(height: 4),
                    const _Bar(label: '', value: 0.7, color: Color(0xFFFFB020)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.value, required this.color});
  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label.isNotEmpty)
          Text(label, style: const TextStyle(color: Color(0xFF9AA0A8), fontSize: 10)),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 5,
            backgroundColor: const Color(0xFF2A2E34),
            color: color,
          ),
        ),
      ],
    );
  }
}

class _Radar extends StatelessWidget {
  const _Radar({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _RadarPainter())),
          Positioned(
            left: compact ? 6 : 12,
            top: compact ? 4 : 10,
            child: Text(gaugeSampleClock, style: TextStyle(color: const Color(0xFF39FF14), fontSize: compact ? 9 : 13, fontFamily: 'monospace')),
          ),
          Positioned(
            right: compact ? 6 : 16,
            bottom: compact ? 0 : 8,
            child: Text(
              gaugeSampleSpeed,
              style: TextStyle(color: const Color(0xFF39FF14), fontSize: compact ? 28 : 64, fontWeight: FontWeight.w300, height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset.zero;
    final paint = Paint()
      ..color = const Color(0xFF39FF14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final maxR = math.min(size.width, size.height);
    for (var i = 1; i <= 3; i++) {
      canvas.drawArc(Rect.fromCircle(center: origin, radius: maxR * 0.28 * i), 0, math.pi / 2, false, paint);
    }
    final sweep = Paint()
      ..color = const Color(0x6639FF14)
      ..style = PaintingStyle.fill;
    canvas.drawArc(Rect.fromCircle(center: origin, radius: maxR * 0.7), math.pi / 8, math.pi / 6, true, sweep);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PhotoFace extends StatelessWidget {
  const _PhotoFace({required this.compact, required this.battery, required this.path, required this.scale});
  final bool compact;
  final int battery;
  final String? path;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final file = path == null ? null : File(path!);
    final ready = file != null && file.existsSync();
    return Stack(
      fit: StackFit.expand,
      children: [
        if (ready)
          Transform.scale(scale: scale, child: Image.file(file, fit: BoxFit.cover))
        else
          const ColoredBox(color: Color(0xFF10141C)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x22000000), Color(0xCC000000)],
            ),
          ),
        ),
        Center(
          child: Text(
            gaugeSampleSpeed,
            style: TextStyle(color: Colors.white, fontSize: compact ? 28 : 64, fontWeight: FontWeight.w800),
          ),
        ),
        Positioned(
          left: 8,
          bottom: 6,
          child: Text('$battery%', style: TextStyle(color: const Color(0xFF21E6A0), fontSize: compact ? 10 : 14, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
