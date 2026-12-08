import CoreGraphics
import CoreMedia
import CoreText
import CoreVideo
import Foundation
import QuartzCore
import VideoToolbox

/// سطح بمقاس الشاشة زي العرض الافتراضي في NConnect، مش تسجيل شاشة الآيفون.
/// تسجيل ReplayKit مع Flutter بيطلع أسود، والعداد بيترسم هنا ويتشفّر H.264.
final class CarbitH264Capture: NSObject {
  static let shared = CarbitH264Capture()

  private let lock = NSLock()
  private var queue: [Data] = []
  private var session: VTCompressionSession?
  private var width: Int = 800
  private var height: Int = 480
  private var timer: DispatchSourceTimer?
  private var frameIndex: Int64 = 0
  private let drawQueue = DispatchQueue(label: "zontes.carbit.h264")

  func prepare(completion: @escaping (Bool) -> Void) {
    DispatchQueue.main.async { completion(true) }
  }

  func start(width: Int, height: Int) {
    let nextWidth = max(16, width & ~15)
    let nextHeight = max(16, height & ~15)
    drawQueue.async { [weak self] in
      guard let self else { return }
      if self.session != nil, self.width == nextWidth, self.height == nextHeight { return }
      self.width = nextWidth
      self.height = nextHeight
      self.stopEncoder()
      self.setupEncoder()
      self.startClock()
    }
  }

  func poll(timeoutMs: Int) -> Data? {
    lock.lock()
    defer { lock.unlock() }
    if queue.isEmpty { return nil }
    return queue.removeFirst()
  }

  func stop() {
    drawQueue.sync {
      timer?.cancel()
      timer = nil
      stopEncoder()
    }
    lock.lock()
    queue.removeAll()
    lock.unlock()
  }

  private func startClock() {
    timer?.cancel()
    let clock = DispatchSource.makeTimerSource(queue: drawQueue)
    clock.schedule(deadline: .now(), repeating: .milliseconds(66))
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
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 15 as CFNumber)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: 15 as CFNumber)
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
    let pts = CMTime(value: frameIndex, timescale: 15)
    frameIndex += 1
    let force = (frameIndex % 15 == 1)
    let options: CFDictionary? = force
      ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
      : nil
    VTCompressionSessionEncodeFrame(
      session,
      imageBuffer: pixel,
      presentationTimeStamp: pts,
      duration: CMTime(value: 1, timescale: 15),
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
    context.setFillColor(CGColor(red: 0.04, green: 0.06, blue: 0.10, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let w = CGFloat(width)
    let h = CGFloat(height)
    let radius = min(w, h) * 0.34
    let center = CGPoint(x: w * 0.32, y: h * 0.50)
    context.setStrokeColor(CGColor(red: 0.15, green: 0.75, blue: 0.85, alpha: 1))
    context.setLineWidth(max(4, h * 0.012))
    context.addArc(center: center, radius: radius, startAngle: .pi * 0.75, endAngle: .pi * 2.25, clockwise: false)
    context.strokePath()
    let now = Date()
    let clock = DateFormatter()
    clock.dateFormat = "HH:mm"
    let stamp = clock.string(from: now)
    draw(
      "E368",
      in: CGRect(x: w * 0.58, y: h * 0.62, width: w * 0.36, height: h * 0.16),
      size: h * 0.09,
      context: context
    )
    draw(
      stamp,
      in: CGRect(x: w * 0.58, y: h * 0.28, width: w * 0.36, height: h * 0.28),
      size: h * 0.18,
      context: context
    )
    draw(
      "km/h",
      in: CGRect(x: center.x - radius, y: center.y - radius * 0.55, width: radius * 2, height: radius * 0.4),
      size: h * 0.07,
      context: context
    )
  }

  private func draw(_ text: String, in rect: CGRect, size: CGFloat, context: CGContext) {
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    let color = CGColor(red: 0.85, green: 0.95, blue: 1, alpha: 1)
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: color,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    context.textPosition = CGPoint(x: rect.minX, y: rect.minY)
    CTLineDraw(line, context)
  }

  private func appendFrame(_ data: Data) {
    lock.lock()
    if queue.count >= 8 { queue.removeFirst() }
    queue.append(data)
    lock.unlock()
  }

  private static let encodeOutput: VTCompressionOutputCallback = { refCon, _, status, _, sampleBuffer in
    guard status == noErr, let refCon, let sampleBuffer else { return }
    let capture = Unmanaged<CarbitH264Capture>.fromOpaque(refCon).takeUnretainedValue()
    guard var data = capture.annexB(from: sampleBuffer) else { return }
    let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
    let notSync = (attachments as NSArray?)?.firstObject as? [AnyHashable: Any]
    let key = (notSync?[kCMSampleAttachmentKey_NotSync] as? Bool) != true
    if key, var sets = capture.parameterSets(from: sampleBuffer) {
      sets.append(data)
      data = sets
    }
    capture.appendFrame(data)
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
