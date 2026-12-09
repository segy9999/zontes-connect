/// فك روابط خرائط Google زي ما NConnect بيقرأ المشاركة من التطبيق.
class GoogleMapsPlace {
  const GoogleMapsPlace({required this.latitude, required this.longitude, this.name});

  final double latitude;
  final double longitude;
  final String? name;
}

final _coordPair = RegExp(
  r'(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
);

final _queryCoord = RegExp(
  r'(?:[?&](?:q|query|daddr|destination|ll|center)=)(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
  caseSensitive: false,
);

final _dirPath = RegExp(
  r'maps/dir/[^/]*/(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
  caseSensitive: false,
);

final _placePath = RegExp(
  r'maps/place/([^/]+)/@(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
  caseSensitive: false,
);

final _atPin = RegExp(
  r'@(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
);

final _geoScheme = RegExp(
  r'^geo:(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
  caseSensitive: false,
);

final _navScheme = RegExp(
  r'google\.navigation:q=(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
  caseSensitive: false,
);

GoogleMapsPlace? parseGoogleMapsLink(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  final geo = _geoScheme.firstMatch(text);
  if (geo != null) {
    return _place(geo.group(1)!, geo.group(2)!, _labelAfter(text, 'q='));
  }

  final nav = _navScheme.firstMatch(text);
  if (nav != null) {
    return _place(nav.group(1)!, nav.group(2)!);
  }

  final placePath = _placePath.firstMatch(text);
  if (placePath != null) {
    final name = Uri.decodeComponent(placePath.group(1)!.replaceAll('+', ' '));
    return _place(placePath.group(2)!, placePath.group(3)!, name);
  }

  final dir = _dirPath.firstMatch(text);
  if (dir != null) {
    return _place(dir.group(1)!, dir.group(2)!);
  }

  final query = _queryCoord.firstMatch(text);
  if (query != null) {
    return _place(query.group(1)!, query.group(2)!, _labelAfter(text, 'q='));
  }

  final at = _atPin.firstMatch(text);
  if (at != null && _looksLikeMaps(text)) {
    return _place(at.group(1)!, at.group(2)!);
  }

  if (_looksLikeMaps(text)) {
    final pair = _coordPair.firstMatch(text);
    if (pair != null) {
      return _place(pair.group(1)!, pair.group(2)!);
    }
  }
  return null;
}

bool _looksLikeMaps(String text) {
  final lower = text.toLowerCase();
  return lower.contains('google.com/maps') ||
      lower.contains('maps.google.') ||
      lower.contains('maps.app.goo.gl') ||
      lower.contains('goo.gl/maps') ||
      lower.contains('comgooglemaps://') ||
      lower.startsWith('geo:') ||
      lower.contains('google.navigation:');
}

String? _labelAfter(String text, String key) {
  final index = text.toLowerCase().indexOf(key);
  if (index < 0) return null;
  final start = index + key.length;
  final end = text.indexOf(RegExp(r'[&/#]'), start);
  final raw = (end < 0 ? text.substring(start) : text.substring(start, end)).trim();
  if (raw.isEmpty || _coordPair.hasMatch(raw)) return null;
  try {
    return Uri.decodeComponent(raw.replaceAll('+', ' '));
  } catch (_) {
    return raw.replaceAll('+', ' ');
  }
}

GoogleMapsPlace? _place(String latRaw, String lngRaw, [String? name]) {
  final lat = double.tryParse(latRaw);
  final lng = double.tryParse(lngRaw);
  if (lat == null || lng == null) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  final cleaned = name?.trim();
  return GoogleMapsPlace(
    latitude: lat,
    longitude: lng,
    name: cleaned == null || cleaned.isEmpty ? null : cleaned,
  );
}
