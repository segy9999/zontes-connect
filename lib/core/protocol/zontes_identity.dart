/// QR بتاع SET › Information في Zontes Smart.
/// NConnect بيقسمه على `;` وياخد الجزء 2 كود PKE والجزء 7 كود MCU.
class ZontesIdentity {
  const ZontesIdentity({required this.pke, required this.mcuHex, required this.model});

  final String pke;
  final String mcuHex;
  final String model;

  static ZontesIdentity? parse(String raw) {
    final flat = raw.replaceAll('\r', '').replaceAll('\n', '').trim();
    if (!flat.contains(';')) return null;
    final parts = flat.split(';');
    if (parts.length < 8) return null;
    final model = parts[0].trim().isEmpty ? 'Zontes' : parts[0].trim();
    final pke = parts[2].trim();
    final mcu = parts[7].trim();
    if (pke.isEmpty || mcu.isEmpty) return null;
    if (!_hex(mcu) || mcu.length != 32) return null;
    return ZontesIdentity(pke: pke, mcuHex: mcu.toUpperCase(), model: model);
  }

  static bool _hex(String value) {
    if (value.length.isOdd) return false;
    return RegExp(r'^[0-9a-fA-F]+$').hasMatch(value);
  }
}
