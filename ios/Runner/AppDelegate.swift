import Darwin
import Flutter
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
      case "meter":
        let args = call.arguments as? [String: Any]
        let speed = (args?["speedKmh"] as? NSNumber)?.intValue ?? 0
        let path = args?["backgroundPath"] as? String
        let latitude = args?["latitude"] as? NSNumber
        let longitude = args?["longitude"] as? NSNumber
        let mapOnly = (args?["layout"] as? String) == "map"
        let theme = args?["theme"] as? String ?? "vice"
        let accent = (args?["accent"] as? NSNumber)?.intValue ?? 0xFF4FA3
        let fill = (args?["fill"] as? NSNumber)?.intValue ?? 0x1A0A14
        CarbitH264Capture.shared.setMeter(
          speedKmh: speed,
          backgroundPath: path,
          latitude: latitude?.doubleValue ?? 0,
          longitude: longitude?.doubleValue ?? 0,
          hasCoord: latitude != nil && longitude != nil,
          mapOnly: mapOnly,
          theme: theme,
          accent: accent,
          fill: fill
        )
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// بوابة واجهة الواي فاي en0 من جدول التوجيه، مش تخمين عنوان.
enum DashRoute {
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

  /// الملف بيتجاب من واي فاي الشاشة حتى لو الـ 5G هو المسار الافتراضي.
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
    let header = "GET \(path) HTTP/1.1\r\nHost: \(host):\(port)\r\nConnection: close\r\nAccept: */*\r\n\r\n"
    let params = NWParameters.tcp
    params.requiredInterfaceType = .wifi
    params.prohibitExpensivePaths = false
    let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)
    let queue = DispatchQueue(label: "zontes.dvr.download")
    let once = NSLock()
    var didFinish = false
    var waiting = ""
    var buffer = Data()
    func finish(_ payload: [String: String]) {
      once.lock()
      if didFinish {
        once.unlock()
        return
      }
      didFinish = true
      once.unlock()
      connection.cancel()
      DispatchQueue.main.async { result(payload) }
    }
    connection.stateUpdateHandler = { state in
      switch state {
      case .ready:
        connection.send(content: Data(header.utf8), completion: .contentProcessed { error in
          if let error {
            finish(["error": error.localizedDescription])
            return
          }
          func readMore() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { data, _, isComplete, error in
              if let data, !data.isEmpty { buffer.append(data) }
              if buffer.count > 80 * 1024 * 1024 {
                finish(["error": "file too large"])
                return
              }
              if let error {
                finish(["error": error.localizedDescription])
                return
              }
              if isComplete || httpBodyReady(buffer) {
                writeHttpBody(buffer, dest: dest, finish: finish)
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
        finish(["error": error.localizedDescription])
      default:
        break
      }
    }
    connection.start(queue: queue)
    queue.asyncAfter(deadline: .now() + 180) {
      finish(["error": waiting.isEmpty ? "timeout" : waiting])
    }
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
