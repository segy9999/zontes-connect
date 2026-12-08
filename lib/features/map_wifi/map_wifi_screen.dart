import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zontes_connect/core/protocol/map_wifi_client.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/qr/wifi_qr_parser.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';

class MapWifiScreen extends StatefulWidget {
  const MapWifiScreen({
    super.key,
    required this.store,
    required this.client,
  });

  final CredentialsStore store;
  final MapWifiClient client;

  @override
  State<MapWifiScreen> createState() => _MapWifiScreenState();
}

class _MapWifiScreenState extends State<MapWifiScreen> {
  final _parser = WifiQrParser();
  String? _lastRaw;

  Future<void> _onDetect(BarcodeCapture capture) async {
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (code == null || code == _lastRaw) return;
    _lastRaw = code;

    final creds = _parser.parse(code);
    if (creds == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ZontesIdentity.parse(code) != null
                ? 'ده كود الفتح والقفل. كار بلاي من كود الشاشة الرئيسية.'
                : 'الكود ده مش فيه اسم شبكة الشاشة.',
          ),
        ),
      );
      return;
    }

    await widget.store.saveWifi(creds);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم حفظ شبكة ${creds.ssid} محلياً')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('كود الشاشة الرئيسية')),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'كود الشاشة الرئيسية فيه واي فاي الشاشة: كار بلاي، الخريطة، وشكل العداد. لو ظاهر كودان اختَر iOS. كود Setting › Information للفتح والقفل فقط. واي فاي الشاشة بيتأخر لدقيقة بعد الفتح، وسيّب بيانات الموبايل شغالة عشان الخريطة متبيضّش.',
            ),
          ),
          Expanded(
            child: MobileScanner(onDetect: _onDetect),
          ),
        ],
      ),
    );
  }
}