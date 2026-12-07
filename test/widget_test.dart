import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';

void main() {
  test('Zontes mirror port matches NConnect', () {
    expect(NConnectZontesConstants.carbitMirrorPort, 10930);
  });
}