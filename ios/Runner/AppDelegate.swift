import Darwin
import Flutter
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
    config.waitsForConnectivity = true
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
