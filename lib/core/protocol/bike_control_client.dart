/// Bluetooth: فتح/قفل، صندوق، غطاء خزان، إيجاد الدراجة، إضاءة، جهد البطارية.
class BikeCommandException implements Exception {
  BikeCommandException(this.code);

  final String code;
}

abstract class BikeControlClient {
  Future<void> pairFromQrPayload(String qrPayload, {String? pin6});

  Future<void> connect();

  Future<void> unlock();
  Future<void> lock();
  Future<void> openTrunk();
  Future<void> openFuelCap();
  Future<void> findInParkingLot();

  Future<void> rememberPin(String pin);

  /// NConnect writes `AT+SET_RGB=mode,r,g,b` on the same lock channel.
  Future<void> setAccentLight(int mode, int red, int green, int blue);

  /// Status query 7. A dotted 8–16V reading, or null when the reply has none.
  Future<double?> readPackVoltage();

  Stream<BikeTelemetry> get telemetry;
}

class BikeTelemetry {
  const BikeTelemetry({
    this.batteryVoltage,
    this.tyrePressureFront,
    this.tyrePressureRear,
  });

  final double? batteryVoltage;
  final double? tyrePressureFront;
  final double? tyrePressureRear;
}

class StubBikeControlClient implements BikeControlClient {
  @override
  Future<void> pairFromQrPayload(String qrPayload, {String? pin6}) async {}

  @override
  Future<void> connect() async {}

  @override
  Future<void> unlock() async {}

  @override
  Future<void> lock() async {}

  @override
  Future<void> openTrunk() async {}

  @override
  Future<void> openFuelCap() async {}

  @override
  Future<void> findInParkingLot() async {}

  @override
  Future<void> rememberPin(String pin) async {}

  @override
  Future<void> setAccentLight(int mode, int red, int green, int blue) async {}

  @override
  Future<double?> readPackVoltage() async => null;

  @override
  Stream<BikeTelemetry> get telemetry =>
      Stream.value(const BikeTelemetry());
}