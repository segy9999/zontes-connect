import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/platform/ride_place.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
import 'package:zontes_connect/services/scooter_remote.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/scan/qr_scan_screen.dart';

/// أوامر القفل على بلوتوث، بعد مسح QR بتاع SET › Information.
class BikeControlScreen extends StatefulWidget {
  const BikeControlScreen({super.key, required this.client, required this.store});

  final BikeControlClient client;
  final CredentialsStore store;

  @override
  State<BikeControlScreen> createState() => _BikeControlScreenState();
}

class _BikeControlScreenState extends State<BikeControlScreen> {
  String? _qr;
  String? _volts;
  String? _busy;
  String? _lit;
  final _pin = TextEditingController(text: NConnectZontesConstants.knownBluetoothPin);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final saved = await widget.store.loadBikeQr();
    final pin = await widget.store.loadPin();
    if (!mounted) return;
    setState(() {
      _qr = saved;
      if (pin != null && pin.isNotEmpty) _pin.text = pin;
    });
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScanScreen(
          title: 'QR التحكم · E368',
          hint: 'SET ثم Setting ثم Information. ده كود فتح وقفل السكوتر على البلوتوث، مش كود الشاشة الرئيسية.',
        ),
      ),
    );
    if (raw == null || !mounted) return;
    if (ZontesIdentity.parse(raw) == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t('badQr'))));
      return;
    }
    await widget.store.saveBikeQr(raw);
    setState(() => _qr = raw);
  }

  Future<bool> _send(Future<void> Function() action, String label, {bool park = false}) async {
    final qr = _qr;
    final lang = ZcLang.of(context);
    if (qr == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('scanFirst'))));
      return false;
    }
    final pin = _pin.text.trim();
    if (pin.length == 6) await widget.client.rememberPin(pin);
    try {
      await widget.client.pairFromQrPayload(qr, pin6: pin);
      await action();
    } on BikeCommandException catch (error) {
      if (!mounted) return false;
      if (error.code == 'rejected') {
        final next = await _askPin(lang);
        if (next != null) {
          _pin.text = next;
          await widget.client.rememberPin(next);
        }
      }
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t(error.code))));
      return false;
    }
    if (park) {
      final spot = await rememberParking();
      if (mounted) {
        final scope = context.dependOnInheritedWidgetOfExactType<RemoteScope>()?.notifier;
        if (scope != null && spot != null) scope.showParking(spot);
      }
    }
    if (!mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
    return true;
  }

  Future<void> _markPower(String id, Future<void> Function() action, String label, {bool park = false}) async {
    setState(() => _busy = id);
    final ok = await _send(action, label, park: park);
    if (!mounted) return;
    setState(() {
      _busy = null;
      if (ok) _lit = id;
    });
  }

  Future<String?> _askPin(ZcLang lang) {
    final field = TextEditingController(text: _pin.text);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ZcColors.card,
        title: Text(lang.t('pinTitle')),
        content: TextField(
          controller: field,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(hintText: lang.t('pinHint')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, field.text.trim().length == 6 ? field.text.trim() : null),
            child: Text(lang.t('pinSave')),
          ),
        ],
      ),
    );
  }

  Future<void> _light(int mode, int red, int green, int blue) async {
    await _send(() => widget.client.setAccentLight(mode, red, green, blue), ZcLang.of(context).t('cmdSent'));
  }

  String _voltLabel(ZcLang lang) {
    final raw = _volts;
    if (raw == null) return lang.t('voltTap');
    if (raw == 'none') return lang.t('voltNone');
    final value = double.tryParse(raw);
    if (value == null) return lang.t('voltTap');
    return '$raw V · ${value >= 12 ? lang.t('voltGood') : lang.t('voltWeak')}';
  }

  Future<void> _measure() async {
    final lang = ZcLang.of(context);
    try {
      final qr = _qr;
      if (qr == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('scanFirst'))));
        return;
      }
      await widget.client.pairFromQrPayload(qr, pin6: _pin.text.trim());
      final value = await widget.client.readPackVoltage();
      if (!mounted) return;
      setState(() => _volts = value?.toStringAsFixed(1) ?? 'none');
      final remote = context.dependOnInheritedWidgetOfExactType<RemoteScope>()?.notifier;
      if (remote != null) remote.showPackVolts(value);
    } on BikeCommandException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t(error.code))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final linked = _qr != null;
    final actions = [
      ('on', Icons.power_settings_new_rounded, ZcColors.cyan, lang.t('powerOn'), lang.t('powerOnSub'), () => _markPower('on', widget.client.unlock, lang.t('powerOnDone'))),
      ('off', Icons.power_settings_new_rounded, ZcColors.red, lang.t('powerOff'), lang.t('powerOffSub'), () => _markPower('off', widget.client.lock, lang.t('powerOffDone'), park: true)),
      ('tank', Icons.local_gas_station_rounded, ZcColors.orange, lang.t('openTank'), lang.t('fuelTank'), () async { await _send(widget.client.openFuelCap, lang.t('sentTank')); }),
      ('trunk', Icons.inventory_2_outlined, ZcColors.purple, lang.t('openTrunk'), lang.t('storageBox'), () async { await _send(widget.client.openTrunk, lang.t('sentTrunk')); }),
    ];
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('bikeTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(lang.t('bikeHint'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
          const SizedBox(height: 14),
          if (_lit != null || _busy == 'on' || _busy == 'off') ...[
            _PowerMark(on: _busy == 'on' || (_busy == null && _lit == 'on'), busy: _busy == 'on' || _busy == 'off'),
            const SizedBox(height: 12),
          ],
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              for (final action in actions)
                _LockCard(
                  icon: action.$2,
                  color: action.$3,
                  title: action.$4,
                  subtitle: _busy == action.$1
                      ? lang.t(action.$1 == 'off' ? 'stopping' : 'starting')
                      : _lit == action.$1
                          ? lang.t(action.$1 == 'on' ? 'powerOnDone' : 'powerOffDone')
                          : action.$5,
                  marked: _lit == action.$1,
                  busy: _busy == action.$1,
                  onTap: action.$6,
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 108,
            child: _LockCard(
              icon: Icons.campaign_rounded,
              color: ZcColors.gold,
              title: lang.t('findScooter'),
              subtitle: lang.t('findSub'),
              onTap: () => _send(widget.client.findInParkingLot, lang.t('sentFind')),
            ),
          ),
          const SizedBox(height: 16),
          Text(lang.t('lightsTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _LightDot(const Color(0xFFFF2D2D), lang.t('lightRed'), () => _light(1, 255, 0, 0)),
              _LightDot(const Color(0xFF21E6A0), lang.t('lightGreen'), () => _light(1, 0, 255, 0)),
              _LightDot(const Color(0xFF1C8CFF), lang.t('lightBlue'), () => _light(1, 0, 100, 255)),
              _LightDot(const Color(0xFFF5C451), lang.t('lightYellow'), () => _light(1, 255, 230, 0)),
              _LightDot(Colors.white, lang.t('lightWhite'), () => _light(1, 255, 255, 255)),
              _LightChip(lang.t('lightRainbow'), () => _light(5, 0, 0, 0)),
              _LightChip(lang.t('lightBreath'), () => _light(2, 255, 0, 0)),
              _LightChip(lang.t('lightOff'), () => _light(0, 0, 0, 0)),
            ],
          ),
          const SizedBox(height: 16),
          ListTile(
            tileColor: ZcColors.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: ZcColors.line)),
            leading: const Icon(Icons.battery_charging_full_rounded, color: ZcColors.gold),
            title: Text(lang.t('voltTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            subtitle: Text(_voltLabel(lang), style: const TextStyle(color: ZcColors.sub)),
            onTap: _measure,
          ),
          const SizedBox(height: 16),
          Text(lang.t('pinTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(
            controller: _pin,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              hintText: lang.t('pinHint'),
              filled: true,
              fillColor: ZcColors.card,
              counterStyle: const TextStyle(color: ZcColors.sub),
            ),
          ),
          const SizedBox(height: 14),
          Text(linked ? lang.t('qrReady') : lang.t('qrMissing'), style: TextStyle(color: linked ? ZcColors.ok : ZcColors.gold)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _scan, child: Text(linked ? lang.t('changeQr') : lang.t('scanControl'))),
        ],
      ),
    );
  }
}

