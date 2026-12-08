import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const version = '0.1.0';
  static const buildNumber = '1';

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(lang.t('navAbout'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 26),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF12325F), Color(0xFF0A1733), Color(0xFF160E32)],
            ),
            border: Border.all(color: const Color(0xFF3D8CFF).withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(color: ZcColors.blue.withValues(alpha: 0.28), blurRadius: 28, offset: const Offset(0, 12)),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(colors: [Color(0xFF1C8CFF), Color(0xFF07111C)]),
                  border: Border.all(color: ZcColors.cyan, width: 2),
                  boxShadow: [BoxShadow(color: ZcColors.cyan.withValues(alpha: 0.45), blurRadius: 18)],
                ),
                child: const Text('N', style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 16),
              const Text(
                'neuro codeing',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 0.2),
              ),
              const SizedBox(height: 6),
              Text(lang.t('aboutRole'), style: const TextStyle(color: ZcColors.cyan, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                ),
                child: const Text('ZONTES  E368', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
              ),
              const SizedBox(height: 16),
              Text(
                lang.t('aboutAuthor'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ZcColors.gold,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  shadows: [Shadow(color: ZcColors.gold.withValues(alpha: 0.55), blurRadius: 12)],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(lang.t('aboutLead'), style: const TextStyle(color: ZcColors.sub, height: 1.45, fontSize: 14)),
        const SizedBox(height: 14),
        _InfoRow(label: lang.t('versionLabel'), value: '$version  ($buildNumber)'),
        const SizedBox(height: 10),
        _InfoRow(label: lang.t('platformLabel'), value: lang.t('platformValue')),
        const SizedBox(height: 10),
        _InfoRow(label: lang.t('aboutBody'), value: 'neuro codeing'),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1730),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1B4E86)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: ZcColors.sub, fontSize: 13))),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
