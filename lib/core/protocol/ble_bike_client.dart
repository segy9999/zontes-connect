import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:zontes_connect/core/platform/device_permissions.dart';
import 'package:zontes_connect/core/protocol/bike_control_client.dart';
import 'package:zontes_connect/core/protocol/nconnect_constants.dart';
import 'package:zontes_connect/core/protocol/zontes_identity.dart';
import 'package:zontes_connect/core/protocol/zontes_token.dart';
import 'package:zontes_connect/core/storage/credentials_store.dart';

/// أمر القفل زي NConnect: خدمة Nordic UART ثم `*BT,PKE,10,...#`.
final zontesBike = BleBikeControlClient();

class BleBikeControlClient extends ChangeNotifier implements BikeControlClient {
  BleBikeControlClient({CredentialsStore? store}) : _store = store ?? CredentialsStore();

  static final _service = Guid('6E400001-B5A3-F393-E0A9-E50E24DCCA9E');
  static final _writeUuid = Guid('6E400002-B5A3-F393-E0A9-E50E24DCCA9E');
  static final _notifyUuid = Guid('6E400003-B5A3-F393-E0A9-E50E24DCCA9E');

  final CredentialsStore _store;
  ZontesIdentity? _identity;
  String _pin = NConnectZontesConstants.knownBluetoothPin;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _write;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _linkSub;
  final _buffer = StringBuffer();
  final _lines = <String>[];
  var _connected = false;

  bool get isConnected => _connected;

  @override
  Future<void> pairFromQrPayload(String qrPayload, {String? pin6}) async {
    final identity = ZontesIdentity.parse(qrPayload);
    if (identity == null) throw BikeCommandException('badQr');
    _identity = identity;
    if (pin6 != null && pin6.isNotEmpty) _pin = pin6;
  }

  @override
  Future<void> connect() => _ensureLink();

  @override
  Future<void> unlock() => command(2);

  @override
  Future<void> lock() => command(1);

  @override
  Future<void> openTrunk() => command(6);

  @override
  Future<void> openFuelCap() => command(5);

  @override
  Future<void> findInParkingLot() => command(3);

  @override
  Future<void> rememberPin(String pin) async {
    final trimmed = pin.trim();
    if (trimmed.isEmpty) return;
    _pin = trimmed;
    await _store.savePin(trimmed);
  }

  @override
  Future<void> setAccentLight(int mode, int red, int green, int blue) async {
    await _ensureLink();
    await _writeFrame('AT+SET_RGB=$mode,$red,$green,$blue\r\n');
  }

  @override
  Future<double?> readPackVoltage() async {
    await _ensureLink();
    final identity = _identity;
    if (identity == null) throw BikeCommandException('needBikeQr');
    final salt = await _salt(identity.pke);
    final token = zontesCommandToken(pke: identity.pke, mcuHex: identity.mcuHex, saltHex: salt, pin: _pin);
    await _writeFrame('*BT,${identity.pke},10,001,7,$token#');
    final reply = await _waitLine((line) => line.contains(',001,'));
    final result = _field(reply, 5);
    if (result.isNotEmpty && result != '1') throw BikeCommandException('rejected');
    return packVoltageFromReply(reply);
  }

  Future<void> command(int id) async {
    await _ensureLink();
    final identity = _identity;
    if (identity == null) throw BikeCommandException('needBikeQr');
    final pins = <String>[_pin, if (_pin.isNotEmpty) ''];
    for (final pin in pins) {
      final salt = await _salt(identity.pke);
      final token = zontesCommandToken(
        pke: identity.pke,
        mcuHex: identity.mcuHex,
        saltHex: salt,
        pin: pin,
      );
      await _writeFrame('*BT,${identity.pke},10,001,$id,$token#');
      final reply = await _waitLine((line) => line.contains(',001,'));
      final result = _field(reply, 5);
      if (result == '1') return;
      if (pin == pins.last) throw BikeCommandException('rejected');
    }
  }

  @override
  Stream<BikeTelemetry> get telemetry => Stream.value(const BikeTelemetry());

  Future<void> _ensureLink() async {
    if (_identity == null) {
      final saved = await _store.loadBikeQr();
      if (saved != null) {
        final parsed = ZontesIdentity.parse(saved);
        if (parsed != null) _identity = parsed;
      }
    }
    final savedPin = await _store.loadPin();
    if (savedPin != null && savedPin.isNotEmpty) _pin = savedPin;
    final identity = _identity;
    if (identity == null) throw BikeCommandException('needBikeQr');
    if (_connected && _write != null && _device != null) return;

    final allowed = await requestDevicePermissions();
    if (!allowed) throw BikeCommandException('btDenied');
    if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
      throw BikeCommandException('btOff');
    }

