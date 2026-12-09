import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/maps/google_maps_link.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

/// زي NConnect: افتح خرائط Google على الموبايل، اختار الوجهة، تتظبط على الشاشة مباشرة.
class GoogleDestScreen extends StatefulWidget {
  const GoogleDestScreen({super.key, this.switchToMapLayout = true});

  final bool switchToMapLayout;

  @override
  State<GoogleDestScreen> createState() => _GoogleDestScreenState();
}

class _GoogleDestScreenState extends State<GoogleDestScreen> with WidgetsBindingObserver {
  final _query = TextEditingController();
  final _link = TextEditingController();
  var _busy = false;
  String? _destination;
  String? _hint;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadSaved());
      // على الآيفون: افتح تطبيق خرائط Google فور اختيار الخريطة، زي NConnect.
      unawaited(_openGoogleMaps());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _query.dispose();
    _link.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_applyClipboard());
    }
  }

  Future<void> _loadSaved() async {
    final saved = await loadDashDestination();
    if (!mounted || saved == null) return;
    setState(() => _destination = saved.name);
  }

  Future<void> _openGoogleMaps() async {
    final lang = ZcLang.of(context);
    Position? here;
    try {
      here = await Geolocator.getLastKnownPosition();
    } catch (_) {}
    final schemes = <Uri>[
      if (here != null)
        Uri.parse('comgooglemaps://?center=${here.latitude},${here.longitude}&zoom=15'),
      Uri.parse('comgooglemaps://'),
      if (here != null)
        Uri.parse('https://www.google.com/maps/@${here.latitude},${here.longitude},15z'),
      Uri.parse('https://www.google.com/maps'),
    ];
    for (final uri in schemes) {
      try {
        if (await canLaunchUrl(uri) && await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          if (mounted) setState(() => _hint = lang.t('gmapShareHint'));
          return;
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _hint = lang.t('gmapOpenFail'));
  }

  Future<void> _applyClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    final place = parseGoogleMapsLink(text);
    if (place == null) return;
    _link.text = text;
    await _pushPlace(place);
  }

  Future<void> _applyLink() async {
    final place = parseGoogleMapsLink(_link.text);
    if (place == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t('gmapLinkBad'))));
      return;
    }
    await _pushPlace(place);
  }

  Future<void> _search() async {
    final lang = ZcLang.of(context);
    final trimmed = _query.text.trim();
    if (trimmed.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final fromLink = parseGoogleMapsLink(trimmed);
      if (fromLink != null) {
        await _pushPlace(fromLink);
        return;
      }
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
              backgroundColor: ZcColors.card,
              builder: (context) => SafeArea(
                child: ListView(
                  children: [
                    for (final place in places)
                      ListTile(
                        title: Text(place.name, style: const TextStyle(color: Colors.white)),
                        onTap: () => Navigator.pop(context, place),
                      ),
                  ],
                ),
              ),
            );
      if (picked == null || !mounted) return;
      await _pushPlace(GoogleMapsPlace(latitude: picked.latitude, longitude: picked.longitude, name: picked.name));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pushPlace(GoogleMapsPlace place) async {
    final name = place.name?.trim().isNotEmpty == true
        ? place.name!.trim()
        : '${place.latitude.toStringAsFixed(5)}, ${place.longitude.toStringAsFixed(5)}';
    if (widget.switchToMapLayout) {
      await setDashLayout('map');
    }
    await setDashDestination(DashDestination(name, place.latitude, place.longitude));
    if (!mounted) return;
    setState(() {
      _destination = name;
      _hint = ZcLang.of(context).t('destSet');
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t('destSet'))));
  }

  Future<void> _clear() async {
    await setDashDestination(null);
    if (!mounted) return;
    setState(() => _destination = null);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('gmapTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ZcColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ZcColors.cyan.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lang.t('gmapBody'), style: const TextStyle(color: ZcColors.sub, height: 1.4)),
                if (_hint != null) ...[
                  const SizedBox(height: 10),
                  Text(_hint!, style: const TextStyle(color: ZcColors.gold, height: 1.35)),
                ],
                if (_destination != null) ...[
                  const SizedBox(height: 10),
                  Text('${lang.t('destPick')}: $_destination', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _openGoogleMaps,
            icon: const Icon(Icons.map_rounded),
            label: Text(lang.t('gmapOpen')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _applyClipboard,
            icon: const Icon(Icons.content_paste_rounded),
            label: Text(lang.t('gmapPaste')),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _link,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: lang.t('gmapLink'),
              labelStyle: const TextStyle(color: ZcColors.sub),
              filled: true,
              fillColor: ZcColors.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _applyLink,
            child: Text(lang.t('gmapApply')),
          ),
          const SizedBox(height: 18),
          Text(lang.t('destSearch'), style: const TextStyle(color: ZcColors.sub)),
          const SizedBox(height: 6),
          TextField(
            controller: _query,
            style: const TextStyle(color: Colors.white),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: lang.t('destSearch'),
              hintStyle: const TextStyle(color: ZcColors.sub),
              filled: true,
              fillColor: ZcColors.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _search,
            icon: const Icon(Icons.search_rounded),
            label: Text(lang.t('destGo')),
          ),
          if (_destination != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: _clear, child: Text(lang.t('destClear'))),
          ],
        ],
      ),
    );
  }
}
