import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

const _skinKey = 'zc_gauge_skin';
const _photoKey = 'zc_gauge_photo';

/// أشكال العداد بنفس أدوار NConnect: Vice Glass، Berlint، Carbon Sport.
/// الخلفية والرسوم أصلية. صور الثيمات الجاهزة في NConnect مش متضمنة.
class GaugeScreen extends StatefulWidget {
  const GaugeScreen({super.key, this.initial = GaugeSkin.vice, this.pickPhotoOnOpen = false});

  final GaugeSkin initial;
  final bool pickPhotoOnOpen;

  @override
  State<GaugeScreen> createState() => _GaugeScreenState();
}

enum GaugeSkin { vice, spy, sport, photo }

enum GaugeView { cluster, split, map }

class _GaugeScreenState extends State<GaugeScreen> {
  final _battery = Battery();
  GaugeSkin? _added;
  String? _photoPath;
  int? _phonePct;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _load();
    _readBattery();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) => _readBattery());
    if (widget.pickPhotoOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pickPhoto());
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_skinKey);
    final photo = prefs.getString(_photoKey);
    if (!mounted) return;
    setState(() {
      _added = GaugeSkin.values.where((skin) => skin.name == name).firstOrNull;
      _photoPath = photo;
    });
  }

  Future<void> _readBattery() async {
    try {
      final level = await _battery.batteryLevel;
      if (mounted) setState(() => _phonePct = level);
    } catch (_) {}
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    setState(() => _photoPath = file.path);
  }

  Future<void> _add(GaugeSkin skin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skinKey, skin.name);
    if (_photoPath != null) await prefs.setString(_photoKey, _photoPath!);
    if (!mounted) return;
    setState(() => _added = skin);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final phone = _phonePct == null ? '80 %' : '$_phonePct %';
    return Scaffold(
      appBar: AppBar(title: Text(lang.t('gaugeTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            lang.t('gaugeIntro'),
            style: const TextStyle(color: ZcColors.sub, height: 1.4),
          ),
          const SizedBox(height: 14),
          for (final skin in GaugeSkin.values) ...[
            _StyleCard(
              skin: skin,
              phone: phone,
              photoPath: _photoPath,
              added: _added == skin,
              onPickPhoto: _pickPhoto,
              onAdd: () => _add(skin),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class GaugePicture extends StatelessWidget {
  const GaugePicture({super.key, required this.skin, this.photoPath, this.phone = '80 %'});

  final GaugeSkin skin;
  final String? photoPath;
  final String phone;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF090B0E),
      child: _Scaled(
        child: _Stage(view: GaugeView.cluster, skin: skin, photoPath: photoPath, phone: phone),
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.skin,
    required this.phone,
    required this.photoPath,
    required this.added,
    required this.onPickPhoto,
    required this.onAdd,
  });

  final GaugeSkin skin;
  final String phone;
  final String? photoPath;
  final bool added;
  final VoidCallback onPickPhoto;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final look = lookFor(skin);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ZcColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: added ? ZcColors.gold : ZcColors.line, width: added ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(look.title, style: TextStyle(color: look.speed, fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          Text(look.note, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _Frame(
                  label: lang.t('clusterOnly'),
                  child: _Scaled(child: _Stage(view: GaugeView.cluster, skin: skin, photoPath: photoPath, phone: phone)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Frame(
                  label: lang.t('split'),
                  child: _Scaled(child: _Stage(view: GaugeView.split, skin: skin, photoPath: photoPath, phone: phone)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Frame(
            label: lang.t('mapOnly'),
            child: SizedBox(
              height: 92,
              child: _Stage(view: GaugeView.map, skin: skin, photoPath: photoPath, phone: phone),
            ),
          ),
          if (skin == GaugeSkin.photo) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onPickPhoto, child: Text(lang.t('pickPhoto'))),
          ],
          const SizedBox(height: 8),
          FilledButton(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              backgroundColor: added ? ZcColors.gold : ZcColors.red,
              foregroundColor: Colors.black,
            ),
            child: Text(added ? lang.t('added') : lang.t('add')),
          ),
        ],
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(height: 126, child: child)),
        const SizedBox(height: 4),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(color: ZcColors.sub, fontSize: 11)),
      ],
    );
  }
}

class _Scaled extends StatelessWidget {
  const _Scaled({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(width: 360, height: 200, child: child),
    );
  }
}

class _Look {
  const _Look({
    required this.title,
    required this.note,
    required this.speed,
    required this.arc,
    required this.speedSize,
    required this.bg,
    required this.chamfer,
    required this.needle,
  });

  final String title;
  final String note;
  final Color speed;
  final Color arc;
  final double speedSize;
  final List<Color> bg;
  final bool chamfer;
  final bool needle;
}

_Look lookFor(GaugeSkin skin) => switch (skin) {
      GaugeSkin.vice => const _Look(
          title: 'Vice Glass',
          note: 'سرعة كبيرة تحت، قوس زجاجي من سماوي لبينك',
          speed: Color(0xFFFF4FA3),
          arc: Color(0xFF00E8FF),
          speedSize: 54,
          bg: [Color(0xFF180E30), Color(0xFF42143E), Color(0xFF121634)],
          chamfer: false,
          needle: false,
        ),
      GaugeSkin.spy => const _Look(
          title: 'Berlint',
          note: 'سرعة دهب أعلى، كروت مقصوصة ونجمة',
          speed: Color(0xFFE8B84B),
          arc: Color(0xFFE8B84B),
          speedSize: 42,
          bg: [Color(0xFF120E16), Color(0xFF3A2418), Color(0xFF1A120C)],
          chamfer: true,
          needle: false,
        ),
      GaugeSkin.sport => const _Look(
          title: 'Carbon Sport',
          note: 'مؤشر في النص، رقم السرعة أصغر وبلون سماوي',
          speed: Color(0xFF00AEEF),
          arc: Color(0xFF00AEEF),
          speedSize: 28,
          bg: [Color(0xFF0C0E12), Color(0xFF161A20), Color(0xFF0A1014)],
          chamfer: false,
          needle: true,
        ),
      GaugeSkin.photo => const _Look(
          title: 'صورتي',
          note: 'صورتك خلفية، والعداد يفضل فوقها',
          speed: Colors.white,
          arc: Colors.white,
          speedSize: 46,
          bg: [Color(0xFF14181E), Color(0xFF14181E)],
          chamfer: false,
          needle: false,
        ),
    };

class _Stage extends StatelessWidget {
  const _Stage({required this.view, required this.skin, required this.photoPath, required this.phone});

  final GaugeView view;
  final GaugeSkin skin;
  final String? photoPath;
  final String phone;

  @override
  Widget build(BuildContext context) {
    final cluster = _Cluster(skin: skin, photoPath: photoPath, phone: phone);
    return switch (view) {
      GaugeView.cluster => cluster,
      GaugeView.split => Row(
          children: [
            const Expanded(child: _MapPane()),
            Expanded(child: cluster),
          ],
        ),
      GaugeView.map => _MapPane(badge: lookFor(skin).speed),
    };
  }
}

class _Cluster extends StatelessWidget {
  const _Cluster({required this.skin, required this.photoPath, required this.phone});

  final GaugeSkin skin;
  final String? photoPath;
  final String phone;

  @override
  Widget build(BuildContext context) {
    final look = lookFor(skin);
    final tiles = [
      ('الساعة', '10:13'),
      ('رحلة اليوم', '38.6 km'),
      ('الارتفاع', '12 m'),
      ('شحن الموبايل', phone),
      ('المسافة', '180 km'),
      ('الوصول', '1:12'),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        if (skin == GaugeSkin.photo && photoPath != null)
          Image.file(File(photoPath!), fit: BoxFit.cover)
        else
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: look.bg),
            ),
          ),
        if (skin == GaugeSkin.sport)
          CustomPaint(painter: _CarbonPainter()),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                look.title,
                style: TextStyle(color: look.speed, fontSize: 11, fontWeight: FontWeight.w800),
              ),
              Expanded(
                child: Row(
                  children: [
                    _Rail(tiles: tiles.take(3).toList(), look: look),
                    Expanded(flex: 3, child: _SpeedCore(look: look)),
                    _Rail(tiles: tiles.skip(3).toList(), look: look),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.tiles, required this.look});
  final List<(String, String)> tiles;
  final _Look look;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: 2,
      child: Column(
        children: [
          for (final tile in tiles)
            Expanded(
              child: _Card(label: tile.$1, value: tile.$2, look: look),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.label, required this.value, required this.look});
  final String label;
  final String value;
  final _Look look;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xCC100C18),
        borderRadius: look.chamfer ? null : BorderRadius.circular(6),
        border: Border.all(color: look.speed.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFB9C4D4), fontSize: 8)),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
    if (!look.chamfer) return box;
    return ClipPath(clipper: _ChamferClipper(), child: box);
  }
}

