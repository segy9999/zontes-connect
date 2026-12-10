/// روابط التطبيقات اللي CarPlay الأصلي بيفتحها من الآيفون.
enum CarPlayApp { phone, messages, music, maps, podcasts, calendar, books, settings }

Uri phoneCallUri(String digits) {
  final cleaned = digits.replaceAll(RegExp(r'[^\d+*#]'), '');
  return Uri.parse('tel:$cleaned');
}

Uri messageUri({required String to, required String body}) {
  final number = to.replaceAll(RegExp(r'[^\d+]'), '');
  return Uri(
    scheme: 'sms',
    path: number,
    queryParameters: body.trim().isEmpty ? null : {'body': body.trim()},
  );
}

Uri? carPlayAppUri(CarPlayApp app) {
  switch (app) {
    case CarPlayApp.music:
      return Uri.parse('music://');
    case CarPlayApp.maps:
      return Uri.parse('maps://');
    case CarPlayApp.podcasts:
      return Uri.parse('podcasts://');
    case CarPlayApp.calendar:
      return Uri.parse('calshow://');
    case CarPlayApp.books:
      return Uri.parse('ibooks://');
    case CarPlayApp.settings:
      return Uri.parse('App-Prefs:');
    case CarPlayApp.phone:
    case CarPlayApp.messages:
      return null;
  }
}
