import AVKit
import CoreLocation
import Darwin
import Flutter
import MediaPlayer
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "zontes_connect/lan",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "gateway", "bind":
        result(DashRoute.gateway())
      case "unbind":
        result(nil)
      case "dvrPost":
        guard let args = call.arguments as? [String: Any],
              let host = args["host"] as? String,
              let body = args["body"] as? String else {
          result(nil)
          return
        }
        DashRoute.dvrPost(host: host, body: body, result: result)
      case "dvrDownload":
        guard let args = call.arguments as? [String: Any],
              let url = args["url"] as? String,
              let path = args["path"] as? String else {
          result(nil)
          return
        }
        DashRoute.dvrDownload(urlString: url, dest: path, result: result)
      case "telem":
        guard let host = (call.arguments as? [String: Any])?["host"] as? String else {
          result(nil)
          return
        }
        DashRoute.telem(host: host, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let capture = FlutterMethodChannel(
      name: "zontes_connect/capture",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    capture.setMethodCallHandler { call, result in
      switch call.method {
      case "prepare":
        CarbitH264Capture.shared.prepare { ok in result(ok) }
      case "start":
        let width = (call.arguments as? [String: Any])?["width"] as? Int ?? 800
        let height = (call.arguments as? [String: Any])?["height"] as? Int ?? 480
        CarbitH264Capture.shared.start(width: width, height: height)
        result(nil)
      case "poll":
        let timeout = (call.arguments as? [String: Any])?["timeoutMs"] as? Int ?? 250
        if let data = CarbitH264Capture.shared.poll(timeoutMs: timeout) {
          result(FlutterStandardTypedData(bytes: data))
        } else {
          result(nil)
        }
      case "sync":
        CarbitH264Capture.shared.requestSync()
        result(nil)
      case "stop":
        CarbitH264Capture.shared.stop()
        result(nil)
      case "airplay":
        DashRoute.presentAirPlay()
        result(nil)
      case "music":
        let name = (call.arguments as? [String: Any])?["command"] as? String ?? "state"
        DashRoute.music(name, result: result)
      case "meter":
        let args = call.arguments as? [String: Any]
        let speed = (args?["speedKmh"] as? NSNumber)?.intValue ?? 0
        let rpm = (args?["rpm"] as? NSNumber)?.intValue ?? 0
        let front = args?["frontBar"] as? NSNumber
        let rear = args?["rearBar"] as? NSNumber
        let path = args?["backgroundPath"] as? String
        let latitude = args?["latitude"] as? NSNumber
        let longitude = args?["longitude"] as? NSNumber
        let destLat = args?["destinationLat"] as? NSNumber
        let destLng = args?["destinationLng"] as? NSNumber
        let layout = args?["layout"] as? String ?? "split"
        let theme = args?["theme"] as? String ?? "vice"
        let accent = (args?["accent"] as? NSNumber)?.intValue ?? 0xFF4FA3
        let fill = (args?["fill"] as? NSNumber)?.intValue ?? 0x1A0A14
        CarbitH264Capture.shared.setMeter(
          speedKmh: speed,
          rpm: rpm,
          frontBar: front?.doubleValue,
          rearBar: rear?.doubleValue,
          backgroundPath: path,
          latitude: latitude?.doubleValue ?? 0,
          longitude: longitude?.doubleValue ?? 0,
          hasCoord: latitude != nil && longitude != nil,
          destinationLat: destLat?.doubleValue ?? 0,
          destinationLng: destLng?.doubleValue ?? 0,
          hasDestination: destLat != nil && destLng != nil,
          destinationName: args?["destinationName"] as? String,
          layout: layout,
          theme: theme,
          accent: accent,
          fill: fill,
          panel: args?["panel"] as? String ?? "home",
          detail: args?["detail"] as? String ?? "",
          route: DashRoute.parseRoute(args?["route"]),
          banner: args?["banner"] as? String ?? ""
        )
        result(nil)
      case "searchPlaces":
        let query = (call.arguments as? [String: Any])?["query"] as? String ?? ""
        CarbitH264Capture.shared.searchPlaces(query) { places in
          result(places)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// بوابة واجهة الواي فاي en0 من جدول التوجيه، مش تخمين عنوان.
enum DashRoute {
  static func parseRoute(_ raw: Any?) -> [CLLocationCoordinate2D] {
    guard let numbers = raw as? [NSNumber], numbers.count >= 4, numbers.count % 2 == 0 else { return [] }
    var coords: [CLLocationCoordinate2D] = []
    coords.reserveCapacity(numbers.count / 2)
    var index = 0
    while index < numbers.count {
      coords.append(CLLocationCoordinate2D(latitude: numbers[index].doubleValue, longitude: numbers[index + 1].doubleValue))
      index += 2
    }
    return coords
  }

  fileprivate static let prefixes = [
    "192.168.3.", "192.168.2.", "192.168.49.", "192.168.43.",
    "192.168.10.", "192.168.4.", "192.72.1.",
  ]

  static func gateway() -> String? {
    let local = wifiAddress()
    for header in [56, 64, 72, 80, 88, 96, 104, 112, 120, 128, 136, 144, 152] {
      let routes = routeGateways(headerSize: header)
      if let match = routes.first(where: isDash) {
        return match
      }
      if let local, let match = routes.first(where: { sameSubnet($0, local) }) {
        return match
      }
    }
    if let local {
      return fallback(local)
    }
    return nil
  }

  private static func sameSubnet(_ gateway: String, _ local: String) -> Bool {
    let g = gateway.split(separator: ".")
    let l = local.split(separator: ".")
    guard g.count == 4, l.count == 4 else { return false }
    return g[0] == l[0] && g[1] == l[1] && g[2] == l[2]
  }

  private static func isDash(_ ip: String) -> Bool {
    prefixes.contains { ip.hasPrefix($0) }
  }

  private static func fallback(_ ip: String) -> String? {
    let parts = ip.split(separator: ".")
    guard parts.count == 4 else { return nil }
    return "\(parts[0]).\(parts[1]).\(parts[2]).1"
  }

  private static let rtaDestination: Int32 = 0x1
  private static let rtaGateway: Int32 = 0x2

  private static func routeGateways(headerSize: Int) -> [String] {
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, rtaGateway]
    var length = 0
    if sysctl(&mib, 6, nil, &length, nil, 0) != 0 || length <= 0 {
      return []
    }
    let buffer = UnsafeMutableRawPointer.allocate(byteCount: length, alignment: 8)
    defer { buffer.deallocate() }
    if sysctl(&mib, 6, buffer, &length, nil, 0) != 0 {
      return []
    }
    var found: [String] = []
    var offset = 0
    while offset + headerSize <= length {
      let size = Int(buffer.load(fromByteOffset: offset, as: UInt16.self))
      if size <= 0 || offset + size > length { break }
      let addrs = buffer.load(fromByteOffset: offset + 12, as: Int32.self)
      if let ip = gatewayAddress(buffer, offset + headerSize, addrs, offset + size) {
        found.append(ip)
      }
      offset += size
    }
    return found
  }

  private static func gatewayAddress(
    _ buffer: UnsafeMutableRawPointer,
    _ start: Int,
    _ addrs: Int32,
    _ end: Int
  ) -> String? {
    var cursor = start
    if addrs & rtaDestination != 0 {
      cursor += socketLength(buffer, cursor, end)
    }
    guard addrs & rtaGateway != 0 else { return nil }
    return ipv4(buffer, cursor, end)
  }

  private static func socketLength(_ buffer: UnsafeMutableRawPointer, _ cursor: Int, _ length: Int) -> Int {
    if cursor >= length { return 0 }
    let sa = buffer.advanced(by: cursor).assumingMemoryBound(to: sockaddr.self).pointee
    let raw = max(Int(sa.sa_len), MemoryLayout<sockaddr>.size)
    let align = MemoryLayout<Int>.size
    return (raw + align - 1) & ~(align - 1)
  }

  private static func ipv4(_ buffer: UnsafeMutableRawPointer, _ cursor: Int, _ length: Int) -> String? {
    if cursor + MemoryLayout<sockaddr_in>.size > length { return nil }
    let family = buffer.advanced(by: cursor).assumingMemoryBound(to: sockaddr.self).pointee.sa_family
    if family != sa_family_t(AF_INET) { return nil }
    var address = buffer.advanced(by: cursor).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr
    var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
    guard inet_ntop(AF_INET, &address, &text, socklen_t(INET_ADDRSTRLEN)) != nil else { return nil }
    let ip = String(cString: text)
    return ip.isEmpty ? nil : ip
  }

  static func dvrPost(host: String, body: String, result: @escaping FlutterResult) {
    guard DashRoute.prefixes.contains(where: { host.hasPrefix($0) }),
          let url = URL(string: "http://\(host):7686") else {
      result(nil)
      return
    }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
    request.httpBody = body.data(using: .utf8)
    let config = URLSessionConfiguration.ephemeral
    config.allowsCellularAccess = false
    config.allowsConstrainedNetworkAccess = true
    config.allowsExpensiveNetworkAccess = true
    config.waitsForConnectivity = false
    config.timeoutIntervalForRequest = 15
    config.timeoutIntervalForResource = 15
    let session = URLSession(configuration: config)
    session.dataTask(with: request) { data, response, error in
      guard error == nil,
            let http = response as? HTTPURLResponse,
            http.statusCode == 200,
            let data = data,
            let text = String(data: data, encoding: .utf8) else {
        DispatchQueue.main.async { result(nil) }
        return
      }
      DispatchQueue.main.async { result(text) }
    }.resume()
  }

  /// تشغيل وإيقاف وتتبع أغنية مكتبة الموسيقى. دي مش جلسة CarPlay بتاعة أبل، دي مشغّل الآيفون نفسه.
  static func music(_ command: String, result: @escaping FlutterResult) {
    MPMediaLibrary.requestAuthorization { status in
      DispatchQueue.main.async {
        let player = MPMusicPlayerController.systemMusicPlayer
        guard status == .authorized else {
          result(["title": "", "artist": "", "playing": false, "allowed": false])
          return
        }
        switch command {
        case "play":
          if player.nowPlayingItem == nil, let items = MPMediaQuery.songs().items, !items.isEmpty {
            player.setQueue(with: MPMediaItemCollection(items: items))
          }
          player.play()
        case "pause":
          player.pause()
        case "next":
          player.skipToNextItem()
        case "previous":
          player.skipToPreviousItem()
        default:
          break
        }
        let item = player.nowPlayingItem
        result([
          "title": item?.title ?? "",
          "artist": item?.artist ?? "",
          "playing": player.playbackState == .playing,
          "allowed": true,
        ])
      }
    }
  }

  /// قائمة AirPlay بتاعة النظام. الآيفون هو اللي بيوصّل بالشاشة، من غير ما نعيد بروتوكول الاقتران.
  static func presentAirPlay() {
    DispatchQueue.main.async {
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.flatMap(\.windows).first
      guard let window else { return }
      window.viewWithTag(7788)?.removeFromSuperview()
      let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
      picker.tag = 7788
      picker.prioritizesVideoDevices = true
      picker.alpha = 0.02
      window.addSubview(picker)
      if let button = picker.subviews.compactMap({ $0 as? UIButton }).first {
        button.sendActions(for: .touchUpInside)
      }
    }
  }

  /// `TELEM` على UDP 7788 من عنوان الواي فاي نفسه، عشان الرد ميروحش على الـ 5G.
  static func telem(host: String, result: @escaping FlutterResult) {
    guard prefixes.contains(where: { host.hasPrefix($0) }) else {
      result(nil)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let text = udpTelem(host: host)
      DispatchQueue.main.async { result(text) }
    }
  }

  private static func udpTelem(host: String) -> String? {
    let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
    if fd < 0 { return nil }
    defer { close(fd) }
    var local = sockaddr_in()
    local.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    local.sin_family = sa_family_t(AF_INET)
    local.sin_port = 0
    if let addr = wifiAddress() {
      _ = addr.withCString { inet_pton(AF_INET, $0, &local.sin_addr) }
    }
    let bound = withUnsafePointer(to: &local) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    if bound != 0 { return nil }
    var dest = sockaddr_in()
    dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    dest.sin_family = sa_family_t(AF_INET)
    dest.sin_port = UInt16(7788).bigEndian
    guard host.withCString({ inet_pton(AF_INET, $0, &dest.sin_addr) }) == 1 else { return nil }
    var wait = timeval(tv_sec: 1, tv_usec: 200_000)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    func send(_ words: String) {
      let bytes = Array(words.utf8)
      _ = bytes.withUnsafeBufferPointer { buffer in
        withUnsafePointer(to: &dest) {
          $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            Darwin.sendto(fd, buffer.baseAddress, buffer.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
          }
        }
      }
    }
    func take() -> String? {
      var buffer = [UInt8](repeating: 0, count: 2048)
      let count = Darwin.recv(fd, &buffer, buffer.count, 0)
      if count <= 0 { return nil }
      let text = String(bytes: buffer.prefix(count), encoding: .utf8)
        ?? String(bytes: buffer.prefix(count), encoding: .isoLatin1)
      guard let text else { return nil }
      let flat = text.replacingOccurrences(of: "\0", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
      if flat.contains("spd=") || flat.contains("speed=") || flat.contains("rpm=") || flat.contains("rotarySpeed") || flat.contains("fb=") || flat.contains("rb=") || flat.contains("tpms=") || flat.contains("NC_TELEM") || flat.contains("NC_THEME") || flat.contains("{") {
        return flat
      }
      return nil
    }
    send("TELEM")
    if let text = take() { return text }
    send("PING")
    return take()
  }

  /// الملف بيتجاب من واي فاي الشاشة حتى لو الـ 5G هو المسار الافتراضي.
  /// الكاميرا أحيانًا تقفل بعد 1 ميبي من غير Range، فبنكمل `bytes=` لحد آخر الملف.
  static func dvrDownload(urlString: String, dest: String, result: @escaping FlutterResult) {
    let cleaned = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URL(string: cleaned),
          let host = url.host,
          url.scheme == "http",
          prefixes.contains(where: { host.hasPrefix($0) }) else {
      result(["error": "bad url"])
      return
    }
    let port = UInt16(url.port ?? 80)
    guard let nwPort = NWEndpoint.Port(rawValue: port) else {
      result(["error": "bad port"])
      return
    }
    var path = url.path.isEmpty ? "/" : url.path
    if let query = url.query, !query.isEmpty {
      path += "?\(query)"
    }
    let queue = DispatchQueue(label: "zontes.dvr.download")
    let once = NSLock()
    var didFinish = false
    var waiting = ""
    var movie = Data()
    var offset = 0
    var pulls = 0
    func finish(_ payload: [String: String]) {
      once.lock()
      if didFinish {
        once.unlock()
        return
      }
      didFinish = true
      once.unlock()
      DispatchQueue.main.async { result(payload) }
    }
    func store() {
      if movie.count < 32 {
        finish(["error": "empty file \(movie.count)"])
        return
      }
      if let text = textPreview(movie) {
        finish(["error": text])
        return
      }
      let destURL = URL(fileURLWithPath: dest)
      do {
        try FileManager.default.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try movie.write(to: destURL, options: .atomic)
        finish(["path": dest])
      } catch {
        finish(["error": error.localizedDescription])
      }
    }
    func pull() {
      if pulls >= 80 || movie.count > 80 * 1024 * 1024 {
        store()
        return
      }
      pulls += 1
      let header = "GET \(path) HTTP/1.1\r\nHost: \(host):\(port)\r\nConnection: close\r\nAccept: */*\r\nRange: bytes=\(offset)-\r\n\r\n"
      let params = NWParameters.tcp
      params.requiredInterfaceType = .wifi
      params.prohibitExpensivePaths = false
      let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)
      var buffer = Data()
      let requestOffset = offset
      func take(_ parsed: HttpReply, closedEarly: Bool) {
        connection.cancel()
        if parsed.status == 416 {
          store()
          return
        }
        if !(200...299).contains(parsed.status) {
          if movie.isEmpty {
            finish(["error": textPreview(parsed.body) ?? "http \(parsed.status)"])
          } else {
            store()
          }
          return
        }
        if requestOffset == 0, let text = textPreview(parsed.body) {
          finish(["error": text])
          return
        }
        if parsed.status == 200 && requestOffset > 0 {
          let repeated = movie.count >= 16 && parsed.body.count >= 16 && movie.prefix(16).elementsEqual(parsed.body.prefix(16))
          if repeated || parsed.body.count < dashWindow {
            store()
            return
          }
          movie.append(parsed.body)
          offset = movie.count
          pull()
          return
        }
        movie.append(parsed.body)
        let claimed = closedEarly ? nil : parsed.total
        if let next = nextDashByte(status: parsed.status, requestOffset: requestOffset, bodyLength: parsed.body.count, total: claimed) {
          offset = next
          pull()
          return
        }
        if closedEarly && parsed.body.count >= dashWindow {
          offset = movie.count
          pull()
          return
        }
        store()
      }
      connection.stateUpdateHandler = { state in
        switch state {
        case .ready:
          connection.send(content: Data(header.utf8), completion: .contentProcessed { error in
            if let error {
              connection.cancel()
              if movie.isEmpty { finish(["error": error.localizedDescription]) } else { store() }
              return
            }
            func readMore() {
              connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { data, _, isComplete, error in
                if let data, !data.isEmpty { buffer.append(data) }
                if buffer.count > 80 * 1024 * 1024 {
                  connection.cancel()
                  finish(["error": "file too large"])
                  return
                }
                if let error {
                  connection.cancel()
                  if movie.isEmpty { finish(["error": error.localizedDescription]) } else { store() }
                  return
                }
                let ready = httpBodyReady(buffer)
                let early = isComplete && !ready
                if ready || early {
                  guard let parsed = parseResponse(buffer) else {
                    connection.cancel()
                    if movie.isEmpty { finish(["error": "no http header"]) } else { store() }
                    return
                  }
                  take(parsed, closedEarly: early)
                  return
                }
                if isComplete {
                  connection.cancel()
                  if movie.isEmpty { finish(["error": waiting.isEmpty ? "closed" : waiting]) } else { store() }
                  return
                }
                readMore()
              }
            }
            readMore()
          })
        case .waiting(let error):
          waiting = error.localizedDescription
        case .failed(let error):
          connection.cancel()
          if movie.isEmpty { finish(["error": error.localizedDescription]) } else { store() }
        default:
          break
        }
      }
      connection.start(queue: queue)
    }
    pull()
    queue.asyncAfter(deadline: .now() + 180) {
      if movie.count > 32 {
        store()
      } else {
        finish(["error": waiting.isEmpty ? "timeout" : waiting])
      }
    }
  }

  private static let dashWindow = 1_048_576

  private struct HttpReply {
    let status: Int
    let body: Data
    let total: Int?
  }

  private static func nextDashByte(status: Int, requestOffset: Int, bodyLength: Int, total: Int?) -> Int? {
    if status == 416 || bodyLength <= 0 { return nil }
    if status == 200 && requestOffset > 0 { return nil }
    let got = requestOffset + bodyLength
    if let total, got >= total {
      // كاميرا الشاشة بتكتب طول النافذة 1 ميبي كأنه حجم الملف. الملف الأقصر من النافذة هو اللي خلّص.
      if bodyLength == dashWindow && total <= dashWindow { return got }
      return nil
    }
    if status == 206 { return got }
    if status == 200 && requestOffset == 0 && bodyLength == dashWindow && (total ?? Int.max) > bodyLength {
      return bodyLength
    }
    if status == 200 { return nil }
    return nil
  }

  private static func textPreview(_ data: Data) -> String? {
    guard let text = String(data: data.prefix(180), encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
    if text.hasPrefix("{") || text.hasPrefix("<") || text.hasPrefix("HTTP") || text.hasPrefix("<!") {
      return String(text.prefix(180))
    }
    return nil
  }

  private static func parseResponse(_ raw: Data) -> HttpReply? {
    guard let separator = findBytes(raw, Data([13, 10, 13, 10])),
          let header = String(data: raw.subdata(in: 0..<separator.lowerBound), encoding: .utf8) else { return nil }
    let statusLine = header.split(separator: "\r\n", maxSplits: 1).first ?? ""
    let fields = statusLine.split(separator: " ")
    let code = fields.count > 1 ? Int(fields[1]) ?? 0 : 0
    var body = raw.subdata(in: separator.upperBound..<raw.count)
    if header.lowercased().contains("transfer-encoding: chunked") {
      guard let decoded = decodeChunks(body) else { return nil }
      body = decoded
    }
    var total: Int?
    for line in header.split(separator: "\n") {
      let text = line.trimmingCharacters(in: .whitespaces).lowercased()
      guard text.hasPrefix("content-range:") else { continue }
      if let slash = text.split(separator: "/").last,
         let value = Int(slash.trimmingCharacters(in: .whitespaces)), value > 0 {
        total = value
      }
    }
    return HttpReply(status: code, body: body, total: total)
  }

  private static func findBytes(_ haystack: Data, _ needle: Data, from start: Int = 0) -> Range<Int>? {
    if needle.isEmpty || start < 0 || start > haystack.count { return nil }
    let last = haystack.count - needle.count
    if start > last { return nil }
    var index = start
    while index <= last {
      if haystack[index..<(index + needle.count)].elementsEqual(needle) {
        return index..<(index + needle.count)
      }
      index += 1
    }
    return nil
  }

  private static func httpBodyReady(_ raw: Data) -> Bool {
    guard let separator = findBytes(raw, Data([13, 10, 13, 10])),
          let header = String(data: raw.subdata(in: 0..<separator.lowerBound), encoding: .utf8)?.lowercased() else {
      return false
    }
    if header.contains("transfer-encoding: chunked") {
      let marker = Data([48, 13, 10, 13, 10])
      return findBytes(raw, marker, from: max(0, raw.count - 16)) != nil
    }
    for line in header.split(separator: "\n") {
      let text = line.trimmingCharacters(in: .whitespaces)
      guard text.hasPrefix("content-length:") else { continue }
      let digits = text.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
      guard let length = Int(digits), length >= 0 else { return false }
      return raw.count >= separator.upperBound + length
    }
    return false
  }

  private static func writeHttpBody(_ raw: Data, dest: String, finish: @escaping ([String: String]) -> Void) {
    guard let separator = findBytes(raw, Data([13, 10, 13, 10])) else {
      finish(["error": "no http header"])
      return
    }
    let headerData = raw.subdata(in: 0..<separator.lowerBound)
    guard let header = String(data: headerData, encoding: .utf8) else {
      finish(["error": "bad header"])
      return
    }
    let status = header.split(separator: "\r\n", maxSplits: 1).first ?? ""
    let fields = status.split(separator: " ")
    let code = fields.count > 1 ? Int(fields[1]) ?? 0 : 0
    if !(200...299).contains(code) {
      finish(["error": "http \(code)"])
      return
    }
    var body = raw.subdata(in: separator.upperBound..<raw.count)
    if header.lowercased().contains("transfer-encoding: chunked") {
      guard let decoded = decodeChunks(body) else {
        finish(["error": "bad chunks"])
        return
      }
      body = decoded
    }
    if body.count < 32 {
      finish(["error": "empty file \(body.count)"])
      return
    }
    let destURL = URL(fileURLWithPath: dest)
    do {
      try FileManager.default.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try body.write(to: destURL, options: .atomic)
      finish(["path": dest])
    } catch {
      finish(["error": error.localizedDescription])
    }
  }

  private static func decodeChunks(_ data: Data) -> Data? {
    var out = Data()
    var offset = 0
    let crlf = Data([13, 10])
    while offset < data.count {
      guard let lineEnd = findBytes(data, crlf, from: offset) else { return out.isEmpty ? nil : out }
      let sizeLine = String(data: data.subdata(in: offset..<lineEnd.lowerBound), encoding: .ascii) ?? ""
      let hex = sizeLine.split(separator: ";").first.map(String.init) ?? ""
      guard let size = Int(hex.trimmingCharacters(in: .whitespaces), radix: 16) else { return nil }
      offset = lineEnd.upperBound
      if size == 0 { return out }
      if offset + size > data.count { return nil }
      out.append(data.subdata(in: offset..<(offset + size)))
      offset += size
      if offset + 2 <= data.count, data[offset] == 13, data[offset + 1] == 10 {
        offset += 2
      }
    }
    return out.isEmpty ? nil : out
  }

  private static func wifiAddress() -> String? {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0, let first = head else { return nil }
    defer { freeifaddrs(head) }
    var cursor: UnsafeMutablePointer<ifaddrs>? = first
    while let current = cursor {
      let ifName = String(cString: current.pointee.ifa_name)
      let isWifi = ifName == "en0" || ifName.hasPrefix("en")
      if isWifi, let addr = current.pointee.ifa_addr, addr.pointee.sa_family == sa_family_t(AF_INET) {
        var address = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        if inet_ntop(AF_INET, &address, &text, socklen_t(INET_ADDRSTRLEN)) != nil {
          let ip = String(cString: text)
          if isDash(ip) { return ip }
        }
      }
      cursor = current.pointee.ifa_next
    }
    return nil
  }
}
