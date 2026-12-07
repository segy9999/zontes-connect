import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

/// يطلب بلوتوث ومكان وواي فاي. أندرويد يعرض النوافذ واحدة ورا التانية.
Future<bool> requestDevicePermissions() async {
  if (!Platform.isAndroid && !Platform.isIOS) return true;
  final permissions = Platform.isAndroid
      ? <Permission>[
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
          Permission.locationWhenInUse,
          Permission.nearbyWifiDevices,
        ]
      : <Permission>[
          Permission.bluetooth,
          Permission.locationWhenInUse,
        ];
  final result = await permissions.request();
  if (Platform.isIOS) {
    try {
      final socket = await Socket.connect('192.168.3.1', 10930, timeout: const Duration(milliseconds: 500));
      socket.destroy();
    } catch (_) {}
  }
  return result.values.every((status) => status.isGranted || status.isLimited);
}
