import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:zontes_connect/core/protocol/carbit_frame.dart';

/// رد NConnect على أمر 65552 في `C0429Go`: تعريف الموبايل ومفتاح RSA 1024.
class CarbitPhone {
  CarbitPhone({String? uuid, AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>? keys})
      : uuid = uuid ?? _uuid(),
        keys = keys ?? _keys();

  final String uuid;
  final AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey> keys;

  String intro(String huid, {String brand = 'Apple', String model = 'iPhone', String osVersion = '17'}) {
    final publicKey = base64Encode(_spki(keys.publicKey));
    final encrypted = base64Encode(_encrypt(keys.privateKey, utf8.encode(huid)));
    final fields = <String, Object>{
      'pxcVersion': '1.0.2',
      'phoneUUID': uuid,
      'phoneBrand': brand,
      'phoneModel': model,
      'phoneOsVersion': osVersion,
      'phoneOs': 'Android',
      'package': carbitPackage,
      'versionCode': 126,
      'token': 0,
      'pubkey': publicKey,
      'encryptedHUID': encrypted,
      'bluetoothName': 'NConnect',
      'supportH264IFrame': true,
      'supportFunction': 0,
    };
    final body = fields.entries.map((field) => '"${_escape(field.key)}":${_value(field.value)}').join(',');
    return '{$body}';
  }
}

String _value(Object value) {
  if (value is bool || value is num) return value.toString();
  return '"${_escape(value.toString())}"';
}

String _escape(String value) {
  final out = StringBuffer();
  for (final unit in value.codeUnits) {
    if (unit == 0x22) {
      out.write(r'\"');
    } else if (unit == 0x5c) {
      out.write(r'\\');
    } else if (unit < 32) {
      out.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
    } else {
      out.writeCharCode(unit);
    }
  }
  return out.toString();
}

Uint8List _encrypt(RSAPrivateKey key, List<int> data) {
  final cipher = PKCS1Encoding(RSAEngine())..init(true, PrivateKeyParameter<RSAPrivateKey>(key));
  return cipher.process(Uint8List.fromList(data));
}

AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey> _keys() {
  final random = FortunaRandom()..seed(KeyParameter(Uint8List.fromList(List<int>.generate(32, (_) => Random.secure().nextInt(256)))));
  final generator = RSAKeyGenerator()..init(ParametersWithRandom(RSAKeyGeneratorParameters(BigInt.from(65537), 1024, 64), random));
  final pair = generator.generateKeyPair();
  return AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>(pair.publicKey as RSAPublicKey, pair.privateKey as RSAPrivateKey);
}

String _uuid() {
  final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

Uint8List _spki(RSAPublicKey key) {
  final pkcs1 = _seq([..._int(key.modulus!), ..._int(key.exponent!)]);
  final algorithm = _seq([
    ...[0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01],
    0x05,
    0x00,
  ]);
  final bitString = [0x03, ..._len(pkcs1.length + 1), 0x00, ...pkcs1];
  return Uint8List.fromList(_seq([...algorithm, ...bitString]));
}

List<int> _seq(List<int> body) => [0x30, ..._len(body.length), ...body];

List<int> _int(BigInt value) {
  final raw = _unsigned(value);
  final body = raw.isNotEmpty && raw.first & 0x80 != 0 ? [0x00, ...raw] : raw;
  return [0x02, ..._len(body.length), ...body];
}

List<int> _unsigned(BigInt value) {
  if (value == BigInt.zero) return [0];
  final bytes = <int>[];
  var rest = value;
  while (rest > BigInt.zero) {
    bytes.add(rest.toUnsigned(8).toInt());
    rest >>= 8;
  }
  return bytes.reversed.toList();
}

List<int> _len(int length) {
  if (length < 128) return [length];
  if (length < 256) return [0x81, length];
  return [0x82, length >> 8, length & 0xff];
}
