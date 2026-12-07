import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
import 'package:zontes_connect/features/dashboard/dashboard_screen.dart';
import 'package:zontes_connect/features/gauges/gauge_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Zontes mirror port matches NConnect', () {
    expect(NConnectZontesConstants.carbitMirrorPort, 10930);
  });

  testWidgets('gauge themes and dashboard render on a phone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = ScooterRemote();
    await tester.pumpWidget(
      ZcScope(
        lang: ZcLang(),
        child: MaterialApp(
          builder: (context, child) => RemoteScope(remote: remote, child: child ?? const SizedBox.shrink()),
          home: const GaugeScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Vice Glass', skipOffstage: false), findsWidgets);
    expect(find.text('Berlint', skipOffstage: false), findsWidgets);
    expect(find.text('Carbon Sport', skipOffstage: false), findsWidgets);

    await tester.pumpWidget(
      ZcScope(
        lang: ZcLang(),
        child: MaterialApp(
          builder: (context, child) => RemoteScope(remote: remote, child: child ?? const SizedBox.shrink()),
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(DashboardScreen), findsOneWidget);
  });
}
