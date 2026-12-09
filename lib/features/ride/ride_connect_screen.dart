import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/models/wifi_credentials.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/protocol/zontes_link_session.dart';
import 'package:zontes_connect/core/qr/wifi_qr_parser.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_photos.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/scan/qr_scan_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

Future<void> openIosWifiSettings() async {
  for (final raw in ['App-Prefs:WIFI', 'App-Prefs:root=WIFI', 'prefs:root=WIFI']) {
    final uri = Uri.parse(raw);
    if (await canLaunchUrl(uri) && await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  }
}

class RideConnectScreen extends StatefulWidget {
  const RideConnectScreen({super.key, required this.store});

  final CredentialsStore store;

  @override
  State<RideConnectScreen> createState() => _RideConnectScreenState();
}

class _RideConnectScreenState extends State<RideConnectScreen> {
  final _parser = WifiQrParser();
  StreamSubscription<LinkStep>? _steps;
  LinkStep? _step;
  var _layout = 'split';
  String? _ssid;
  String? _destination;

  @override
  void initState() {
    super.initState();
    _step = zontesLink.lastStep;
    _ssid = CredentialsStore.cachedWifi?.ssid;
    _steps = zontesLink.steps.listen((step) {
      if (mounted) setState(() => _step = step);
    });
    if (!zontesLink.linked) unawaited(startSavedDashLink());
    unawaited(_loadSaved());
    unawaited(_loadLayout());
    unawaited(_loadDestination());
  }

  Future<void> _loadDestination() async {
    final saved = await loadDashDestination();
    if (mounted) setState(() => _destination = saved?.name);
  }

  Future<void> _loadLayout() async {
    final saved = await loadDashLayout();
    if (mounted) setState(() => _layout = saved);
  }

  Future<void> _setLayout(String layout) async {
    setState(() => _layout = layout);
    await setDashLayout(layout);
  }

  Future<void> _clearDestination() async {
    await setDashDestination(null);
    if (mounted) setState(() => _destination = null);
  }

  Future<void> _pickDestination() async {
    final lang = ZcLang.of(context);
    final query = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.t('destPick')),
        content: TextField(
          controller: query,
          autofocus: true,
          decoration: InputDecoration(hintText: lang.t('destSearch')),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(lang.t('destClear'))),
          FilledButton(onPressed: () => Navigator.pop(context, query.text), child: Text(lang.t('destGo'))),
        ],
      ),
    );
    query.dispose();
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || !mounted) return;
    final places = await searchDashPlaces(trimmed);
    if (!mounted) return;
    if (places.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('destEmpty'))));
      return;
    }
    final picked = places.length == 1
        ? places.first
        : await showModalBottomSheet<DashPlace>(
            context: context,
            builder: (context) => SafeArea(
              child: ListView(
                children: [
                  for (final place in places)
                    ListTile(
                      title: Text(place.name),
                      onTap: () => Navigator.pop(context, place),
                    ),
                ],
              ),
            ),
          );
    if (picked == null || !mounted) return;
    await setDashDestination(DashDestination(picked.name, picked.latitude, picked.longitude));
    if (!mounted) return;
    setState(() => _destination = picked.name);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('destSet'))));
  }

  Future<void> _loadSaved() async {
    final saved = await widget.store.loadWifi();
    if (!mounted) return;
    setState(() => _ssid = saved?.ssid);
    if (saved != null && !zontesLink.linked && !zontesLink.connecting) {
      unawaited(zontesLink.connect(saved));
    }
  }

  @override
  void dispose() {
    _steps?.cancel();
    super.dispose();
  }

  Future<void> _pickDashPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1920, imageQuality: 85);
    if (file == null || !mounted) return;
    await RemoteScope.of(context).setPhoto(file.path);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t('ridePhotoSet'))));
  }

  Future<void> _disconnect() async {
    await zontesLink.close();
    if (mounted) setState(() {});
  }

  Future<void> _connectSaved() async {
    final creds = await widget.store.loadWifi();
    if (creds == null) {
      await _scanAndConnect();
      return;
    }
    await _run(creds);
  }

  Future<void> _scanAndConnect() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScanScreen(
          title: 'QR شاشة E368',
          hint: 'امسح كود الشاشة الرئيسية. ده كار بلاي والخريطة وشكل العداد. لو ظاهر كودان اختَر iOS.',
        ),
      ),
    );
    if (raw == null || !mounted) return;

    final creds = _parser.parse(raw);
    if (creds == null) {
      final lockCode = ZontesIdentity.parse(raw) != null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lockCode
                ? 'ده كود الفتح والقفل. كار بلاي من كود الشاشة الرئيسية.'
                : 'الكود ده مش فيه اسم شبكة الشاشة.',
          ),
        ),
      );
      return;
    }

    await widget.store.saveWifi(creds);
    await Clipboard.setData(ClipboardData(text: creds.password));
    if (!mounted) return;
    setState(() => _ssid = creds.ssid);
    if (Platform.isIOS) {
      unawaited(_run(creds));
      await openIosWifiSettings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ادخل شبكة ${creds.ssid} من الواي فاي. الباسورد ${creds.password} واتسجل. كار بلاي بيبدأ من شاشة السكوتر بعد الاتصال.')),
      );
      return;
    }
    await _run(creds);
  }

  Future<void> _run(ZontesDashWifiCredentials creds) async {
    setState(() => _ssid = creds.ssid);
    if (zontesLink.linked) return;
    await zontesLink.connect(creds);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    final photo = remote.photoPath;
    final linked = zontesLink.linked;
    final busy = !linked && zontesLink.connecting;
    return Scaffold(
      appBar: AppBar(title: Text(lang.t('rideTitle'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ZcPhotoBanner(
              asset: ZcPhotos.qr,
              title: lang.t('dashLink'),
              subtitle: _ssid == null ? lang.t('rideFirst') : '${lang.t('rideSaved')} $_ssid',
            ),
            const SizedBox(height: 12),
            if (_ssid != null) ...[
              const SizedBox(height: 10),
              Text(lang.t('carplayReady'), style: const TextStyle(color: ZcColors.gold, height: 1.35)),
            ],
            if (_step != null && _step!.message != 'carplayReady') ...[
              const SizedBox(height: 10),
              Text(_step!.message, style: const TextStyle(color: ZcColors.sub)),
            ],
            const SizedBox(height: 8),
            Text(lang.t('rideStay'), style: const TextStyle(color: ZcColors.sub, height: 1.35)),
            const SizedBox(height: 18),
            if (linked)
              FilledButton.icon(
                onPressed: _disconnect,
                icon: const Icon(Icons.link_off),
                label: Text(lang.t('rideDisconnect')),
              )
            else
              FilledButton.icon(
                onPressed: busy ? null : (_ssid == null ? _scanAndConnect : _connectSaved),
                icon: Icon(_ssid == null ? Icons.qr_code_2 : Icons.wifi_tethering),
                label: Text(
                  busy
                      ? lang.t('scanning')
                      : _ssid == null
                          ? lang.t('scanFirstBtn')
                          : lang.t('connect'),
                ),
              ),
            if (_ssid != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy ? null : _scanAndConnect,
                child: Text(lang.t('rescan')),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final copied = lang.t('copied');
                final creds = await widget.store.loadWifi();
                if (creds == null || !mounted) return;
                await Clipboard.setData(ClipboardData(text: creds.password));
                if (!mounted) return;
                messenger.showSnackBar(SnackBar(content: Text(copied)));
              },
              child: Text(lang.t('copyPass')),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _layoutButton(lang.t('dashMapOnly'), 'map')),
                const SizedBox(width: 8),
                Expanded(child: _layoutButton(lang.t('dashGauge'), 'gauge')),
                const SizedBox(width: 8),
                Expanded(child: _layoutButton(lang.t('dashSplit'), 'split')),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickDestination,
              icon: const Icon(Icons.place_outlined),
              label: Text(_destination == null ? lang.t('destPick') : _destination!),
            ),
            if (_destination != null)
              TextButton(onPressed: _clearDestination, child: Text(lang.t('destClear'))),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickDashPhoto,
              icon: const Icon(Icons.photo_outlined),
              label: Text(lang.t('ridePhoto')),
            ),
            if (photo != null && File(photo).existsSync()) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(height: 96, width: double.infinity, child: Image.file(File(photo), fit: BoxFit.cover)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _layoutButton(String label, String value) {
    final selected = _layout == value;
    return OutlinedButton(
      onPressed: () => _setLayout(value),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? Colors.black : Colors.white,
        backgroundColor: selected ? ZcColors.cyan : Colors.transparent,
        side: BorderSide(color: selected ? ZcColors.cyan : ZcColors.line),
      ),
      child: Text(label),
    );
  }
}
