import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/features/home/power_button.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

void main() {
  test('the power button names the state it is in', () {
    expect(powerButtonKey(ScooterPower.off), 'powerOn');
    expect(powerButtonKey(ScooterPower.starting), 'starting');
    expect(powerButtonKey(ScooterPower.running), 'running');
    expect(powerButtonKey(ScooterPower.stopping), 'stopping');
  });

  test('the status line says off until the scooter is on', () {
    expect(
        powerStatusKey(
            power: ScooterPower.off, linked: true, connecting: false),
        'powerIdle');
    expect(
        powerStatusKey(
            power: ScooterPower.starting, linked: true, connecting: false),
        'starting');
    expect(
        powerStatusKey(
            power: ScooterPower.running, linked: true, connecting: false),
        'powerLive');
    expect(
        powerStatusKey(
            power: ScooterPower.stopping, linked: true, connecting: false),
        'stopping');
    expect(
        powerStatusKey(
            power: ScooterPower.off, linked: false, connecting: true),
        'connecting');
    expect(
        powerStatusKey(
            power: ScooterPower.off, linked: false, connecting: false),
        'needBt');
  });

  testWidgets(
      'a running scooter shows a check and an off scooter says it is off',
      (tester) async {
    final lang = ZcLang();
    Future<void> show(ScooterPower power) {
      return tester.pumpWidget(
        MaterialApp(
          home: ZcScope(
            lang: lang,
            child: Scaffold(
              body: Column(
                children: [
                  PowerButton(power: power, onPressed: () {}),
                  StatusPill(power: power, linked: true),
                ],
              ),
            ),
          ),
        ),
      );
    }

    await show(ScooterPower.off);
    expect(find.text('تشغيل'), findsOneWidget);
    expect(find.text('مقفول'), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new_rounded), findsWidgets);

    await show(ScooterPower.running);
    expect(find.text('شغال'), findsOneWidget);
    expect(find.text('السكوتر شغال'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await show(ScooterPower.starting);
    expect(find.text('بيشتغل'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
