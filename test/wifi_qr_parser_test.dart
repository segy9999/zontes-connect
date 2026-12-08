import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/qr/wifi_qr_parser.dart';

void main() {
  test('main dash Carbit QR is the CarPlay network', () {
    const raw =
        'http://www.carbit.com.cn/downsdk/703/704/_sdk?modelid=48405&sn=06k8&action=9&ssid=A003de0d30070496&pwd=12345678&auth=WPA2&mac=de0d30070496&name=A003de0d30070496&uid=A003DC0D30870496&machinetype=AJ_368EV25_V03.26.03.31.2';
    final creds = WifiQrParser().parse(raw);
    expect(creds, isNotNull);
    expect(creds!.ssid, 'A003de0d30070496');
    expect(creds.password, '12345678');
  });
}
