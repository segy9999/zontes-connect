import 'package:flutter/material.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/dashboard/gauge_faces.dart';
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(compact ? 14 : 22),
          border: Border.all(color: selected ? ZcColors.cyan : ZcColors.line, width: selected ? 1.6 : 1),
          boxShadow: selected ? [BoxShadow(color: ZcColors.blue.withValues(alpha: 0.45), blurRadius: 16)] : const [],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(compact ? 13 : 21),
          child: Stack(
            fit: StackFit.expand,
            children: [
              gaugeFace(
                style: style,
                compact: compact,
                battery: ScooterRemote.phoneBattery,
                tyreFront: ScooterRemote.tyreFront,
                tyreRear: ScooterRemote.tyreRear,
                photoPath: photoPath,
                photoScale: photoScale,
              ),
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
}
