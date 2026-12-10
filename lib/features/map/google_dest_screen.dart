import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/maps/google_maps_link.dart';
import 'package:zontes_connect/core/maps/photon_search.dart';
import 'package:zontes_connect/core/maps/saved_places.dart';
import 'package:zontes_connect/core/maps/valhalla_route.dart';
import 'package:zontes_connect/core/platform/carbit_capture.dart';
import 'package:zontes_connect/core/platform/dash_meter.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

/// زي NConnect على الآيفون: افتح Google Maps → اختار الوجهة → تتظبط على الشاشة مباشرة.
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
  String? _routeLine;
  List<DashPlace> _results = const [];
  List<SavedPlace> _recent = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadSaved());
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
    final route = await loadDashRouteLine();
    final recent = await loadRecentPlaces();
    if (!mounted) return;
    setState(() {
      _destination = saved?.name;
      _routeLine = route;
      _recent = recent;
    });
  }

  /// نفس قوالب NConnect iOS: `comgooglemaps://?q=…&center=…&zoom=16`
  Future<void> _openGoogleMaps() async {
    final lang = ZcLang.of(context);
    Position? here;
    try {
      here = await Geolocator.getLastKnownPosition() ?? await Geolocator.getCurrentPosition();
    } catch (_) {}
    final lat = here?.latitude;
    final lng = here?.longitude;
    final schemes = <Uri>[
      if (lat != null && lng != null)
        Uri.parse(
          'comgooglemaps://?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}'
          '&center=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}&zoom=16',
        ),
      Uri.parse('comgooglemaps://'),
      if (lat != null && lng != null)
        Uri.parse('https://www.google.com/maps/search/?api=1&query=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}'),
      Uri.parse('https://maps.google.com'),
      Uri.parse('https://www.google.com/maps'),
    ];
    for (final uri in schemes) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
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
      Position? here;
      try {
        here = await Geolocator.getLastKnownPosition();
      } catch (_) {}
      // NConnect: Photon أولاً، وبعدين MapKit على الآيفون كاحتياطي.
      var places = await searchPhotonPlaces(trimmed, nearLat: here?.latitude, nearLng: here?.longitude);
      if (places.isEmpty) places = await searchDashPlaces(trimmed);
      if (!mounted) return;
      if (places.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(lang.t('destEmpty'))));
        setState(() => _results = const []);
        return;
      }
      setState(() => _results = places);
      if (places.length == 1) await _pushPlace(GoogleMapsPlace(latitude: places.first.latitude, longitude: places.first.longitude, name: places.first.name));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pushPlace(GoogleMapsPlace place) async {
    final name = place.name?.trim().isNotEmpty == true
        ? place.name!.trim()
        : '${place.latitude.toStringAsFixed(5)}, ${place.longitude.toStringAsFixed(5)}';
    final language = ZcLang.of(context).locale.languageCode == 'ar' ? 'ar' : 'en-US';
    if (widget.switchToMapLayout) {
      await setDashLayout('map');
    }
    String? routeHint;
    try {
      final here = await Geolocator.getLastKnownPosition() ?? await Geolocator.getCurrentPosition();
      final routes = await fetchMotorcycleRoutes(
        fromLat: here.latitude,
        fromLng: here.longitude,
        toLat: place.latitude,
        toLng: place.longitude,
        language: language,
      );
      if (routes.isNotEmpty) {
        routeHint = routes.first.summary;
        await setDashRoutePoints(routes.first.points);
        await setDashRouteSteps(routes.first.steps);
      } else {
        await setDashRoutePoints(const []);
        await setDashRouteSteps(const []);
      }
    } catch (_) {
      await setDashRoutePoints(const []);
      await setDashRouteSteps(const []);
    }
    await setDashRouteLine(routeHint);
    await setDashDestination(DashDestination(name, place.latitude, place.longitude));
    final recent = await loadRecentPlaces();
    if (!mounted) return;
    setState(() {
      _destination = name;
      _routeLine = routeHint;
      _hint = ZcLang.of(context).t('destSet');
      _results = const [];
      _recent = recent;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ZcLang.of(context).t('destSet'))));
  }

  Future<void> _clear() async {
    await setDashDestination(null);
    if (!mounted) return;
    setState(() {
      _destination = null;
      _routeLine = null;
    });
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
                  if (_routeLine != null)
                    Text(_routeLine!, style: const TextStyle(color: ZcColors.cyan, fontWeight: FontWeight.w700)),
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
          if (_recent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(lang.t('recentPlaces'), style: const TextStyle(color: ZcColors.sub)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final place in _recent)
                  ActionChip(
                    label: Text(place.name, style: const TextStyle(color: Colors.white)),
                    backgroundColor: ZcColors.card,
                    side: const BorderSide(color: ZcColors.line),
                    onPressed: _busy
                        ? null
                        : () => _pushPlace(GoogleMapsPlace(latitude: place.latitude, longitude: place.longitude, name: place.name)),
                  ),
              ],
            ),
          ],
          for (final place in _results)
            ListTile(
              title: Text(place.name, style: const TextStyle(color: Colors.white)),
              subtitle: Text('${place.latitude.toStringAsFixed(4)}, ${place.longitude.toStringAsFixed(4)}', style: const TextStyle(color: ZcColors.sub, fontSize: 12)),
              onTap: _busy
                  ? null
                  : () => _pushPlace(GoogleMapsPlace(latitude: place.latitude, longitude: place.longitude, name: place.name)),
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
