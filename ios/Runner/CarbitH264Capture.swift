import CoreGraphics
import CoreMedia
import CoreText
import CoreVideo
import Foundation
import QuartzCore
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

  func prepare(completion: @escaping (Bool) -> Void) {
    DispatchQueue.main.async { completion(true) }
  }

  func start(width: Int, height: Int) {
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
    drawQueue.sync {
      timer?.cancel()
      timer = nil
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
    let bitrate = 3_000_000
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_H264EntropyMode, value: kVTH264EntropyMode_CAVLC)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: fps as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: fps as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: 1.0 as CFNumber)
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

    let w = CGFloat(width)
    let h = CGFloat(height)
    context.setFillColor(CGColor(red: 0.027, green: 0.031, blue: 0.047, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: w, height: h))

    let sweep = CGFloat((sin(CACurrentMediaTime() * 0.45) + 1) * 0.5)
    let speed = Int((sweep * 160).rounded())
    drawSpeedometer(in: context, canvas: CGSize(width: w, height: h), sweep: sweep, speed: speed)
    drawMap(in: context, canvas: CGSize(width: w, height: h), sweep: sweep)
  }

  private func drawSpeedometer(in context: CGContext, canvas: CGSize, sweep: CGFloat, speed: Int) {
    let w = canvas.width
    let h = canvas.height
    let radius = min(w * 0.30, h * 0.40)
    let center = CGPoint(x: w * 0.30, y: h * 0.48)
    let start = CGFloat.pi * 1.25
    let travel = CGFloat.pi * 1.5
    let ring = CGColor(red: 0.18, green: 0.78, blue: 0.86, alpha: 1)
    let dim = CGColor(red: 0.45, green: 0.62, blue: 0.70, alpha: 1)
    let amber = CGColor(red: 1, green: 0.55, blue: 0.16, alpha: 1)

    context.setStrokeColor(CGColor(red: 0.10, green: 0.16, blue: 0.20, alpha: 1))
    context.setLineWidth(max(10, h * 0.028))
    context.addArc(center: center, radius: radius, startAngle: start, endAngle: start - travel, clockwise: true)
    context.strokePath()

    context.setStrokeColor(ring)
    context.setLineWidth(max(4, h * 0.012))
    context.addArc(center: center, radius: radius, startAngle: start, endAngle: start - travel, clockwise: true)
    context.strokePath()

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

    let needle = start - travel * sweep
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

  private func drawMap(in context: CGContext, canvas: CGSize, sweep: CGFloat) {
    let w = canvas.width
    let h = canvas.height
    let panel = CGRect(x: w * 0.54, y: h * 0.10, width: w * 0.40, height: h * 0.80)
    let road = CGColor(red: 0.62, green: 0.78, blue: 0.70, alpha: 1)
    let lane = CGColor(red: 0.95, green: 0.78, blue: 0.28, alpha: 1)
    let marker = CGColor(red: 0.20, green: 0.85, blue: 0.95, alpha: 1)

    context.saveGState()
    context.addPath(CGPath(roundedRect: panel, cornerWidth: h * 0.04, cornerHeight: h * 0.04, transform: nil))
    context.setFillColor(CGColor(red: 0.05, green: 0.09, blue: 0.08, alpha: 1))
    context.fillPath()
    context.addPath(CGPath(roundedRect: panel, cornerWidth: h * 0.04, cornerHeight: h * 0.04, transform: nil))
    context.clip()

    context.setStrokeColor(CGColor(red: 0.16, green: 0.24, blue: 0.22, alpha: 1))
    context.setLineWidth(1)
    let rows = 6
    for row in 1..<rows {
      let y = panel.minY + panel.height * CGFloat(row) / CGFloat(rows)
      context.move(to: CGPoint(x: panel.minX, y: y))
      context.addLine(to: CGPoint(x: panel.maxX, y: y))
    }
    context.strokePath()

    context.setLineCap(.round)
    context.setStrokeColor(road)
    context.setLineWidth(max(7, h * 0.028))
    context.move(to: CGPoint(x: panel.minX + panel.width * 0.18, y: panel.minY + 6))
    context.addCurve(
      to: CGPoint(x: panel.minX + panel.width * 0.72, y: panel.maxY - 6),
      control1: CGPoint(x: panel.minX + panel.width * 0.92, y: panel.minY + panel.height * 0.28),
      control2: CGPoint(x: panel.minX + panel.width * 0.08, y: panel.minY + panel.height * 0.62)
    )
    context.strokePath()

    context.setStrokeColor(lane)
    context.setLineWidth(max(2, h * 0.006))
    context.setLineDash(phase: 0, lengths: [max(6, h * 0.02), max(5, h * 0.016)])
    context.move(to: CGPoint(x: panel.minX + panel.width * 0.18, y: panel.minY + 6))
    context.addCurve(
      to: CGPoint(x: panel.minX + panel.width * 0.72, y: panel.maxY - 6),
      control1: CGPoint(x: panel.minX + panel.width * 0.92, y: panel.minY + panel.height * 0.28),
      control2: CGPoint(x: panel.minX + panel.width * 0.08, y: panel.minY + panel.height * 0.62)
    )
    context.strokePath()
    context.setLineDash(phase: 0, lengths: [])

    context.setStrokeColor(road)
    context.setLineWidth(max(4, h * 0.014))
    context.move(to: CGPoint(x: panel.minX + 4, y: panel.minY + panel.height * 0.72))
    context.addQuadCurve(
      to: CGPoint(x: panel.maxX - 4, y: panel.minY + panel.height * 0.38),
      control: CGPoint(x: panel.midX, y: panel.minY + panel.height * 0.18)
    )
    context.strokePath()

    let along = 0.18 + 0.55 * sweep
    let markerPoint = CGPoint(
      x: panel.minX + panel.width * along,
      y: panel.minY + panel.height * (0.22 + 0.5 * (1 - sweep))
    )
    context.setFillColor(marker)
    context.addArc(center: markerPoint, radius: max(4, h * 0.022), startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.fillPath()
    context.restoreGState()

    context.setStrokeColor(CGColor(red: 0.20, green: 0.55, blue: 0.58, alpha: 1))
    context.setLineWidth(max(2, h * 0.006))
    context.addPath(CGPath(roundedRect: panel, cornerWidth: h * 0.04, cornerHeight: h * 0.04, transform: nil))
    context.strokePath()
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
