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
  private var rpm = 0
  private var gpsKmh = 0
  private var dashKmhAt: Date?
  private var dashRpmAt: Date?
  private var frontBar: Double?
  private var rearBar: Double?
  private var storedPath: String?
  private var themeName = "vice"
  private var accentRGB = (CGFloat(1.0), CGFloat(0.31), CGFloat(0.64))
  private var fillRGB = (CGFloat(0.10), CGFloat(0.04), CGFloat(0.08))
  private var background: CGImage?
  private var projection = "split"
  private var carplayPanel = "home"
  private var carplayDetail = ""
  private var navBanner = ""
  private var mapCenter: CLLocationCoordinate2D?
  private var course: CLLocationDirection = -1
  private var mapImage: CGImage?
  private var destination: CLLocationCoordinate2D?
  private var destinationName = ""
  private var mapView: MKMapView?
  private var mapTimer: DispatchSourceTimer?
  private var directions: MKDirections?
  private var routeAnchor: CLLocationCoordinate2D?
  private var routeCoords: [CLLocationCoordinate2D] = []
  private var phoneRoute = false
  private var puckX: CGFloat = 0.5
  private var puckY: CGFloat = 0.72
  private var snapshotter: MKMapSnapshotter?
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

  /// سرعة ولفات وضغط من باكتة السكوتر، ثيم أو صورة، وخريطة MapKit بالوجهة. من غير باكتة السرعة 0.
  func setMeter(
    speedKmh: Int,
    rpm: Int = 0,
    frontBar: Double? = nil,
    rearBar: Double? = nil,
    backgroundPath: String?,
    latitude: Double,
    longitude: Double,
    hasCoord: Bool,
    destinationLat: Double = 0,
    destinationLng: Double = 0,
    hasDestination: Bool = false,
    destinationName: String? = nil,
    layout: String = "split",
    theme: String = "vice",
    accent: Int = 0xFF4FA3,
    fill: Int = 0x1A0A14,
    panel: String = "home",
    detail: String = "",
    route: [CLLocationCoordinate2D] = [],
    banner: String = ""
  ) {
    let clamped = min(350, max(0, speedKmh))
    let turns = min(20000, max(0, rpm))
    lock.lock()
    let previousSpeed = self.speedKmh
    let previousRpm = self.rpm
    if clamped > 0 {
      dashKmhAt = Date()
      self.speedKmh = clamped
    } else if gpsKmh > 0, dashKmhAt == nil || Date().timeIntervalSince(dashKmhAt!) > 2 {
      self.speedKmh = gpsKmh
    } else if dashKmhAt == nil || Date().timeIntervalSince(dashKmhAt!) > 2 {
      self.speedKmh = 0
    }
    if turns > 0 {
      dashRpmAt = Date()
      self.rpm = turns
    } else if dashRpmAt == nil || Date().timeIntervalSince(dashRpmAt!) > 3 {
      self.rpm = 0
    }
    let readingChanged = self.speedKmh != previousSpeed || self.rpm != previousRpm
    self.frontBar = bar(frontBar)
    self.rearBar = bar(rearBar)
    let nextLayout = layout == "map" || layout == "gauge" || layout == "carplay" ? layout : "split"
    let layoutChanged = nextLayout != projection
    projection = nextLayout
    let panelChanged = panel != carplayPanel || detail != carplayDetail || banner != navBanner
    navBanner = banner
    carplayPanel = panel.isEmpty ? "home" : panel
    carplayDetail = detail
    if !route.isEmpty || phoneRoute {
      routeCoords = route
      phoneRoute = !route.isEmpty
    }
    let nextAccent = rgb(accent)
    let nextFill = rgb(fill)
    let themeChanged = theme != themeName
      || accentRGB.0 != nextAccent.0 || accentRGB.1 != nextAccent.1 || accentRGB.2 != nextAccent.2
      || fillRGB.0 != nextFill.0 || fillRGB.1 != nextFill.1 || fillRGB.2 != nextFill.2
    themeName = theme.isEmpty ? "vice" : theme
    accentRGB = nextAccent
    fillRGB = nextFill
    if hasCoord, (-90...90).contains(latitude), (-180...180).contains(longitude) {
      mapCenter = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    let nextName = destinationName ?? ""
    let destChanged: Bool
    if hasDestination, (-90...90).contains(destinationLat), (-180...180).contains(destinationLng) {
      let next = CLLocationCoordinate2D(latitude: destinationLat, longitude: destinationLng)
      destChanged = destination == nil
        || abs((destination?.latitude ?? 0) - next.latitude) > 0.00001
        || abs((destination?.longitude ?? 0) - next.longitude) > 0.00001
        || self.destinationName != nextName
      destination = next
      self.destinationName = nextName
    } else {
      destChanged = destination != nil
      destination = nil
      self.destinationName = ""
    }
    let pathChanged = backgroundPath != storedPath
    if pathChanged { storedPath = backgroundPath }
    if readingChanged || panelChanged { forceNextKey = true }
    let center = mapCenter
    let dest = destination
    lock.unlock()
    if layoutChanged || pathChanged || themeChanged {
      let path = backgroundPath
      drawQueue.async { [weak self] in
        guard let self else { return }
        if pathChanged { self.applyBackground(path) }
        self.requestSync()
      }
    }
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.ensureMap()
      if layoutChanged { self.mapImage = nil }
      self.syncMap(center: center, destination: dest, forceRoute: destChanged || layoutChanged)
    }
  }

  func searchPlaces(_ query: String, done: @escaping ([[String: Any]]) -> Void) {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      done([])
      return
    }
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = trimmed
    request.resultTypes = [.address, .pointOfInterest]
    lock.lock()
    let center = mapCenter
    lock.unlock()
    if let center {
      request.region = MKCoordinateRegion(center: center, latitudinalMeters: 40000, longitudinalMeters: 40000)
    }
    MKLocalSearch(request: request).start { response, _ in
      let places: [[String: Any]] = (response?.mapItems ?? []).prefix(8).compactMap { item in
        let coord = item.placemark.coordinate
        let name = item.name ?? item.placemark.title ?? trimmed
        guard !name.isEmpty else { return nil }
        return ["name": name, "lat": coord.latitude, "lng": coord.longitude]
      }
      DispatchQueue.main.async { done(places) }
    }
  }

  private func bar(_ value: Double?) -> Double? {
    guard let value, value.isFinite, value >= 0, value <= 10 else { return nil }
    return value
  }

  private func rgb(_ value: Int) -> (CGFloat, CGFloat, CGFloat) {
    let raw = value & 0xFFFFFF
    return (
      CGFloat((raw >> 16) & 0xFF) / 255,
      CGFloat((raw >> 8) & 0xFF) / 255,
      CGFloat(raw & 0xFF) / 255
    )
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
      self.mapView?.removeFromSuperview()
      self.mapView = nil
    }
    drawQueue.sync {
      timer?.cancel()
      timer = nil
      mapTimer?.cancel()
      mapTimer = nil
      directions?.cancel()
      directions = nil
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
    if layout.projection == "carplay" {
      drawCarPlay(in: context, canvas: canvas, panel: layout.panel, detail: layout.detail, speed: layout.speed)
      flipRows(pixel)
      return
    }
    context.setFillColor(CGColor(red: layout.fill.0, green: layout.fill.1, blue: layout.fill.2, alpha: 1))
    context.fill(CGRect(origin: .zero, size: canvas))
    let gaugeOnly = layout.projection == "gauge"
    let mapOnly = layout.projection == "map"
    if !gaugeOnly {
      let mapRect = mapPanel(canvas: canvas, mapOnly: mapOnly)
      drawAppleMap(in: context, rect: mapRect)
      drawPuck(
        in: context,
        at: CGPoint(x: mapRect.minX + mapRect.width * layout.puckX, y: mapRect.minY + mapRect.height * layout.puckY),
        course: layout.course
      )
      drawNavBanner(in: context, mapRect: mapRect, text: layout.banner)
    }
    if !mapOnly {
      let gauge = gaugeOnly
        ? CGRect(origin: .zero, size: canvas)
        : CGRect(x: 0, y: 0, width: canvas.width * 0.46, height: canvas.height)
      if background != nil {
        drawPhoto(in: context, clip: gauge)
        shadeGaugeBottom(in: context, gauge: gauge)
      } else {
        drawThemeFill(in: context, gauge: gauge, theme: layout.theme, fill: layout.fill, accent: layout.accent)
      }
      drawLiveSpeed(in: context, gauge: gauge, speed: layout.speed, accent: layout.accent)
      drawRpm(in: context, gauge: gauge, rpm: layout.rpm, accent: layout.accent)
      drawTires(in: context, gauge: gauge, front: layout.front, rear: layout.rear, accent: layout.accent)
      drawClock(in: context, box: CGRect(x: gauge.minX + 10, y: gauge.maxY - gauge.height * 0.18, width: gauge.width - 20, height: gauge.height * 0.14))
    }
    if mapOnly {
      drawSpeedChip(in: context, canvas: canvas, speed: layout.speed, rpm: layout.rpm, front: layout.front, rear: layout.rear, accent: layout.accent)
    }
    // CVPixelBuffer row 0 is the top. CGBitmapContext writes row 0 at the bottom.
    flipRows(pixel)
  }

  private func flipRows(_ pixel: CVPixelBuffer) {
    let rows = CVPixelBufferGetHeight(pixel)
    let stride = CVPixelBufferGetBytesPerRow(pixel)
    guard rows > 1, stride > 0, let base = CVPixelBufferGetBaseAddress(pixel) else { return }
    let scratch = UnsafeMutableRawPointer.allocate(byteCount: stride, alignment: 16)
    defer { scratch.deallocate() }
    for row in 0..<(rows / 2) {
      let top = base.advanced(by: row * stride)
      let bottom = base.advanced(by: (rows - 1 - row) * stride)
      scratch.copyMemory(from: top, byteCount: stride)
      top.copyMemory(from: bottom, byteCount: stride)
      bottom.copyMemory(from: scratch, byteCount: stride)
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

  private func readLayout() -> (
    projection: String,
    speed: Int,
    rpm: Int,
    front: Double?,
    rear: Double?,
    course: CLLocationDirection,
    theme: String,
    accent: (CGFloat, CGFloat, CGFloat),
    fill: (CGFloat, CGFloat, CGFloat),
    panel: String,
    detail: String,
    puckX: CGFloat,
    puckY: CGFloat,
    banner: String
  ) {
    lock.lock()
    defer { lock.unlock() }
    return (projection, speedKmh, rpm, frontBar, rearBar, course, themeName, accentRGB, fillRGB, carplayPanel, carplayDetail, puckX, puckY, navBanner)
  }

  private func mapPanel(canvas: CGSize, mapOnly: Bool) -> CGRect {
    if mapOnly { return CGRect(origin: .zero, size: canvas) }
    return CGRect(x: canvas.width * 0.48, y: canvas.height * 0.06, width: canvas.width * 0.48, height: canvas.height * 0.88)
  }

  private func keyWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.flatMap(\.windows).first
  }

  /// NConnect يحط MKMapView على نافذة الآيفون عشان الزحمة والـ GPU يرسموا، مش لقطة من غير اتجاه.
  private func ensureMap() {
    if mapView != nil { return }
    guard let window = keyWindow() else { return }
    let map = MKMapView(frame: CGRect(x: 0, y: window.bounds.height, width: 800, height: 480))
    map.isUserInteractionEnabled = false
    map.mapType = .standard
    map.pointOfInterestFilter = .includingAll
    map.showsBuildings = true
    map.showsCompass = false
    map.showsTraffic = true
    map.delegate = self
    window.addSubview(map)
    mapView = map
    let clock = DispatchSource.makeTimerSource(queue: .main)
    clock.schedule(deadline: .now() + 0.6, repeating: .milliseconds(1200))
    clock.setEventHandler { [weak self] in self?.captureMap() }
    mapTimer = clock
    clock.resume()
  }

  private func followDistance(speed: Int) -> CLLocationDistance {
    switch speed {
    case ..<20: return 450
    case ..<40: return 700
    case ..<60: return 1100
    case ..<90: return 1600
    default: return 2200
    }
  }

  private func ahead(_ coord: CLLocationCoordinate2D, heading: CLLocationDirection, meters: Double) -> CLLocationCoordinate2D {
    let rad = heading * .pi / 180
    let lat = coord.latitude + (meters * cos(rad)) / 111_320
    let lng = coord.longitude + (meters * sin(rad)) / (111_320 * max(0.2, cos(coord.latitude * .pi / 180)))
    return CLLocationCoordinate2D(latitude: lat, longitude: lng)
  }

  /// كاميرا باتجاه السير، أقرب في السرعة الهادية، والدراج تحت عشان الطريق القدّام يبان.
  private func applyCamera(on map: MKMapView, center: CLLocationCoordinate2D) {
    lock.lock()
    let speed = speedKmh
    let heading = course >= 0 ? course : 0
    let navigating = destination != nil
    lock.unlock()
    let distance = followDistance(speed: speed)
    let look = navigating ? ahead(center, heading: heading, meters: distance * 0.28) : center
    let camera = MKMapCamera(lookingAtCenter: look, fromDistance: distance, pitch: navigating ? 45 : 0, heading: heading)
    map.setCamera(camera, animated: false)
    let point = map.convert(center, toPointTo: map)
    let spanW = max(map.bounds.width, 1)
    let spanH = max(map.bounds.height, 1)
    lock.lock()
    puckX = min(0.92, max(0.08, point.x / spanW))
    puckY = min(0.92, max(0.08, point.y / spanH))
    lock.unlock()
  }

  private func showRoute(on map: MKMapView, coords: [CLLocationCoordinate2D]) {
    map.removeOverlays(map.overlays)
    guard coords.count > 1 else { return }
    var line = coords
    map.addOverlay(MKPolyline(coordinates: &line, count: line.count))
  }

  private func syncMap(center: CLLocationCoordinate2D?, destination: CLLocationCoordinate2D?, forceRoute: Bool) {
    ensureMap()
    guard let map = mapView, let window = keyWindow() else { return }
    lock.lock()
    let mode = projection
    let usingPhone = phoneRoute
    let coords = routeCoords
    lock.unlock()
    let canvas = CGSize(width: CGFloat(max(width, 16)), height: CGFloat(max(height, 16)))
    let panel = mapPanel(canvas: canvas, mapOnly: mode == "map")
    let size = CGSize(width: max(64, floor(panel.width)), height: max(64, floor(panel.height)))
    map.frame = CGRect(x: 0, y: window.bounds.height, width: size.width, height: size.height)
    map.showsTraffic = true
    let hour = Calendar.current.component(.hour, from: Date())
    map.overrideUserInterfaceStyle = (hour >= 19 || hour < 6) ? .dark : .light
    map.removeAnnotations(map.annotations)
    if let destination {
      let pin = MKPointAnnotation()
      pin.coordinate = destination
      pin.title = destinationName.isEmpty ? nil : destinationName
      map.addAnnotation(pin)
    }
    guard let rider = center else {
      if let destination {
        map.setCamera(MKMapCamera(lookingAtCenter: destination, fromDistance: 1400, pitch: 0, heading: 0), animated: false)
      }
      captureMap()
      return
    }
    applyCamera(on: map, center: rider)
    guard let goal = destination else {
      directions?.cancel()
      map.removeOverlays(map.overlays)
      captureMap()
      return
    }
    if usingPhone {
      directions?.cancel()
      showRoute(on: map, coords: coords)
      captureMap()
      return
    }
    let moved: Bool
    if let routeAnchor {
      moved = CLLocation(latitude: routeAnchor.latitude, longitude: routeAnchor.longitude)
        .distance(from: CLLocation(latitude: rider.latitude, longitude: rider.longitude)) > 40
    } else {
      moved = true
    }
    if !forceRoute, !moved, !map.overlays.isEmpty {
      captureMap()
      return
    }
    directions?.cancel()
    let request = MKDirections.Request()
    request.source = MKMapItem(placemark: MKPlacemark(coordinate: rider))
    request.destination = MKMapItem(placemark: MKPlacemark(coordinate: goal))
    request.transportType = .automobile
    let lookup = MKDirections(request: request)
    directions = lookup
    routeAnchor = rider
    lookup.calculate { [weak self] response, _ in
      guard let self, !self.phoneRoute, let route = response?.routes.first else { return }
      let count = route.polyline.pointCount
      var next = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: count)
      route.polyline.getCoordinates(&next, range: NSRange(location: 0, length: count))
      self.lock.lock()
      self.routeCoords = next
      self.lock.unlock()
      self.showRoute(on: map, coords: next)
      self.applyCamera(on: map, center: rider)
      self.captureMap()
    }
  }

  /// رسم خريطة الـ GPU نفسها (زحمة واتجاه) وبعدها لقطة بنفس الكاميرا لو الرسم لسه فاضي.
  private func captureMap() {
    guard let map = mapView, map.bounds.width > 2, map.bounds.height > 2 else { return }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    format.opaque = true
    var drew = false
    let live = UIGraphicsImageRenderer(size: map.bounds.size, format: format).image { _ in
      drew = map.drawHierarchy(in: map.bounds, afterScreenUpdates: false)
    }
    if drew, let cg = live.cgImage {
      lock.lock()
      mapImage = cg
      lock.unlock()
      requestSync()
      return
    }
    let pixel = CGSize(width: map.bounds.width * 2, height: map.bounds.height * 2)
    let options = MKMapSnapshotter.Options()
    options.camera = map.camera
    options.size = pixel
    options.scale = 1
    options.mapType = .standard
    options.showsBuildings = true
    options.pointOfInterestFilter = .includingAll
    snapshotter?.cancel()
    let shot = MKMapSnapshotter(options: options)
    snapshotter = shot
    lock.lock()
    let coords = routeCoords
    lock.unlock()
    shot.start { [weak self] snapshot, _ in
      guard let self, let snapshot else { return }
      let shotFormat = UIGraphicsImageRendererFormat()
      shotFormat.scale = 1
      shotFormat.opaque = true
      let image = UIGraphicsImageRenderer(size: pixel, format: shotFormat).image { _ in
        snapshot.image.draw(in: CGRect(origin: .zero, size: pixel))
        guard coords.count > 1 else { return }
        let path = UIBezierPath()
        path.lineWidth = 12
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        for (index, coord) in coords.enumerated() {
          let point = snapshot.point(for: coord)
          if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        UIColor.systemBlue.setStroke()
        path.stroke()
      }
      guard let cg = image.cgImage else { return }
      self.lock.lock()
      self.mapImage = cg
      self.lock.unlock()
      self.requestSync()
    }
  }

  /// شريط التوجيه فوق الخريطة: الخطوة الجاية والمسافة المتبقية.
  private func drawNavBanner(in context: CGContext, mapRect: CGRect, text: String) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let bar = CGRect(x: mapRect.minX + 10, y: mapRect.maxY - 58, width: max(40, mapRect.width - 20), height: 46)
    context.setFillColor(CGColor(red: 0.02, green: 0.08, blue: 0.16, alpha: 0.88))
    context.addPath(CGPath(roundedRect: bar, cornerWidth: 12, cornerHeight: 12, transform: nil))
    context.fillPath()
    let ink = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
    draw(trimmed, at: CGPoint(x: bar.midX, y: bar.midY + 6), size: min(28, bar.height * 0.42), context: context, color: ink, center: true)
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
      context.interpolationQuality = .high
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

  private func drawSpeedChip(
    in context: CGContext,
    canvas: CGSize,
    speed: Int,
    rpm: Int,
    front: Double?,
    rear: Double?,
    accent: (CGFloat, CGFloat, CGFloat)
  ) {
    let boxH = canvas.height * 0.34
    let box = CGRect(
      x: 16,
      y: canvas.height * 0.5 - boxH * 0.5,
      width: min(280, canvas.width * 0.46),
      height: boxH
    )
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
    context.addPath(CGPath(roundedRect: box, cornerWidth: 12, cornerHeight: 12, transform: nil))
    context.fillPath()
    let ink = CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1)
    draw("\(speed)", at: CGPoint(x: box.minX + 14, y: box.midY + 8), size: canvas.height * 0.11, context: context, color: ink, center: false)
    draw("km/h", at: CGPoint(x: box.maxX - 62, y: box.midY + 10), size: canvas.height * 0.04, context: context, color: ink, center: false)
    draw(rpmText(rpm), at: CGPoint(x: box.minX + 14, y: box.midY - box.height * 0.22), size: canvas.height * 0.045, context: context, color: ink, center: false)
    draw(tireLine(front: front, rear: rear), at: CGPoint(x: box.minX + 14, y: box.minY + 10), size: canvas.height * 0.04, context: context, color: ink, center: false)
  }

  /// صفحة CarPlay اللي الآيفون مفتوحها: الشبكة أو الهاتف أو الرسائل أو الموسيقى، وتتبعت للشاشة.
  private func drawCarPlay(in context: CGContext, canvas: CGSize, panel: String, detail: String, speed: Int) {
    context.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1))
    context.fill(CGRect(origin: .zero, size: canvas))
    let ink = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
    let titles = [
      "home": "CarPlay",
      "phone": "الهاتف",
      "messages": "الرسائل",
      "music": "الموسيقى",
      "maps": "الخريطة",
      "podcasts": "بودكاست",
      "calendar": "التقويم",
      "books": "الكتب",
      "settings": "الإعدادات",
      "youtube": "يوتيوب",
    ]
    let title = titles[panel] ?? "CarPlay"
    draw(title, at: CGPoint(x: canvas.width * 0.5, y: canvas.height * 0.72), size: canvas.height * 0.09, context: context, color: ink, center: true)
    if !detail.isEmpty {
      draw(detail, at: CGPoint(x: canvas.width * 0.5, y: canvas.height * 0.56), size: canvas.height * 0.07, context: context, color: ink, center: true)
    } else if panel == "home" {
      let names = ["الهاتف", "الموسيقى", "الخريطة", "الرسائل", "بودكاست", "الكتب", "التقويم", "الإعدادات"]
      for (index, name) in names.enumerated() {
        let col = index % 4
        let row = index / 4
        let x = canvas.width * (0.18 + CGFloat(col) * 0.2)
        let y = canvas.height * (0.62 - CGFloat(row) * 0.22)
        draw(name, at: CGPoint(x: x, y: y), size: canvas.height * 0.045, context: context, color: ink, center: true)
      }
    }
    draw("\(speed)", at: CGPoint(x: canvas.width * 0.12, y: canvas.height * 0.16), size: canvas.height * 0.08, context: context, color: ink, center: true)
    draw("km/h", at: CGPoint(x: canvas.width * 0.12, y: canvas.height * 0.08), size: canvas.height * 0.04, context: context, color: ink, center: true)
  }

  private func drawRpm(in context: CGContext, gauge: CGRect, rpm: Int, accent: (CGFloat, CGFloat, CGFloat)) {
    let ink = CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1)
    // تحت السرعة في نص الشاشة، زي NConnect.
    draw(rpmText(rpm), at: CGPoint(x: gauge.midX, y: gauge.midY - gauge.height * 0.06), size: gauge.height * 0.07, context: context, color: ink, center: true)
  }

  /// عداد السكوتر بيكتب 2.3 وعلى جنبه ×1000. 2300 لفة تترسم 2.3 ×1000 rpm.
  private func rpmText(_ rpm: Int) -> String {
    if rpm >= 1000 {
      return String(format: "%.1f ×1000 rpm", Double(rpm) / 1000)
    }
    return "\(rpm) rpm"
  }

  private func drawTires(in context: CGContext, gauge: CGRect, front: Double?, rear: Double?, accent: (CGFloat, CGFloat, CGFloat)) {
    let ink = CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1)
    draw(tireLine(front: front, rear: rear), at: CGPoint(x: gauge.midX, y: gauge.midY - gauge.height * 0.16), size: gauge.height * 0.055, context: context, color: ink, center: true)
  }

  private func tireLine(front: Double?, rear: Double?) -> String {
    switch (front, rear) {
    case let (front?, rear?):
      return String(format: "أمام %.1f  خلف %.1f", front, rear)
    case let (front?, nil):
      return String(format: "أمام %.1f", front)
    case let (nil, rear?):
      return String(format: "خلف %.1f", rear)
    default:
      return "أمام —  خلف —"
    }
  }

  private func shadeGaugeBottom(in context: CGContext, gauge: CGRect) {
    let colors = [CGColor(red: 0, green: 0, blue: 0, alpha: 0), CGColor(red: 0, green: 0, blue: 0, alpha: 0.72)] as CFArray
    guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
    context.saveGState()
    context.clip(to: gauge)
    let band = CGRect(x: gauge.minX, y: gauge.minY, width: gauge.width, height: gauge.height * 0.42)
    context.drawLinearGradient(gradient, start: CGPoint(x: band.midX, y: band.maxY), end: CGPoint(x: band.midX, y: band.minY), options: [])
    context.restoreGState()
  }

  private func drawThemeFill(
    in context: CGContext,
    gauge: CGRect,
    theme: String,
    fill: (CGFloat, CGFloat, CGFloat),
    accent: (CGFloat, CGFloat, CGFloat)
  ) {
    context.setFillColor(CGColor(red: fill.0, green: fill.1, blue: fill.2, alpha: 1))
    context.fill(gauge)
    let ink = CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1)
    switch theme {
    case "berlint":
      context.setFillColor(CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 0.18))
      context.fill(CGRect(x: gauge.minX, y: gauge.maxY - gauge.height * 0.28, width: gauge.width, height: gauge.height * 0.28))
    case "carbon":
      context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.08))
      context.setLineWidth(7)
      var x = gauge.minX - gauge.height
      while x < gauge.maxX {
        context.move(to: CGPoint(x: x, y: gauge.minY))
        context.addLine(to: CGPoint(x: x + gauge.height, y: gauge.maxY))
        x += 16
      }
      context.strokePath()
    case "horizon":
      context.setStrokeColor(ink)
      context.setLineWidth(2)
      context.move(to: CGPoint(x: gauge.minX, y: gauge.midY))
      context.addLine(to: CGPoint(x: gauge.maxX, y: gauge.midY))
      context.strokePath()
    case "orbit":
      context.setStrokeColor(ink)
      context.setLineWidth(1.6)
      let center = CGPoint(x: gauge.midX, y: gauge.midY)
      let base = min(gauge.width, gauge.height) * 0.12
      for ring in 1...3 {
        context.addArc(center: center, radius: base * CGFloat(ring), startAngle: 0, endAngle: .pi * 2, clockwise: false)
      }
      context.strokePath()
    case "radar":
      context.setStrokeColor(ink)
      context.setLineWidth(1.2)
      let origin = CGPoint(x: gauge.maxX, y: gauge.minY)
      let maxR = min(gauge.width, gauge.height)
      for ring in 1...3 {
        context.addArc(center: origin, radius: maxR * 0.28 * CGFloat(ring), startAngle: .pi / 2, endAngle: .pi, clockwise: false)
      }
      context.strokePath()
    default:
      break
    }
  }

  private func drawLiveSpeed(in context: CGContext, gauge: CGRect, speed: Int, accent: (CGFloat, CGFloat, CGFloat)) {
    let ink = CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1)
    let shadow = CGColor(red: 0, green: 0, blue: 0, alpha: 0.85)
    // السرعة في نص لوحة العداد (مش فوق الشاشة).
    let origin = CGPoint(x: gauge.midX, y: gauge.midY + gauge.height * 0.08)
    draw("\(speed)", at: CGPoint(x: origin.x + 2, y: origin.y - 2), size: gauge.height * 0.22, context: context, color: shadow, center: true)
    draw("\(speed)", at: origin, size: gauge.height * 0.22, context: context, color: ink, center: true)
    draw("km/h", at: CGPoint(x: gauge.midX, y: gauge.midY - gauge.height * 0.02), size: gauge.height * 0.055, context: context, color: ink, center: true)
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
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: flipped.midX - dw / 2, y: flipped.midY - dh / 2, width: dw, height: dh))
    context.restoreGState()
  }

  private func drawClock(in context: CGContext, box: CGRect) {
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
    context.addPath(CGPath(roundedRect: box, cornerWidth: 10, cornerHeight: 10, transform: nil))
    context.fillPath()
    draw(clockFormat.string(from: Date()), at: CGPoint(x: box.midX, y: box.midY - box.height * 0.2), size: box.height * 0.55, context: context, color: CGColor(red: 0.95, green: 0.97, blue: 1, alpha: 1), center: true)
  }

  private func point(_ center: CGPoint, _ angle: CGFloat, _ radius: CGFloat) -> CGPoint {
    CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
  }

  private func draw(_ text: String, at point: CGPoint, size: CGFloat, context: CGContext, color: CGColor, center: Bool) {
    let uiFont = UIFont.systemFont(ofSize: size, weight: .bold)
    let font = CTFontCreateWithFontDescriptor(uiFont.fontDescriptor, size, nil)
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: color,
    ]
    var styled = attrs
    if text.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) {
      let paragraph = NSMutableParagraphStyle()
      paragraph.baseWritingDirection = .rightToLeft
      styled[.paragraphStyle] = paragraph
    }
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: styled))
    var x = point.x
    if center {
      let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
      x -= width / 2
    }
    // The photo is drawn in a flipped CTM, then flipRows turns the buffer upright.
    // Text drawn in the normal CTM ends up upside down after that same row flip.
    context.saveGState()
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    context.textMatrix = .identity
    context.textPosition = CGPoint(x: x, y: CGFloat(height) - point.y)
    CTLineDraw(line, context)
    context.restoreGState()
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