class _ChamferClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const c = 8.0;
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

class _SpeedCore extends StatelessWidget {
  const _SpeedCore({required this.look});
  final _Look look;

  @override
  Widget build(BuildContext context) {
    final number = Text(
      '86',
      style: TextStyle(color: look.speed, fontSize: look.speedSize, fontWeight: FontWeight.w900, height: 0.9),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(painter: _ArcPainter(look: look), child: const SizedBox.expand()),
        if (look.needle)
          number
        else
          Align(
            alignment: look.speedSize > 48 ? const Alignment(0, 0.35) : const Alignment(0, -0.15),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                number,
                Text('km/h', style: TextStyle(color: look.speed.withValues(alpha: 0.85), fontSize: 10)),
              ],
            ),
          ),
      ],
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.look});
  final _Look look;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.56);
    final r = math.min(size.width, size.height) * 0.42;
    const start = 145 * math.pi / 180;
    const sweep = 250 * math.pi / 180;
    final filled = sweep * 0.45;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = look.needle ? 8 : 7
      ..strokeCap = StrokeCap.butt;
    arc.color = Colors.white24;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, sweep, false, arc);
    arc.color = look.arc;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, filled, false, arc);
    if (look.needle) {
      final angle = start + filled;
      final needle = Paint()
        ..color = look.speed
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c, c + Offset(math.cos(angle), math.sin(angle)) * (r - 4), needle);
      canvas.drawCircle(c, 4, Paint()..color = look.speed);
    }
    if (look.chamfer) {
      final star = Path();
      for (var i = 0; i < 8; i++) {
        final a = (i * 45 - 90) * math.pi / 180;
        final rad = i.isEven ? 7.0 : 3.0;
        final p = Offset(c.dx, c.dy - r - 10) + Offset(math.cos(a), math.sin(a)) * rad;
        if (i == 0) {
          star.moveTo(p.dx, p.dy);
        } else {
          star.lineTo(p.dx, p.dy);
        }
      }
      star.close();
      canvas.drawPath(star, Paint()..color = look.speed);
    }
  }

  @override
  bool shouldRepaint(covariant _ArcPainter oldDelegate) => oldDelegate.look.speed != look.speed;
}

class _CarbonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 8;
    for (var x = -size.height; x < size.width; x += 18) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MapPane extends StatelessWidget {
  const _MapPane({this.badge});
  final Color? badge;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF101820)),
        CustomPaint(painter: _RoadPainter(color: badge ?? const Color(0xFF00AEEF))),
        const Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: EdgeInsets.all(8),
            child: Text('الخريطة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ),
        if (badge != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('86', style: TextStyle(color: badge, fontSize: 28, fontWeight: FontWeight.w900)),
            ),
          ),
      ],
    );
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 22) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    final road = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(size.width * 0.2, size.height * 0.8)
      ..quadraticBezierTo(size.width * 0.45, size.height * 0.2, size.width * 0.8, size.height * 0.4);
    canvas.drawPath(path, road);
  }

  @override
  bool shouldRepaint(covariant _RoadPainter oldDelegate) => oldDelegate.color != color;
}
