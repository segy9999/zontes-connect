import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Text(lang.t('navAbout'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF10284A), Color(0xFF1A1038)],
            ),
            border: Border.all(color: ZcColors.cyan.withValues(alpha: 0.45)),
            boxShadow: [BoxShadow(color: ZcColors.blue.withValues(alpha: 0.28), blurRadius: 24)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, color: ZcColors.cyan, size: 28),
              const SizedBox(height: 14),
              Text(lang.t('aboutBody'), style: const TextStyle(color: ZcColors.sub, fontSize: 16)),
              const SizedBox(height: 12),
              const Text(
                'neuro codeing',
                style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text('E368', style: TextStyle(color: ZcColors.cyan, fontWeight: FontWeight.w800, letterSpacing: 2)),
            ],
          ),
        ),
      ],
    );
  }
}
