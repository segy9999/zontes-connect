import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/protocol/zontes_token.dart';

void main() {
  test('semicolon QR keeps PKE and MCU', () {
    const raw = '125;002;185506041509229;14A27FE0;7D1E6DE0;;;C3A4A5092075406B5D454D27158F3455;;E32E27E4';
    final identity = ZontesIdentity.parse(raw);
    expect(identity?.pke, '185506041509229');
    expect(identity?.mcuHex, 'C3A4A5092075406B5D454D27158F3455');
  });

  test('command token matches the NConnect AES steps', () {
    final token = zontesCommandToken(
      pke: '185506041509229',
      mcuHex: 'C3A4A5092075406B5D454D27158F3455',
      saltHex: 'A1B2C3D4',
      pin: '565656',
    );
    expect(token, '3A173D77E8454ED136FF39EB980E22C5');
  });
}
