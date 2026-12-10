import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';
import 'package:zontes_connect/fresh/ride_app.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

void main() {
  testWidgets('the new ride home shows connect, gauge, lock, and camera', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final lang = ZcLang();
    final remote = ScooterRemote();
    addTearDown(lang.dispose);
    addTearDown(remote.dispose);
    await tester.pumpWidget(
      ZcScope(
        lang: lang,
        child: RemoteScope(
          remote: remote,
          child: MaterialApp(home: RideHome(store: CredentialsStore())),
        ),
      ),
    );
    expect(find.text('Zontes'), findsOneWidget);
    expect(find.text('مسح QR الشاشة'), findsOneWidget);
    expect(find.text('الخريطة على الشاشة'), findsOneWidget);
    expect(find.text('الرحلة'), findsOneWidget);
    expect(find.text('العداد'), findsOneWidget);
    expect(find.text('القفل'), findsOneWidget);
    expect(find.text('الكاميرا'), findsOneWidget);
  });
}
