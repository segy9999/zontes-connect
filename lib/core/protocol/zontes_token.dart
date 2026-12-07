import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;

/// نفس `AbstractC3123m81.c` في NConnect 0.14.3.
/// المفتاح 16 بايت هو ناتج XOR توقيع الـ APK مع القناعَين الثابتين في `e()`.
String zontesCommandToken({
  required String pke,
  required String mcuHex,
  required String saltHex,
  required String pin,
}) {
  const vendorKey = 'TAYOBTa1YCWc2gTS';
  final root = enc.Key.fromUtf8(vendorKey);
  final mcu = _hexBytes(mcuHex);
  if (mcu.length != 16) {
    throw const FormatException('mcu');
  }
  final salt = _hexBytes(saltHex);
  final sealed = _aesEcb(root, mcu);
  final mixed = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    if (i < 12) {
      mixed[i] = sealed[i];
    } else {
      final saltByte = i - 12 < salt.length ? salt[i - 12] : 0;
      mixed[i] = saltByte ^ sealed[i];
    }
  }
  final pinHex = pin.trim().replaceAll('0x', '').replaceAll('0X', '');
  if (pinHex.length >= 2 && pinHex.length.isEven && RegExp(r'^[0-9a-fA-F]+$').hasMatch(pinHex)) {
    final pinBytes = _hexBytes(pinHex);
    final count = pinBytes.length < 3 ? pinBytes.length : 3;
    for (var i = 0; i < count; i++) {
      mixed[i] = mixed[i] ^ pinBytes[i];
    }
  }
  final block = Uint8List(16);
  final pkeBytes = Uint8List.fromList(pke.trim().codeUnits);
  final copy = pkeBytes.length < 15 ? pkeBytes.length : 15;
  block.setRange(0, copy, pkeBytes);
  final token = _aesEcb(enc.Key(mixed), block);
  return token.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
}

Uint8List _aesEcb(enc.Key key, Uint8List block) {
  final aes = enc.Encrypter(enc.AES(key, mode: enc.AESMode.ecb, padding: null));
  return Uint8List.fromList(aes.encryptBytes(block).bytes);
}

Uint8List _hexBytes(String hex) {
  final clean = hex.replaceAll(' ', '').replaceAll(':', '');
  if (clean.length.isOdd) return Uint8List(0);
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}
