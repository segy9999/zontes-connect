import 'package:flutter/material.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

abstract final class ZcPhotos {
  static const scooter = 'assets/icons/icon_scooter.jpg';
  static const hero = 'assets/landing/hero.jpg';
  static const splash = 'assets/landing/splash.jpg';
  static const stage = 'assets/landing/back.png';
  static const gauge = 'assets/icons/icon_gauge.jpg';
  static const qr = 'assets/icons/icon_qr.jpg';
  static const lock = 'assets/icons/icon_lock.jpg';
  static const trunk = 'assets/icons/icon_trunk.jpg';
  static const fuel = 'assets/icons/icon_fuel.jpg';
  static const map = 'assets/icons/icon_map.jpg';
  static const camera = 'assets/icons/icon_camera.jpg';
  static const phone = 'assets/icons/icon_phone.jpg';
  static const powerOn = 'assets/icons/icon_power_on.jpg';
  static const powerOff = 'assets/icons/icon_power_off.jpg';
}

class ZcPhotoCard extends StatelessWidget {
  const ZcPhotoCard({
    super.key,
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String asset;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF14161A),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: Image.asset(asset, fit: BoxFit.cover)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: ZcColors.text, fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ZcPhotoBanner extends StatelessWidget {
  const ZcPhotoBanner({super.key, required this.asset, required this.title, required this.subtitle});

  final String asset;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 168,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(asset, fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x22000000), Color(0xE6090B0E)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(color: Color(0xFFE7E9EE), height: 1.35)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
