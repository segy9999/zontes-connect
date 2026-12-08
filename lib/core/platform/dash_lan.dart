import 'dart:io';

import 'package:flutter/services.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

const _channel = MethodChannel('zontes_connect/lan');

const dashLanPrefixes = [
  '192.168.3.',
  '192.168.2.',
  '192.168.49.',
  '192.168.43.',
  '192.168.10.',
  '192.168.4.',
  '192.72.1.',
];

String? dashPeerHost;

bool isDashPrefix(String ip) => dashLanPrefixes.any(ip.startsWith);

void rememberDashPeer(String host) {
  final value = host.startsWith('::ffff:') ? host.substring(7) : host;
  if (isDashPrefix(value)) dashPeerHost = value;
}

class DashLan {
  const DashLan(this.host, {required this.fromRoute});

  final String host;
  final bool fromRoute;
}

/// بوابة واي فاي الشاشة من جدول التوجيه، بنفس اختيار NConnect في `C5006j91.m9468q`.
Future<DashLan> readDashLan({bool bind = false}) async {
  try {
    final host = await _channel.invokeMethod<String>(bind ? 'bind' : 'gateway');
    if (host != null && isDashPrefix(host)) return DashLan(host, fromRoute: true);
  } catch (_) {}
  final local = await _interfaceGateway();
  if (local != null) return DashLan(local, fromRoute: true);
  final peer = dashPeerHost;
  if (peer != null) return DashLan(peer, fromRoute: true);
  return const DashLan(NConnectZontesConstants.dvrHost, fromRoute: false);
}

/// نفس فرع `C5006j91.m9468q` لما المسار من غير بوابة: آخر خانة من عنوان الواجهة تبقى 1.
Future<String?> _interfaceGateway() async {
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLinkLocal: false);
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!isDashPrefix(address.address)) continue;
        final parts = address.address.split('.');
        if (parts.length != 4) continue;
        return '${parts[0]}.${parts[1]}.${parts[2]}.1';
      }
    }
  } catch (_) {}
  return null;
}

Future<void> releaseDashLan() async {
  try {
    await _channel.invokeMethod<void>('unbind');
  } catch (_) {}
}
