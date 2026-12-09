import 'dart:async';

import 'package:flutter/material.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/maps/saved_places.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/map/google_dest_screen.dart';

/// بطاقة واحدة: حالة الشاشة + الوجهة + وقت الطريق. نفس الشكل على الرئيسية وشاشة الربط.
class RidePulse extends StatefulWidget {
  const RidePulse({super.key, this.onOpen});

  /// فتح شاشة ربط الشاشة. البطاقة نفسها ما تستوردش الشاشة عشان ما يحصلش استيراد دائري.
  final Future<void> Function()? onOpen;

  @override
  State<RidePulse> createState() => _RidePulseState();
}

class _RidePulseState extends State<RidePulse> {
  StreamSubscription<LinkStep>? _steps;
  LinkStep? _step;
  String? _destination;
  String? _route;

  @override
  void initState() {
    super.initState();
    _step = zontesLink.lastStep;
    _steps = zontesLink.steps.listen((step) {
      if (mounted) setState(() => _step = step);
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    final dest = await loadDashDestination();
    final route = await loadDashRouteLine();
    if (!mounted) return;
    setState(() {
      _destination = dest?.name;
      _route = route;
    });
  }

  @override
  void dispose() {
    _steps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final linked = zontesLink.linked;
    final busy = zontesLink.connecting;
    final phase = _step?.phase;
    final (status, color) = switch (phase) {
      LinkPhase.linked => (lang.t('connected'), ZcColors.ok),
      LinkPhase.failed => (lang.t('linkError'), ZcColors.red),
      LinkPhase.idle || null => (linked ? lang.t('connected') : lang.t('ridePulseOff'), linked ? ZcColors.ok : ZcColors.sub),
      _ => (busy || phase == LinkPhase.waitingDash || phase == LinkPhase.waitingAck ? lang.t('ridePulseWait') : lang.t('connecting'), ZcColors.orange),
    };
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onOpen == null
            ? null
            : () async {
                await widget.onOpen!();
                await _load();
              },
        child: Ink(
          decoration: BoxDecoration(
            color: const Color(0xE6071426),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.7)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(status, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(
                        _destination == null ? lang.t('destPick') : _destination!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                      if (_route != null)
                        Text(_route!, style: const TextStyle(color: ZcColors.cyan, fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: lang.t('gmapTitle'),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const GoogleDestScreen(switchToMapLayout: false)),
                    );
                    await _load();
                  },
                  icon: const Icon(Icons.place_rounded, color: ZcColors.cyan),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
