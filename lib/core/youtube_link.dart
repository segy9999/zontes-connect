/// يطلع كود فيديو يوتيوب من لينك عادي أو youtu.be أو Shorts.
String? youtubeId(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final match = RegExp(
    r'(?:youtu\.be/|youtube(?:-nocookie)?\.com/(?:embed/|shorts/|live/)|[?&]v=)([A-Za-z0-9_-]{11})',
  ).firstMatch(text);
  if (match != null) return match.group(1);
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(text)) return text;
  return null;
}

/// صفحة فيها مشغّل يوتيوب. `baseUrl` لازم يكون youtube.com عشان المشغّل يقبل الصفحة.
String youtubeEmbedHtml(String id) {
  return '''
<!DOCTYPE html>
<html>
<head>
<meta name="referrer" content="origin">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<style>html,body{margin:0;height:100%;background:#000}iframe{position:fixed;inset:0;width:100%;height:100%;border:0}</style>
</head>
<body>
<iframe
  src="https://www.youtube.com/embed/$id?autoplay=1&playsinline=1&rel=0&modestbranding=1&enablejsapi=1&origin=https%3A%2F%2Fwww.youtube.com"
  referrerpolicy="origin"
  allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
  allowfullscreen></iframe>
</body>
</html>
''';
}

const youtubeEmbedBase = 'https://www.youtube.com';

Uri youtubeAppUri(String id) => Uri.parse('https://www.youtube.com/watch?v=$id');

Uri youtubeAppScheme(String id) => Uri.parse('youtube://www.youtube.com/watch?v=$id');
