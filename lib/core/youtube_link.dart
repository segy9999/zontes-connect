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
