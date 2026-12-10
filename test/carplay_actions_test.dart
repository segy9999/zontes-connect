import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/features/carplay/carplay_actions.dart';

void main() {
  test('phone and message links open the iPhone apps', () {
    expect(phoneCallUri('010 1234-5678').toString(), 'tel:01012345678');
    expect(messageUri(to: '0100', body: 'أنا في الطريق').toString(), 'sms:0100?body=%D8%A3%D9%86%D8%A7+%D9%81%D9%8A+%D8%A7%D9%84%D8%B7%D8%B1%D9%8A%D9%82');
    expect(messageUri(to: '0100', body: '  ').toString(), 'sms:0100');
    expect(carPlayAppUri(CarPlayApp.music).toString(), 'music://');
    expect(carPlayAppUri(CarPlayApp.podcasts).toString(), 'podcasts://');
    expect(carPlayAppUri(CarPlayApp.phone), isNull);
  });
}
