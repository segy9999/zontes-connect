import 'dart:convert';
import 'dart:typed_data';

/// أوامر صورة NConnect في `C0429Go.m2024c` و `Wk1.m6448y` / `Wk1.m6430B`.
/// الرأس 8 بايت little-endian: أمر short، طول الحمولة short، رقم int، ثم الحمولة.
/// أمر 114 بيستنى إطار H.264 حقيقي من الشاشة، ومفيش بايتات صورة متخترعة هنا.
enum CarbitVideoKind { reply, frame, ignore }

class CarbitVideoAnswer {
  const CarbitVideoAnswer(this.kind, this.bytes, {this.width = 0, this.height = 0});

  final CarbitVideoKind kind;
  final Uint8List? bytes;
  final int width;
  final int height;
}

class CarbitVideoCommand {
  const CarbitVideoCommand(this.cmd, this.id, this.body);

  final int cmd;
  final int id;
  final Uint8List body;
}

Uint8List carbitVideoFrame(int cmd, int id, List<int> payload) {
  final data = Uint8List(8 + payload.length);
  final view = ByteData.sublistView(data);
  view.setInt16(0, cmd, Endian.little);
  view.setInt16(2, payload.length, Endian.little);
  view.setInt32(4, id, Endian.little);
  data.setRange(8, data.length, payload);
  return data;
}

CarbitVideoCommand? carbitVideoParse(Uint8List header, Uint8List body) {
  if (header.length != 8) return null;
  final view = ByteData.sublistView(header);
  final length = view.getUint16(2, Endian.little);
  if (body.length != length) return null;
  return CarbitVideoCommand(view.getInt16(0, Endian.little), view.getInt32(4, Endian.little), body);
}

CarbitVideoAnswer carbitVideoAnswer(CarbitVideoCommand command) {
  final cmd = command.cmd;
  if (cmd == 16) {
    final picture = _picture(command.body);
    return CarbitVideoAnswer(
      CarbitVideoKind.reply,
      carbitVideoFrame(cmd + 1, command.id, picture.bytes),
      width: picture.width,
      height: picture.height,
    );
  }
  if (cmd == 48) {
    final payload = Uint8List(8);
    final view = ByteData.sublistView(payload);
    view.setInt32(0, 1, Endian.little);
    view.setInt32(4, 1, Endian.little);
    return CarbitVideoAnswer(CarbitVideoKind.reply, carbitVideoFrame(cmd + 1, command.id, payload));
  }
  if (cmd == 64 || cmd == 112) {
    return CarbitVideoAnswer(CarbitVideoKind.reply, carbitVideoFrame(cmd + 1, command.id, const []));
  }
  if (cmd == 96) {
    return CarbitVideoAnswer(CarbitVideoKind.reply, carbitVideoFrame(cmd + 1, command.id, utf8.encode('{"state":0}')));
  }
  if (cmd == 114) {
    return const CarbitVideoAnswer(CarbitVideoKind.frame, null);
  }
  if ((cmd & 1) == 0) {
    return CarbitVideoAnswer(CarbitVideoKind.reply, carbitVideoFrame(cmd + 1, command.id, const []));
  }
  return const CarbitVideoAnswer(CarbitVideoKind.ignore, null);
}

class _Picture {
  const _Picture(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

_Picture _picture(Uint8List body) {
  final padded = Uint8List(body.length < 32 ? 32 : body.length);
  padded.setRange(0, body.length, body);
  final view = ByteData.sublistView(padded);
  final width = view.getInt16(0, Endian.little) & ~15;
  final height = view.getInt16(2, Endian.little) & ~15;
  final codec = view.getInt32(8, Endian.little);
  final ext = body.length > 29 ? body[29] : 0;
  final payload = Uint8List(9);
  final out = ByteData.sublistView(payload);
  out.setInt32(0, codec == 0 ? 2 : codec, Endian.little);
  out.setInt16(4, width, Endian.little);
  out.setInt16(6, height, Endian.little);
  payload[8] = ext;
  return _Picture(payload, width, height);
}