    final found = Completer<BluetoothDevice?>();
    final scan = FlutterBluePlus.onScanResults.listen((results) {
      for (final result in results) {
        if (!_matches(result, identity)) continue;
        if (!found.isCompleted) found.complete(result.device);
      }
    });
    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
      await Future.any<void>([
        found.future.then((_) {}),
        FlutterBluePlus.isScanning.where((scanning) => !scanning).first.then((_) {}),
      ]);
    } finally {
      await FlutterBluePlus.stopScan();
      await scan.cancel();
    }
    final device = found.isCompleted ? await found.future : null;
    if (device == null) throw BikeCommandException('noBike');

    await device.connect(timeout: const Duration(seconds: 12), autoConnect: false);
    if (Platform.isAndroid) {
      try {
        await device.createBond();
      } catch (_) {}
    }
    _device = device;
    await _linkSub?.cancel();
    _linkSub = device.connectionState.listen((state) {
      _connected = state == BluetoothConnectionState.connected;
      if (state == BluetoothConnectionState.disconnected) {
        _write = null;
      }
      notifyListeners();
    });
    final services = await device.discoverServices();
    BluetoothCharacteristic? write;
    BluetoothCharacteristic? notify;
    for (final service in services) {
      if (service.uuid != _service) continue;
      for (final characteristic in service.characteristics) {
        if (characteristic.uuid == _writeUuid) write = characteristic;
        if (characteristic.uuid == _notifyUuid) notify = characteristic;
      }
    }
    if (write == null || notify == null) {
      throw BikeCommandException('noChannel');
    }
    await notify.setNotifyValue(true);
    await _notifySub?.cancel();
    _notifySub = notify.onValueReceived.listen(_onBytes);
    _write = write;
    _connected = true;
  }

  bool _matches(ScanResult result, ZontesIdentity identity) {
    final name = '${result.device.platformName} ${result.advertisementData.advName}';
    final upperName = name.toUpperCase();
    final pke = identity.pke.toUpperCase();
    final tail = pke.length >= 4 ? pke.substring(pke.length - 4) : pke;
    if (upperName.contains('PKE') && upperName.contains(tail)) return true;
    if (upperName.contains('ZONTES') || upperName.contains('TAYO')) return true;
    final needle = '${pke}0';
    for (final entry in result.advertisementData.manufacturerData.entries) {
      final payload = _hex(entry.value);
      final company = '${(entry.key & 255).toRadixString(16).padLeft(2, '0')}${((entry.key >> 8) & 255).toRadixString(16).padLeft(2, '0')}'.toUpperCase();
      if (payload.contains(needle)) return true;
      if (pke.length >= 8 && (payload.contains(pke) || '$company$payload'.contains(pke))) return true;
    }
    return false;
  }

  void _onBytes(List<int> bytes) {
    _buffer.write(String.fromCharCodes(bytes));
    var text = _buffer.toString();
    while (true) {
      final mark = text.indexOf('#');
      if (mark < 0) {
        if (text.length > 512) text = '';
        break;
      }
      _lines.add(text.substring(0, mark + 1));
      text = text.substring(mark + 1);
    }
    _buffer
      ..clear()
      ..write(text);
  }

  Future<String> _salt(String pke) async {
    await _writeFrame('*BT,$pke,10,008#');
    final line = await _waitLine((value) => value.contains('008,') && value.endsWith('#'));
    final salt = _field(line, 4);
    if (salt.isEmpty) throw BikeCommandException('noSalt');
    return salt;
  }

  Future<void> _writeFrame(String frame) async {
    final characteristic = _write;
    if (characteristic == null) throw BikeCommandException('noChannel');
    final bytes = frame.codeUnits;
    final mtu = _device?.mtuNow ?? 23;
    var size = mtu - 3;
    if (size < 20) size = 20;
    final withoutResponse = !characteristic.properties.write && characteristic.properties.writeWithoutResponse;
    for (var offset = 0; offset < bytes.length; offset += size) {
      final end = offset + size < bytes.length ? offset + size : bytes.length;
      await characteristic.write(bytes.sublist(offset, end), withoutResponse: withoutResponse);
    }
  }

  Future<String> _waitLine(bool Function(String line) test) async {
    final existing = _lines.indexWhere(test);
    if (existing >= 0) return _lines.removeAt(existing);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final index = _lines.indexWhere(test);
      if (index >= 0) return _lines.removeAt(index);
      if (!_connected) break;
    }
    throw BikeCommandException('noReply');
  }

  String _field(String line, int index) {
    final parts = line.split(',');
    if (parts.length <= index) return '';
    return parts[index].replaceAll('#', '').trim();
  }

  String _hex(List<int> bytes) {
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  }
}

/// A dotted pack voltage between 8 and 16. Protocol fields like `10` are ignored.
double? packVoltageFromReply(String line) {
  for (final match in RegExp(r'(?<!\d)(\d{1,2}\.\d{1,2})(?!\d)').allMatches(line)) {
    final value = double.tryParse(match.group(1)!);
    if (value != null && value >= 8 && value <= 16) return value;
  }
  return null;
}
