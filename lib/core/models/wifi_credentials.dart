class ZontesDashWifiCredentials {
  const ZontesDashWifiCredentials({
    required this.ssid,
    required this.password,
    required this.scannedAt,
    this.preferIosQrPayload = true,
  });

  final String ssid;
  final String password;
  final DateTime scannedAt;
  /// على شاشات Zontes 350 وغيرها: التوثيق يوصي بمسح QR iOS حتى على Android.
  final bool preferIosQrPayload;

  Map<String, dynamic> toJson() => {
        'ssid': ssid,
        'password': password,
        'scannedAt': scannedAt.toIso8601String(),
        'preferIosQrPayload': preferIosQrPayload,
      };

  factory ZontesDashWifiCredentials.fromJson(Map<String, dynamic> json) {
    return ZontesDashWifiCredentials(
      ssid: json['ssid'] as String,
      password: json['password'] as String,
      scannedAt: DateTime.parse(json['scannedAt'] as String),
      preferIosQrPayload: json['preferIosQrPayload'] as bool? ?? true,
    );
  }
}