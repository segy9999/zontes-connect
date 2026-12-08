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
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// بوابة واجهة الواي فاي en0 من جدول التوجيه، مش تخمين عنوان.
enum DashRoute {
  private static let prefixes = [
    "192.168.3.", "192.168.2.", "192.168.49.", "192.168.43.",
    "192.168.10.", "192.168.4.", "192.72.1.",
  ]

  static func gateway() -> String? {
    let routed = en0Gateways()
    if let match = routed.first(where: isDash) {
      return match
    }
    if let local = en0Address(), isDash(local) {
      return fallback(local)
    }
    return nil
  }

  private static func isDash(_ ip: String) -> Bool {
    prefixes.contains { ip.hasPrefix($0) }
  }

  private static func fallback(_ ip: String) -> String? {
    let parts = ip.split(separator: ".")
    guard parts.count == 4 else { return nil }
    return "\(parts[0]).\(parts[1]).\(parts[2]).1"
  }

  private static let routeHeader = 92
  private static let rtaDestination: Int32 = 0x1
  private static let rtaGateway: Int32 = 0x2

  private static func en0Gateways() -> [String] {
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
    while offset + routeHeader <= length {
      let size = Int(buffer.load(fromByteOffset: offset, as: UInt16.self))
      if size <= 0 || offset + size > length { break }
      let index = buffer.load(fromByteOffset: offset + 4, as: UInt16.self)
      let addrs = buffer.load(fromByteOffset: offset + 12, as: Int32.self)
      var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
      if if_indextoname(UInt32(index), &name) != nil, String(cString: name) == "en0" {
        if let ip = gatewayAddress(buffer, offset + routeHeader, addrs, offset + size), ip != "0.0.0.0" {
          found.append(ip)
        }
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
    return (raw + 3) & ~3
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

  private static func en0Address() -> String? {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0, let first = head else { return nil }
    defer { freeifaddrs(head) }
    var cursor: UnsafeMutablePointer<ifaddrs>? = first
    while let current = cursor {
      let iface = String(cString: current.pointee.ifa_name)
      if iface == "en0", let addr = current.pointee.ifa_addr, addr.pointee.sa_family == sa_family_t(AF_INET) {
        var address = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        if inet_ntop(AF_INET, &address, &text, socklen_t(INET_ADDRSTRLEN)) != nil {
          let ip = String(cString: text)
          if !ip.isEmpty { return ip }
        }
      }
      cursor = current.pointee.ifa_next
    }
    return nil
  }
}
