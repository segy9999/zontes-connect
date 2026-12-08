import CoreMedia
import Foundation
import ReplayKit
import VideoToolbox

/// طابور إطارات H.264 مثل `C3548zp` في NConnect؛ المصدر ReplayKit + VideoToolbox على iOS.
final class CarbitH264Capture: NSObject {
  static let shared = CarbitH264Capture()

  private let lock = NSLock()
  private var queue: [Data] = []
  private var lastKeyframe: Data?
  private var session: VTCompressionSession?
  private var width: Int32 = 0
  private var height: Int32 = 0
  private var encoding = false
  private var captureActive = false

  func prepare(completion: @escaping (Bool) -> Void) {
    let recorder = RPScreenRecorder.shared()
    recorder.isMicrophoneEnabled = false
    guard recorder.isAvailable else {
      DispatchQueue.main.async { completion(false) }
      return
    }
    if captureActive {
      DispatchQueue.main.async { completion(true) }
      return
    }
    recorder.startCapture(handler: { [weak self] sample, type, _ in
      guard let self = self, type == .video, self.encoding else { return }
      self.encode(sample: sample)
    }, completionHandler: { error in
      self.captureActive = error == nil
      DispatchQueue.main.async { completion(error == nil) }
    })
  }

  func start(width: Int, height: Int) {
    stopEncoder()
    self.width = Int32(max(16, width & ~15))
    self.height = Int32(max(16, height & ~15))
    encoding = true
    lock.lock()
    queue.removeAll()
    lock.unlock()
    setupEncoder()
  }

  func poll(timeoutMs: Int) -> Data? {
    let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)
    while Date() < deadline {
      lock.lock()
      if !queue.isEmpty {
        let frame = queue.removeFirst()
        lock.unlock()
        return frame
      }
      let stale = lastKeyframe
      lock.unlock()
      if let stale, timeoutMs >= 250 {
        return stale
      }
      Thread.sleep(forTimeInterval: 0.02)
    }
    lock.lock()
    defer { lock.unlock() }
    return queue.first
  }

  func stop() {
    encoding = false
    stopEncoder()
    if captureActive {
      RPScreenRecorder.shared().stopCapture { _ in }
      captureActive = false
    }
    lock.lock()
    queue.removeAll()
    lastKeyframe = nil
    lock.unlock()
  }

  private func setupEncoder() {
    var newSession: VTCompressionSession?
    let status = VTCompressionSessionCreate(
      allocator: kCFAllocatorDefault,
      width: width,
      height: height,
      codecType: kCMVideoCodecType_H264,
      encoderSpecification: nil,
      imageBufferAttributes: nil,
      compressedDataAllocator: nil,
      outputCallback: CarbitH264Capture.encodeOutput,
      refcon: Unmanaged.passUnretained(self).toOpaque(),
      compressionSessionOut: &newSession
    )
    guard status == noErr, let newSession else { return }
    session = newSession
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
    VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
    VTCompressionSessionPrepareToEncodeFrames(newSession)
  }

  private func stopEncoder() {
    if let session {
      VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
      VTCompressionSessionInvalidate(session)
      self.session = nil
    }
  }

  private func encode(sample: CMSampleBuffer) {
    guard let session, let imageBuffer = CMSampleBufferGetImageBuffer(sample) else { return }
    let presentation = CMSampleBufferGetPresentationTimeStamp(sample)
    VTCompressionSessionEncodeFrame(
      session,
      imageBuffer: imageBuffer,
      presentationTimeStamp: presentation,
      duration: .invalid,
      frameProperties: nil,
      sourceFrameRefcon: nil,
      infoFlagsOut: nil
    )
  }

  private func appendFrame(_ data: Data, key: Bool) {
    lock.lock()
    if key { lastKeyframe = data }
    if queue.count >= 15 {
      queue.removeFirst()
    }
    queue.append(data)
    lock.unlock()
  }

  private static let encodeOutput: VTCompressionOutputCallback = { refCon, _, status, _, sampleBuffer in
    guard status == noErr, let refCon, let sampleBuffer else { return }
    let capture = Unmanaged<CarbitH264Capture>.fromOpaque(refCon).takeUnretainedValue()
    guard let data = capture.annexB(from: sampleBuffer) else { return }
    let key = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
      .flatMap { ($0 as NSArray).firstObject as? [AnyHashable: Any] }
      .flatMap { $0[kCMSampleAttachmentKey_NotSync] as? Bool }
      .map { !$0 } ?? false
    capture.appendFrame(data, key: key)
  }

  private func annexB(from sample: CMSampleBuffer) -> Data? {
    guard let block = CMSampleBufferGetDataBuffer(sample) else { return nil }
    var length = 0
    var data: UnsafeMutablePointer<Int8>?
    guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &data) == noErr,
          let data else { return nil }
    let raw = Data(bytes: data, count: length)
    if raw.starts(with: [0, 0, 0, 1]) || raw.starts(with: [0, 0, 1]) {
      return raw
    }
    var out = Data()
    var offset = 0
    while offset + 4 <= raw.count {
      let nalLen = raw.withUnsafeBytes { ptr -> UInt32 in
        ptr.load(fromByteOffset: offset, as: UInt32.self).bigEndian
      }
      offset += 4
      if nalLen == 0 || offset + Int(nalLen) > raw.count { break }
      out.append(contentsOf: [0, 0, 0, 1])
      out.append(raw.subdata(in: offset..<(offset + Int(nalLen))))
      offset += Int(nalLen)
    }
    return out.isEmpty ? nil : out
  }
}