import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ZcLang extends ChangeNotifier {
  Locale locale = const Locale('ar');

  static const _key = 'zc_lang';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code == 'en' || code == 'ar') {
      locale = Locale(code!);
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    locale = locale.languageCode == 'ar' ? const Locale('en') : const Locale('ar');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, locale.languageCode);
    notifyListeners();
  }

  String t(String key) => _text[locale.languageCode]?[key] ?? _text['en']![key] ?? key;

  static ZcLang of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_ZcScope>();
    assert(scope != null, 'ZcLang is missing');
    return scope!.lang;
  }
}

class ZcScope extends StatelessWidget {
  const ZcScope({super.key, required this.lang, required this.child});

  final ZcLang lang;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: lang,
      builder: (context, _) => _ZcScope(lang: lang, code: lang.locale.languageCode, child: child),
    );
  }
}

class _ZcScope extends InheritedWidget {
  const _ZcScope({required this.lang, required this.code, required super.child});

  final ZcLang lang;
  final String code;

  @override
  bool updateShouldNotify(_ZcScope oldWidget) => oldWidget.code != code;
}

const _text = <String, Map<String, String>>{
  'ar': {
    'brand': 'ZONTES',
    'connectDash': 'اتصل بالشاشة',
    'wifiSaved': 'شبكة الشاشة محفوظة',
    'needQr': 'لسه محتاج QR الخريطة',
    'gauges': 'العدادات',
    'controls': 'التحكم',
    'ride': 'الرحلة',
    'powerOn': 'تشغيل',
    'powerOff': 'إيقاف',
    'trunk': 'الشنطة',
    'tank': 'تانك البنزين',
    'dashLink': 'اتصال الشاشة',
    'scanMapQr': 'امسح QR الخريطة',
    'mapQr': 'QR الخريطة',
    'savedNet': 'الشبكة محفوظة',
    'scanOnce': 'امسح مرة واحدة',
    'bikeLock': 'قفل الدراجة',
    'lockSub': 'تشغيل · إيقاف · شنطة · تانك',
    'gaugeLook': 'شكل العداد',
    'gaugeSub': 'Vice · Berlint · Carbon',
    'carplay': 'CarPlay',
    'dashWifi': 'واي فاي الشاشة',
    'dvr': 'كاميرا DVR',
    'dvrSub': 'تسجيلات الشاشة',
    'carplayBody': 'على E368 كار بلاي بيمشي على واي فاي الشاشة. الباسورد الثابت 12345678. ادخل الشبكة الأول وبعدين فعّل CarPlay.',
    'dvrBody': 'بعد الاتصال بواي فاي E368 التسجيلات على 192.168.3.1 منفذ 7686. نفس شبكة الخريطة.',
    'aboutTitle': 'المبرمج',
    'aboutBody': 'تطبيق Zontes E368 من تطوير',
    'lang': 'English',
    'bikeTitle': 'قفل E368',
    'bikeHint': 'امسح QR التحكم مرة واحدة. المرات الجاية الأوامر تتبعت على طول.',
    'changeQr': 'تغيير الـ QR',
    'scanControl': 'امسح QR التحكم مرة واحدة',
    'qrReady': 'الـ QR اتمسح. تقدر تبعت الأمر.',
    'qrMissing': 'لسه مفيش QR.',
    'scanFirst': 'امسح QR التحكم الأول',
    'sentOn': 'طلب تشغيل السكوتر',
    'sentOff': 'طلب إيقاف السكوتر',
    'sentTrunk': 'طلب فتح الشنطة',
    'sentTank': 'طلب فتح تانك البنزين',
    'rideTitle': 'اتصال شاشة E368',
    'rideFirst': 'أول مرة بس: امسح QR الخريطة على الشاشة. بعد كده الاتصال يبقى مباشر من غير مسح.',
    'rideSaved': 'الشبكة محفوظة. مش محتاج تمسح تاني.',
    'scanning': 'جاري الاتصال…',
    'scanFirstBtn': 'امسح QR أول مرة',
    'connect': 'اتصل',
    'rescan': 'مسح QR من جديد',
    'copyPass': 'نسخ باسورد الواي فاي',
    'copied': 'باسورد الواي فاي اتاخد من الـ QR واتنسخ',
    'gaugeTitle': 'شكل العداد',
    'gaugeIntro': 'دي معاينة الشكل قبل الإضافة. الأرقام عينة، مش قراءة من الاسكوتر.',
    'clusterOnly': 'عداد فقط',
    'split': 'خريطة + عداد',
    'mapOnly': 'خريطة فقط',
    'pickPhoto': 'اختار صورة وشوفها فوق',
    'added': 'الشكل ده متضاف',
    'add': 'أضف الشكل',
    'titleA': 'تحكم',
    'titleB': 'السكوتر',
    'subtitle': 'تحكم ذكي في السكوتر',
    'connected': 'متصل',
    'connecting': 'بيتصل',
    'disconnected': 'غير متصل',
    'linkError': 'خطأ اتصال',
    'battery': 'البطارية',
    'speed': 'السرعة',
    'range': 'المدى',
    'speedUnit': 'كم/س',
    'rangeUnit': 'كم',
    'startStop': 'تشغيل / إيقاف',
    'ready': 'جاهز للركوب',
    'starting': 'بيشتغل',
    'running': 'شغال',
    'stopping': 'بيقفل',
    'openTank': 'فتح التانك',
    'fuelTank': 'تانك البنزين',
    'openTrunk': 'فتح الشنطة',
    'storageBox': 'صندوق التخزين',
    'dashTitle': 'شاشة العداد',
    'dashSub': 'اختار شكل العداد',
    'navHome': 'الرئيسية',
    'navHistory': 'السجل',
    'navSettings': 'الإعدادات',
    'navAbout': 'عن التطبيق',
    'simTank': 'الطلب اتسجل هنا بس. التانك لسه ما اتفتحش على السكوتر.',
    'simTrunk': 'الطلب اتسجل هنا بس. الشنطة لسه ما اتفتحتش على السكوتر.',
    'historyEmpty': 'مفيش رحلات',
    'historyEmptyBody': 'لما تعمل تشغيل ثم إيقاف، الرحلة تتسجل على الموبايل. دي مش قراءة من السكوتر.',
    'linkSection': 'حالة الاتصال للتجربة',
    'simHint': 'الحالة دي جوه التطبيق لحد ما بروتوكول السكوتر يبقى معروف. مش اتصال حقيقي.',
    'language': 'اللغة',
    'clusterThemes': 'أشكال العداد الكاملة',
    'dashPage': 'تخصيص العداد',
    'photoPick': 'اختار صورة',
    'photoReplace': 'غيّر الصورة',
    'photoRemove': 'احذف الصورة',
    'photoScale': 'حجم الصورة',
    'rideLogged': 'رحلة على الموبايل',
    'menuConnect': 'اتصال الشاشة',
    'menuMap': 'QR الخريطة',
    'menuBike': 'قفل السكوتر',
  },
  'en': {
    'brand': 'ZONTES',
    'connectDash': 'Connect display',
    'wifiSaved': 'Dash Wi-Fi is saved',
    'needQr': 'Scan the map QR first',
    'gauges': 'Gauges',
    'controls': 'Controls',
    'ride': 'Ride',
    'powerOn': 'Power on',
    'powerOff': 'Power off',
    'trunk': 'Seat trunk',
    'tank': 'Fuel tank',
    'dashLink': 'Display link',
    'scanMapQr': 'Scan the map QR',
    'mapQr': 'Map QR',
    'savedNet': 'Network saved',
    'scanOnce': 'Scan once',
    'bikeLock': 'Bike lock',
    'lockSub': 'On · Off · Trunk · Tank',
    'gaugeLook': 'Gauge style',
    'gaugeSub': 'Vice · Berlint · Carbon',
    'carplay': 'CarPlay',
    'dashWifi': 'Dash Wi-Fi',
    'dvr': 'DVR camera',
    'dvrSub': 'Dash recordings',
    'carplayBody': 'On the E368, CarPlay uses the dash Wi-Fi. The fixed password is 12345678. Join the network first, then turn CarPlay on.',
    'dvrBody': 'After joining the E368 Wi-Fi, recordings are at 192.168.3.1 port 7686. Same network as the map.',
    'aboutTitle': 'Developer',
    'aboutBody': 'Zontes E368 app built by',
    'lang': 'عربي',
    'bikeTitle': 'E368 lock',
    'bikeHint': 'Scan the control QR once. Later commands send without scanning again.',
    'changeQr': 'Change QR',
    'scanControl': 'Scan the control QR once',
    'qrReady': 'QR is saved. You can send a command.',
    'qrMissing': 'No QR yet.',
    'scanFirst': 'Scan the control QR first',
    'sentOn': 'Power-on request sent',
    'sentOff': 'Power-off request sent',
    'sentTrunk': 'Trunk request sent',
    'sentTank': 'Fuel-tank request sent',
    'rideTitle': 'E368 display',
    'rideFirst': 'First time only: scan the map QR on the dash. After that, connect without scanning.',
    'rideSaved': 'Network is saved. No need to scan again.',
    'scanning': 'Connecting…',
    'scanFirstBtn': 'Scan QR once',
    'connect': 'Connect',
    'rescan': 'Scan QR again',
    'copyPass': 'Copy Wi-Fi password',
    'copied': 'Wi-Fi password copied from the QR',
    'gaugeTitle': 'Gauge style',
    'gaugeIntro': 'This is a preview before you add the style. The numbers are samples, not live scooter data.',
    'clusterOnly': 'Gauge only',
    'split': 'Map + gauge',
    'mapOnly': 'Map only',
    'pickPhoto': 'Pick a photo and preview it',
    'added': 'Style added',
    'add': 'Add style',
    'titleA': 'Scooter',
    'titleB': 'Remote',
    'subtitle': 'Smart Control for Your Scooter',
    'connected': 'Connected',
    'connecting': 'Connecting',
    'disconnected': 'Disconnected',
    'linkError': 'Connection Error',
    'battery': 'Battery',
    'speed': 'Speed',
    'range': 'Range',
    'speedUnit': 'km/h',
    'rangeUnit': 'km',
    'startStop': 'Start / Stop',
    'ready': 'Ready to Ride',
    'starting': 'Starting',
    'running': 'Running',
    'stopping': 'Stopping',
    'openTank': 'Open Tank',
    'fuelTank': 'Fuel Tank',
    'openTrunk': 'Open Trunk',
    'storageBox': 'Storage Box',
    'dashTitle': 'Dashboard Display',
    'dashSub': 'Choose your preferred meter style',
    'navHome': 'Home',
    'navHistory': 'History',
    'navSettings': 'Settings',
    'navAbout': 'About',
    'simTank': 'Saved in the app only. The tank was not opened on the scooter.',
    'simTrunk': 'Saved in the app only. The trunk was not opened on the scooter.',
    'historyEmpty': 'No rides yet',
    'historyEmptyBody': 'A start then stop is stored on this phone. It is not a reading from the scooter.',
    'linkSection': 'Preview connection',
    'simHint': 'This state lives in the app until the scooter protocol is known. It is not a live link.',
    'language': 'Language',
    'clusterThemes': 'Full gauge themes',
    'dashPage': 'Dashboard style',
    'photoPick': 'Choose image',
    'photoReplace': 'Replace image',
    'photoRemove': 'Remove image',
    'photoScale': 'Image size',
    'rideLogged': 'Phone ride',
    'menuConnect': 'Display link',
    'menuMap': 'Map QR',
    'menuBike': 'Scooter lock',
  },
};
