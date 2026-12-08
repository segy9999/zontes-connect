import 'package:flutter/services.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

const _channel = MethodChannel('zontes_connect/lan');

class DashLan {
  const DashLan(this.host, {required this.fromRoute});

  final String host;
  final bool fromRoute;
}

/// بوابة واي فاي الشاشة من جدول التوجيه، بنفس اختيار NConnect في `C5006j91.m9468q`.
Future<DashLan> readDashLan({bool bind = false}) async {
  try {
    final host = await _channel.invokeMethod<String>(bind ? 'bind' : 'gateway');
    if (host != null && isDashIpv4(host)) return DashLan(host, fromRoute: true);
  } catch (_) {}
  return const DashLan(NConnectZontesConstants.dvrHost, fromRoute: false);
}

Future<void> releaseDashLan() async {
  try {
    await _channel.invokeMethod<void>('unbind');
  } catch (_) {}
}

bool isDashIpv4(String value) {
  final parts = value.split('.');
  if (parts.length != 4) return false;
  return parts.every((part) {
    final number = int.tryParse(part);
    return number != null && number >= 0 && number <= 255;
  });
}
