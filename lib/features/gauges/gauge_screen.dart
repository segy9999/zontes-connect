import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/dashboard/gauge_faces.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

String _tileKey(String id) {
  return switch (id) {
    'phone' => 'tilePhone',
    'tyreF' => 'tileFront',
    'tyreR' => 'tileRear',
    'volts' => 'tileVolts',
    'temp' => 'tileTemp',
    'clock' => 'tileClock',
    _ => id,
  };
}

class GaugeScreen extends StatelessWidget {
  const GaugeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('gaugeTitle'))),
      body: ListenableBuilder(
        listenable: remote,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(lang.t('gaugeIntro'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
              const SizedBox(height: 10),
              Text(lang.t('gaugeTiles'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in ScooterRemote.gaugeTileIds)
                    FilterChip(
                      label: Text(lang.t(_tileKey(id))),
                      selected: remote.tiles.contains(id),
                      onSelected: (_) => remote.toggleTile(id),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: remote.refreshWeather,
                icon: const Icon(Icons.thermostat_rounded),
                label: Text(remote.airTemp == null ? lang.t('weatherRefresh') : '${lang.t('weatherRefresh')} ${remote.airTemp}°'),
              ),
              const SizedBox(height: 14),
              for (final style in DashStyle.values) ...[
                _ThemeCard(style: style, selected: remote.dash == style, remote: remote),
                const SizedBox(height: 14),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.style, required this.selected, required this.remote});

  final DashStyle style;
  final bool selected;
  final ScooterRemote remote;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final info = _info(style);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ZcColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: selected ? ZcColors.gold : ZcColors.line, width: selected ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(info.$1, style: TextStyle(color: info.$3, fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          Text(info.$2, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 168,
              child: gaugeFace(
                style: style,
                compact: false,
                battery: ScooterRemote.phoneBattery,
                tyreFront: ScooterRemote.tyreFront,
                tyreRear: ScooterRemote.tyreRear,
                photoPath: remote.photoPath,
                photoScale: remote.photoScale,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 72,
            child: Row(
              children: [
                Expanded(child: _Mini(label: lang.t('split'), child: _Split(style: style, remote: remote))),
                const SizedBox(width: 8),
                Expanded(child: _Mini(label: lang.t('mapOnly'), child: const _MapOnly())),
              ],
            ),
          ),
          if (style == DashStyle.photo) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final file = await ImagePicker().pickImage(source: ImageSource.gallery);
                if (file == null) return;
                await remote.setPhoto(file.path);
              },
              child: Text(lang.t('pickPhoto')),
            ),
          ],
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => remote.setDash(style),
            style: FilledButton.styleFrom(
              backgroundColor: selected ? ZcColors.gold : ZcColors.red,
              foregroundColor: Colors.black,
            ),
            child: Text(selected ? lang.t('added') : lang.t('add')),
          ),
        ],
      ),
    );
  }

  (String, String, Color) _info(DashStyle style) {
    return switch (style) {
      DashStyle.vice => ('Vice Glass', 'غروب نيون ونخل، والسرعة تحت بقوس زجاجي', const Color(0xFFFF4FA3)),
      DashStyle.night => ('Night', 'ليل دارك، انعكاس سماوي وبنفسجي على الأرض', const Color(0xFF7AD7FF)),
      DashStyle.amber => ('Amber', 'طريق ساحلي دهبي، والسرعة تحت', const Color(0xFFE8B84B)),
      DashStyle.shore => ('Shore', 'بحر سماوي ورصيف، والسرعة تحت', const Color(0xFF3EF0E0)),
      DashStyle.berlint => ('Berlint', 'السرعة فوق بالدهب، وبطاقات مقصوصة ونجمة', const Color(0xFFE8B84B)),
      DashStyle.carbon => ('Carbon Sport', 'مؤشر في النص، ورقم السرعة صغير سماوي', const Color(0xFF00AEEF)),
      DashStyle.horizon => ('Horizon', 'خط الأفق في النص، السرعة على الشمال', const Color(0xFFFFB020)),
      DashStyle.orbit => ('Orbit', 'ثلاث مدارات، والسرعة في القلب', const Color(0xFF7C5CFF)),
      DashStyle.bars => ('Bars', 'رقم طويل وأعمدة أفقية، من غير دائرة', const Color(0xFFFFFFFF)),
      DashStyle.radar => ('Radar', 'ربع دائرة فوسفور أخضر، والسرعة تحت يمين', const Color(0xFF39FF14)),
      DashStyle.photo => ('صورتي', 'صورتك خلفية، والرقم يفضل فوقها', Colors.white),
    };
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: child)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: ZcColors.sub, fontSize: 10)),
      ],
    );
  }
}

class _Split extends StatelessWidget {
  const _Split({required this.style, required this.remote});
  final DashStyle style;
  final ScooterRemote remote;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: ColoredBox(color: Color(0xFF101820), child: CustomPaint(painter: _Road()))),
        Expanded(
          child: gaugeFace(
            style: style,
            compact: true,
            battery: ScooterRemote.phoneBattery,
            tyreFront: ScooterRemote.tyreFront,
            tyreRear: ScooterRemote.tyreRear,
            photoPath: remote.photoPath,
            photoScale: remote.photoScale,
          ),
        ),
      ],
    );
  }
}

class _MapOnly extends StatelessWidget {
  const _MapOnly();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF101820),
      child: CustomPaint(painter: _Road()),
    );
  }
}

class _Road extends CustomPainter {
  const _Road();

  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = const Color(0xFF00E8FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final path = Path()
      ..moveTo(size.width * 0.2, size.height * 0.8)
      ..quadraticBezierTo(size.width * 0.5, size.height * 0.1, size.width * 0.85, size.height * 0.45);
    canvas.drawPath(path, road);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