class _LightDot extends StatelessWidget {
  const _LightDot(this.color, this.label, this.onTap);

  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 10)]),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: ZcColors.sub, fontSize: 10)),
        ],
      ),
    );
  }
}

class _LightChip extends StatelessWidget {
  const _LightChip(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label),
      backgroundColor: ZcColors.card,
      side: const BorderSide(color: ZcColors.line),
      labelStyle: const TextStyle(color: Colors.white),
      onPressed: onTap,
    );
  }
}

class _PowerMark extends StatelessWidget {
  const _PowerMark({required this.on, required this.busy});

  final bool on;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final color = busy ? ZcColors.orange : (on ? ZcColors.ok : ZcColors.red);
    final label = busy ? lang.t(on ? 'starting' : 'stopping') : lang.t(on ? 'powerLive' : 'powerOffDone');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 1.6),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.4, color: color))
          else
            Icon(on ? Icons.check_circle_rounded : Icons.power_settings_new_rounded, color: color, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 16))),
        ],
      ),
    );
  }
}

class _LockCard extends StatelessWidget {
  const _LockCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.marked = false,
    this.busy = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool marked;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color, color.withValues(alpha: 0.25)],
            ),
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 16)],
          ),
          child: Padding(
            padding: const EdgeInsets.all(1.6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF071426),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: color))
                  else
                    Icon(marked ? Icons.check_circle_rounded : icon, color: marked ? ZcColors.ok : color, size: 36, shadows: [Shadow(color: marked ? ZcColors.ok : color, blurRadius: 16)]),
                  const SizedBox(height: 10),
                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: marked ? ZcColors.ok : ZcColors.sub, fontSize: 11, fontWeight: marked ? FontWeight.w800 : FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
