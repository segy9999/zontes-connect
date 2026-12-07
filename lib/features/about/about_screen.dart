import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(lang.t('aboutTitle'))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lang.t('aboutBody'), style: const TextStyle(color: ZcColors.sub, fontSize: 16)),
            const SizedBox(height: 14),
            const Text(
              'neuro codeing',
              style: TextStyle(
                color: ZcColors.text,
                fontSize: 36,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            const Text('E368', style: TextStyle(color: ZcColors.red, fontWeight: FontWeight.w800, letterSpacing: 2)),
          ],
        ),
      ),
    );
  }
}
