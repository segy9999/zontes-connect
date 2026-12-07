import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return ListenableBuilder(
      listenable: remote,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(lang.t('navHistory'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(lang.t('historyEmptyBody'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
            const SizedBox(height: 18),
            if (remote.rides.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: ZcColors.card,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: ZcColors.line),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.history_rounded, color: ZcColors.cyan, size: 36),
                    const SizedBox(height: 10),
                    Text(lang.t('historyEmpty'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ],
                ),
              )
            else
              for (final ride in remote.rides)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: ZcColors.card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: ZcColors.blue.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.timer_outlined, color: ZcColors.cyan),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(lang.t('rideLogged'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                              Text(_when(ride.start), style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
                            ],
                          ),
                        ),
                        Text('${ride.seconds}s', style: const TextStyle(color: ZcColors.cyan, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

String _when(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '${time.day}/${time.month} $hour:$minute';
}