extension CarbitH264Capture: MKMapViewDelegate {
  func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
    let line = MKPolylineRenderer(overlay: overlay)
    line.strokeColor = UIColor.systemBlue
    line.lineWidth = 6
    return line
  }

  func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
    if fullyRendered { captureMap() }
  }
}

extension CarbitH264Capture: CLLocationManagerDelegate {
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let loc = locations.last else { return }
    let accuracy = loc.horizontalAccuracy
    let moveMap = accuracy >= 0 && accuracy <= 80
    lock.lock()
    if moveMap {
      mapCenter = loc.coordinate
      if loc.course >= 0 { course = loc.course }
    }
    if loc.speed >= 0 {
      let kmh = Int((loc.speed * 3.6).rounded())
      let shown = (kmh >= 2 && kmh <= 350) ? kmh : 0
      gpsKmh = shown
      let dashFresh = dashKmhAt.map { Date().timeIntervalSince($0) < 2 } ?? false
      if !dashFresh { speedKmh = shown }
    }
    let dest = destination
    let coordinate = mapCenter
    lock.unlock()
    if !moveMap { return }
    DispatchQueue.main.async { [weak self] in
      self?.syncMap(center: coordinate, destination: dest, forceRoute: false)
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let status = manager.authorizationStatus
    if status == .authorizedAlways || status == .authorizedWhenInUse {
      manager.startUpdatingLocation()
    }
  }
}
