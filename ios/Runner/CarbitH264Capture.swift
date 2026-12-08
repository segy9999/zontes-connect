import CoreGraphics
import CoreLocation
import CoreMedia
import CoreText
import CoreVideo
import Foundation
import MapKit
import UIKit
import VideoToolbox

/// عداد أفقي مترسم في CVPixelBuffer (مش شاشة الآيفون) ومتشفّر H.264 بـ VideoToolbox.
final class CarbitH264Capture: NSObject {
  static let shared = CarbitH264Capture()

  private struct EncodedFrame {
    let bytes: Data
    let key: Bool
  }

  private let lock = NSLock()
  private var queue: [EncodedFrame] = []
  private var lastKey: Data?
  private var session: VTCompressionSession?
  private var width: Int = 800
  private var height: Int = 480
  private var timer: DispatchSourceTimer?
  private var frameIndex: Int64 = 0
  private var forceNextKey = false
  private var running = false
  private let drawQueue = DispatchQueue(label: "zontes.carbit.h264")
  private let fps: Int32 = 20
  private let queueLimit = 3
  private var speedKmh = 0
  private var storedPath: String?
  private var background: CGImage?
  private var mapOnly = false
  private var mapCenter: CLLocationCoordinate2D?
  private var course: CLLocationDirection = -1
  private var mapImage: CGImage?
  private var mapImageSize = CGSize.zero
  private var snapshotter: MKMapSnapshotter?
  private var lastSnapshotAt = Date.distantPast
  private var lastSnapshotCoord: CLLocationCoordinate2D?
  private let locationManager = CLLocationManager()
  private var locating = false
  private let clockFormat: DateFormatter = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "HH:mm"
    return format
  }()

  func prepare(completion: @escaping (Bool) -> Void) {
    DispatchQueue.main.async { completion(true) }
  }

  func start(width: Int, height: Int) {
    beginLocation()
    let nextWidth = max(16, width & ~15)
    let nextHeight = max(16, height & ~15)
    drawQueue.async { [weak self] in
      guard let self else { return }
      self.lock.lock()
      self.forceNextKey = true
      self.lock.unlock()
      if self.session != nil, self.width == nextWidth, self.height == nextHeight { return }
      self.width = nextWidth
      self.height = nextHeight
      self.stopEncoder()
      self.lock.lock()
      self.queue.removeAll()
      self.lastKey = nil
      self.running = true
      self.forceNextKey = true
      self.lock.unlock()
      self.setupEncoder()
      if self.session != nil {
        self.startClock()
      }
    }
  }

  func requestSync() {
    lock.lock()
    forceNextKey = true
    lock.unlock()
  }

  /// سرعة GPS، صورة خلف العداد فقط، وخرائط أبل. الخريطة مش رسمة طريق.
  func setMeter(speedKmh: Int, backgroundPath: String?, latitude: Double, longitude: Double, hasCoord: Bool, mapOnly: Bool) {
    let clamped = min(220, max(0, speedKmh))
    lock.lock()
    self.speedKmh = clamped
    let layoutChanged = mapOnly != self.mapOnly
    self.mapOnly = mapOnly
    if hasCoord, (-90...90).contains(latitude), (-180...180).contains(longitude) {
      mapCenter = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    let pathChanged = backgroundPath != storedPath
    if pathChanged { storedPath = backgroundPath }
    lock.unlock()
    if layoutChanged || pathChanged {
      let path = backgroundPath
      drawQueue.async { [weak self] in
        guard let self else { return }
        if layoutChanged {
          self.snapshotter?.cancel()
          self.snapshotter = nil
          self.mapImage = nil
          self.mapImageSize = .zero
          self.requestSync()
        }
        if pathChanged { self.applyBackground(path) }
      }
    }
  }

  /// يرجع الإطار التالي فورًا. الطابور الفاضي يعيد آخر إطار مفتاح من غير انتظار مشغول.
  func poll(timeoutMs: Int) -> Data? {
    lock.lock()
    defer { lock.unlock() }
    if !queue.isEmpty {
      return queue.removeFirst().bytes
    }
    if timeoutMs < 0 { return nil }
    return lastKey
  }

  func stop() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.locationManager.stopUpdatingLocation()
      self.locating = false
    }
    drawQueue.sync {
      timer?.cancel()
      timer = nil
      snapshotter?.cancel()
      snapshotter = nil
      lock.lock()
      running = false
      lock.unlock()
      stopEncoder()
    }
    lock.lock()
    queue.removeAll()
    lastKey = nil
    lock.unlock()
  }

  private func startClock() {
    timer?.cancel()
    let clock = DispatchSource.makeTimerSource(queue: drawQueue)
    let interval = max(1, 1000 / Int(fps))
    clock.schedule(deadline: .now(), repeating: .milliseconds(interval), leeway: .milliseconds(4))
    clock.setEventHandler { [weak self] in
      self?.renderFrame()
    }
    timer = clock
    clock.resume()
  }

  private func setupEncoder() {
    var newSession: VTCompressionSession?
    let bufferAttrs: [CFString: Any] = [
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey: width,
      kCVPixelBufferHeightKey: height,
      kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
    ]
    let status = VTCompressionSessionCreate(
      allocator: kCFAllocatorDefault,
      width: Int32(width),
      height: Int32(height),
      codecType: kCMVideoCodecType_H264,
      encoderSpecification: nil,
      imageBufferAttributes: bufferAttrs as CFDictionary,
      compressedDataAllocator: nil,
      outputCallback: CarbitH264Capture.encodeOutput,
      refcon: Unmanaged.passUnretained(self).toOpaque(),
      compressionSessionOut: &newSession
    )
    guard status == noErr, let newSession else { return }
    session = newSession
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_H264EntropyMode, value: kVTH264EntropyMode_CAVLC)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_AverageBitRate, value: 3_000_000 as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: 20 as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 20 as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: 1 as CFNumber)
    VTCompressionSessionPrepareToEncodeFrames(newSession)
    frameIndex = 0
  }

  private func stopEncoder() {
    if let session {
      VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
      VTCompressionSessionInvalidate(session)
      self.session = nil
    }
  }

  private func consumeSync() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    let sync = forceNextKey
    forceNextKey = false
    return sync
  }

  private func renderFrame() {
    guard let session else { return }
    var pixel: CVPixelBuffer?
    let attrs: [CFString: Any] = [
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey: width,
      kCVPixelBufferHeightKey: height,
      kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
    ]
    guard CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pixel) == kCVReturnSuccess,
          let pixel else { return }
    drawGauge(into: pixel)
    let pts = CMTime(value: frameIndex, timescale: fps)
    let index = frameIndex
    frameIndex += 1
    let force = consumeSync() || index == 0 || index % Int64(fps) == 0
    let options: CFDictionary? = force
      ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
      : nil
    VTCompressionSessionEncodeFrame(
      session,
      imageBuffer: pixel,
      presentationTimeStamp: pts,
      duration: CMTime(value: 1, timescale: fps),
      frameProperties: options,
      sourceFrameRefcon: nil,
      infoFlagsOut: nil
    )
  }

  private func drawGauge(into pixel: CVPixelBuffer) {
    CVPixelBufferLockBaseAddress(pixel, [])
    defer { CVPixelBufferUnlockBaseAddress(pixel, []) }
    guard let base = CVPixelBufferGetBaseAddress(pixel) else { return }
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixel)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let context = CGContext(
      data: base,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: bytesPerRow,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    ) else { return }

    let canvas = CGSize(width: CGFloat(width), height: CGFloat(height))
    let layout = readLayout()
    context.setFillColor(CGColor(red: 0.027, green: 0.031, blue: 0.047, alpha: 1))
    context.fill(CGRect(origin: .zero, size: canvas))
    refreshMapIfNeeded(canvas: canvas, mapOnly: layout.mapOnly)
    let mapRect = mapPanel(canvas: canvas, mapOnly: layout.mapOnly)
    if !layout.mapOnly {
      let gauge = CGRect(x: 0, y: 0, width: canvas.width * 0.46, height: canvas.height)
      drawPhoto(in: context, clip: gauge)
      drawSpeedometer(in: context, gauge: gauge, speed: layout.speed)
      drawClock(in: context, box: CGRect(x: gauge.minX + 10, y: 12, width: gauge.width - 20, height: gauge.height * 0.16))
    }
    drawAppleMap(in: context, rect: mapRect)
    drawPuck(in: context, at: CGPoint(x: mapRect.midX, y: mapRect.midY), course: layout.course)
    if layout.mapOnly {
      drawSpeedChip(in: context, canvas: canvas, speed: layout.speed)
    }
  }

  private func beginLocation() {
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.locating else { return }
      self.locating = true
      self.locationManager.delegate = self
      self.locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
      self.locationManager.activityType = .automotiveNavigation
      self.locationManager.distanceFilter = 8
      if self.locationManager.authorizationStatus == .notDetermined {
        self.locationManager.requestWhenInUseAuthorization()
      }
      self.locationManager.startUpdatingLocation()
    }
  }

  private func readLayout() -> (mapOnly: Bool, speed: Int, course: CLLocationDirection) {
    lock.lock()
    defer { lock.unlock() }
    return (mapOnly, speedKmh, course)
  }

  private func mapPanel(canvas: CGSize, mapOnly: Bool) -> CGRect {
    if mapOnly { return CGRect(origin: .zero, size: canvas) }
    return CGRect(x: canvas.width * 0.48, y: canvas.height * 0.06, width: canvas.width * 0.48, height: canvas.height * 0.88)
  }

  /// لقطة MapKit مش رسم طريق. تتجدد كل شوية ولما الموبايل يتحرك.
  private func refreshMapIfNeeded(canvas: CGSize, mapOnly: Bool) {
    let rect = mapPanel(canvas: canvas, mapOnly: mapOnly)
    let size = CGSize(width: max(64, floor(rect.width)), height: max(64, floor(rect.height)))
    lock.lock()
    let center = mapCenter
    lock.unlock()
    guard let center = center else { return }
    if snapshotter != nil { return }
    let moved: Bool
    if let last = lastSnapshotCoord {
      moved = CLLocation(latitude: last.latitude, longitude: last.longitude)
        .distance(from: CLLocation(latitude: center.latitude, longitude: center.longitude)) > 20
    } else {
      moved = true
    }
    let stale = Date().timeIntervalSince(lastSnapshotAt) > 4
    let resized = abs(mapImageSize.width - size.width) > 2 || abs(mapImageSize.height - size.height) > 2
    if !moved, !stale, !resized, mapImage != nil { return }
    let options = MKMapSnapshotter.Options()
    options.region = MKCoordinateRegion(center: center, latitudinalMeters: 450, longitudinalMeters: 450)
    options.size = size
    options.scale = 1
    options.mapType = .standard
    let shot = MKMapSnapshotter(options: options)
    snapshotter = shot
    let captured = center
    shot.start(with: drawQueue) { [weak self] snapshot, _ in
      guard let self else { return }
      self.snapshotter = nil
      self.lastSnapshotAt = Date()
      self.lastSnapshotCoord = captured
      if let image = snapshot?.image.cgImage {
        self.mapImage = image
        self.mapImageSize = size
        self.requestSync()
      }
    }
  }

  private func drawAppleMap(in context: CGContext, rect: CGRect) {
    context.saveGState()
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    let flipped = CGRect(x: rect.minX, y: CGFloat(height) - rect.maxY, width: rect.width, height: rect.height)
    let radius = rect.width > CGFloat(width) * 0.9 ? 0 : CGFloat(height) * 0.04
    context.addPath(CGPath(roundedRect: flipped, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.clip()
    if let image = mapImage {
      context.interpolationQuality = .medium
      context.draw(image, in: flipped)
    } else {
      context.setFillColor(CGColor(red: 0.08, green: 0.1, blue: 0.13, alpha: 1))
      context.fill(flipped)
    }
    context.restoreGState()
  }

  private func drawPuck(in context: CGContext, at center: CGPoint, course: CLLocationDirection) {
    if course >= 0 {
      let angle = CGFloat.pi / 2 - CGFloat(course) * .pi / 180
      context.setFillColor(CGColor(red: 0.0, green: 0.48, blue: 1, alpha: 0.9))
      context.move(to: point(center, angle, 16))
      context.addLine(to: point(center, angle + 2.4, 7))
      context.addLine(to: point(center, angle - 2.4, 7))
      context.closePath()
      context.fillPath()
    }
    context.setFillColor(CGColor(red: 0.0, green: 0.48, blue: 1, alpha: 1))
    context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.setLineWidth(2)
    context.addArc(center: center, radius: 6, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.drawPath(using: .fillStroke)
  }

  private func drawSpeedChip(in context: CGContext, canvas: CGSize, speed: Int) {
    let box = CGRect(x: 16, y: 14, width: min(210, canvas.width * 0.34), height: canvas.height * 0.24)
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
    context.addPath(CGPath(roundedRect: box, cornerWidth: 12, cornerHeight: 12, transform: nil))
    context.fillPath()
    let ink = CGColor(red: 0.95, green: 0.97, blue: 1, alpha: 1)
    draw("\(speed)", at: CGPoint(x: box.minX + 14, y: box.midY + 4), size: canvas.height * 0.11, context: context, color: ink, center: false)
    draw("km/h", at: CGPoint(x: box.maxX - 54, y: box.midY + 6), size: canvas.height * 0.045, context: context, color: ink, center: false)
    draw(clockFormat.string(from: Date()), at: CGPoint(x: box.minX + 14, y: box.minY + 8), size: canvas.height * 0.05, context: context, color: ink, center: false)
  }

  private func applyBackground(_ path: String?) {
    guard let path, !path.isEmpty, let image = UIImage(contentsOfFile: path) else {
      background = nil
      requestSync()
      return
    }
    let longest = max(image.size.width, image.size.height)
    let ratio = longest > 1280 ? 1280 / longest : 1
    let target = CGSize(width: max(1, image.size.width * ratio), height: max(1, image.size.height * ratio))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: target, format: format)
    let normalized = renderer.image { _ in
      image.draw(in: CGRect(origin: .zero, size: target))
    }
    background = normalized.cgImage
    requestSync()
  }

  private func drawPhoto(in context: CGContext, clip: CGRect) {
    guard let image = background, clip.width > 1, clip.height > 1 else { return }
    let iw = CGFloat(image.width)
    let ih = CGFloat(image.height)
    guard iw > 0, ih > 0 else { return }
    let scale = max(clip.width / iw, clip.height / ih)
    let dw = iw * scale
    let dh = ih * scale
    context.saveGState()
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    let flipped = CGRect(x: clip.minX, y: CGFloat(height) - clip.maxY, width: clip.width, height: clip.height)
    context.clip(to: flipped)
    context.interpolationQuality = .medium
    context.draw(image, in: CGRect(x: flipped.midX - dw / 2, y: flipped.midY - dh / 2, width: dw, height: dh))
    context.restoreGState()
  }

  private func drawClock(in context: CGContext, box: CGRect) {
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
    context.addPath(CGPath(roundedRect: box, cornerWidth: 10, cornerHeight: 10, transform: nil))
    context.fillPath()
    draw(clockFormat.string(from: Date()), at: CGPoint(x: box.midX, y: box.midY - box.height * 0.2), size: box.height * 0.55, context: context, color: CGColor(red: 0.95, green: 0.97, blue: 1, alpha: 1), center: true)
  }

  private func drawSpeedometer(in context: CGContext, gauge: CGRect, speed: Int) {
    let h = gauge.height
    let radius = min(gauge.width * 0.36, gauge.height * 0.30)
    let center = CGPoint(x: gauge.midX, y: gauge.midY + h * 0.04)
    let fraction = CGFloat(min(max(speed, 0), 160)) / 160
    let start = CGFloat.pi * 1.25
    let travel = CGFloat.pi * 1.5
    let ring = CGColor(red: 0.18, green: 0.78, blue: 0.86, alpha: 1)
    let dim = CGColor(red: 0.45, green: 0.62, blue: 0.70, alpha: 1)
    let amber = CGColor(red: 1, green: 0.55, blue: 0.16, alpha: 1)

    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
    context.addArc(center: center, radius: radius * 1.08, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.fillPath()

    context.setStrokeColor(CGColor(red: 0.10, green: 0.16, blue: 0.20, alpha: 1))
    context.setLineWidth(max(10, h * 0.028))
    context.addArc(center: center, radius: radius, startAngle: start, endAngle: start - travel, clockwise: true)
    context.strokePath()

    if fraction > 0 {
      context.setStrokeColor(ring)
      context.setLineWidth(max(4, h * 0.012))
      context.addArc(center: center, radius: radius, startAngle: start, endAngle: start - travel * fraction, clockwise: true)
      context.strokePath()
    }

    context.setStrokeColor(dim)
    context.setLineWidth(max(2, h * 0.005))
    for tick in 0...8 {
      let angle = start - travel * CGFloat(tick) / 8
      let inner = radius * (tick % 2 == 0 ? 0.76 : 0.84)
      let outer = radius * 0.95
      context.move(to: point(center, angle, inner))
      context.addLine(to: point(center, angle, outer))
    }
    context.strokePath()

    let needle = start - travel * fraction
    context.setStrokeColor(amber)
    context.setLineWidth(max(3, h * 0.012))
    context.setLineCap(.round)
    context.move(to: center)
    context.addLine(to: point(center, needle, radius * 0.78))
    context.strokePath()
    context.setLineCap(.butt)

    context.setFillColor(ring)
    context.addArc(center: center, radius: max(4, radius * 0.07), startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.fillPath()

    let ink = CGColor(red: 0.90, green: 0.96, blue: 1, alpha: 1)
    draw("\(speed)", at: CGPoint(x: center.x, y: center.y - radius * 0.22), size: h * 0.11, context: context, color: ink, center: true)
    draw("km/h", at: CGPoint(x: center.x, y: center.y - radius * 0.48), size: h * 0.055, context: context, color: ring, center: true)
  }

  private func point(_ center: CGPoint, _ angle: CGFloat, _ radius: CGFloat) -> CGPoint {
    CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
  }

  private func draw(_ text: String, at point: CGPoint, size: CGFloat, context: CGContext, color: CGColor, center: Bool) {
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: color,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    var x = point.x
    if center {
      let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
      x -= width / 2
    }
    context.textMatrix = .identity
    context.textPosition = CGPoint(x: x, y: point.y)
    CTLineDraw(line, context)
  }

  private func appendFrame(_ data: Data, key: Bool) {
    lock.lock()
    defer { lock.unlock() }
    guard running else { return }
    if key {
      lastKey = data
      queue.removeAll()
    }
    queue.append(EncodedFrame(bytes: data, key: key))
    while queue.count > queueLimit {
      if queue.first?.key == true, queue.count > 1 {
        queue.remove(at: 1)
      } else {
        queue.removeFirst()
      }
    }
  }

  private static let encodeOutput: VTCompressionOutputCallback = { refCon, _, status, _, sampleBuffer in
    guard status == noErr, let refCon, let sampleBuffer else { return }
    let capture = Unmanaged<CarbitH264Capture>.fromOpaque(refCon).takeUnretainedValue()
    guard var data = capture.annexB(from: sampleBuffer) else { return }
    let key = capture.isKeyframe(sampleBuffer)
    if key, var sets = capture.parameterSets(from: sampleBuffer) {
      sets.append(data)
      data = sets
    }
    capture.appendFrame(data, key: key)
  }

  private func isKeyframe(_ sample: CMSampleBuffer) -> Bool {
    let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as NSArray?
    guard let first = attachments?.firstObject as? [AnyHashable: Any] else { return true }
    let raw = first[kCMSampleAttachmentKey_NotSync]
    if let flag = raw as? Bool { return !flag }
    if let flag = raw as? NSNumber { return !flag.boolValue }
    return true
  }

  private func parameterSets(from sample: CMSampleBuffer) -> Data? {
    guard let format = CMSampleBufferGetFormatDescription(sample) else { return nil }
    var count = 0
    guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
      format,
      parameterSetIndex: 0,
      parameterSetPointerOut: nil,
      parameterSetSizeOut: nil,
      parameterSetCountOut: &count,
      nalUnitHeaderLengthOut: nil
    ) == noErr, count > 0 else { return nil }
    var out = Data()
    for index in 0..<count {
      var pointer: UnsafePointer<UInt8>?
      var size = 0
      guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
        format,
        parameterSetIndex: index,
        parameterSetPointerOut: &pointer,
        parameterSetSizeOut: &size,
        parameterSetCountOut: nil,
        nalUnitHeaderLengthOut: nil
      ) == noErr, let pointer else { continue }
      out.append(contentsOf: [0, 0, 0, 1])
      out.append(pointer, count: size)
    }
    return out.isEmpty ? nil : out
  }

  private func annexB(from sample: CMSampleBuffer) -> Data? {
    guard let block = CMSampleBufferGetDataBuffer(sample) else { return nil }
    var length = 0
    var dataPointer: UnsafeMutablePointer<Int8>?
    guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer) == noErr,
          let dataPointer else { return nil }
    let raw = Data(bytes: dataPointer, count: length)
    var out = Data()
    var offset = 0
    while offset + 4 <= raw.count {
      let nalLen = raw.withUnsafeBytes { ptr -> UInt32 in
        ptr.load(fromByteOffset: offset, as: UInt32.self).bigEndian
      }
      offset += 4
      let size = Int(nalLen)
      if size <= 0 || offset + size > raw.count { break }
      out.append(contentsOf: [0, 0, 0, 1])
      out.append(raw.subdata(in: offset..<(offset + size)))
      offset += size
    }
    return out.isEmpty ? nil : out
  }
}

extension CarbitH264Capture: CLLocationManagerDelegate {
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let loc = locations.last else { return }
    lock.lock()
    if loc.speed >= 0 {
      speedKmh = min(220, Int((loc.speed * 3.6).rounded()))
    }
    mapCenter = loc.coordinate
    course = loc.course
    lock.unlock()
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let status = manager.authorizationStatus
    if status == .authorizedAlways || status == .authorizedWhenInUse {
      manager.startUpdatingLocation()
    }
  }
}
