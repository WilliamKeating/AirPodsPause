import Foundation

/// Use a stable identifier even when headphones are renamed or two pairs share a name.
public struct DeviceID: Hashable {
  public let address: String

  public init?(_ value: String?) {
    guard let value else { return nil }
    let normalized = value.lowercased().replacingOccurrences(of: ":", with: "-")
    let octets = normalized.split(separator: "-", omittingEmptySubsequences: false)
    guard octets.count == 6,
      octets.allSatisfy({ $0.utf8.count == 2 && $0.allSatisfy(\.isHexDigit) }),
      normalized != "00-00-00-00-00-00", normalized != "ff-ff-ff-ff-ff-ff"
    else { return nil }
    self.address = normalized
  }
}

public struct Headphones: Equatable {
  public let id: DeviceID
  public let name: String

  public init(id: DeviceID, name: String) {
    self.id = id
    self.name = name
  }

  /// A missing saved pair must never redirect a pause to another pair.
  public static func selection(in list: [Self], saved: String?) -> Self? {
    if let saved {
      return list.first { $0.id == DeviceID(saved) }
    }
    return list.count == 1 ? list.first : nil
  }
}

public enum PauseMode: Equatable {
  case manual
  case until(Date)
}

public struct Pause {
  public private(set) var target: Headphones?
  public private(set) var mode: PauseMode?
  private var lastAttempt: TimeInterval?
  public private(set) var didDisconnect = false
  public var reconnectAtEnd = false

  public mutating func recordDisconnect(for id: DeviceID) {
    if target?.id == id { didDisconnect = true }
  }

  /// Opt-in is scoped to one timer. Never grab audio long after a sleeping Mac wakes.
  public func restoreTarget(at now: Date = Date()) -> Headphones? {
    guard case .until(let end) = mode, reconnectAtEnd, didDisconnect,
      now >= end, now.timeIntervalSince(end) < 30
    else { return nil }
    return target
  }

  public init() {}

  public mutating func start(_ mode: PauseMode, for device: Headphones) {
    didDisconnect = target?.id == device.id && didDisconnect
    reconnectAtEnd = false
    self.mode = mode
    target = device
    lastAttempt = nil
  }

  public mutating func stop() {
    self = Pause()
  }

  public func active(at now: Date = Date()) -> Bool {
    switch mode {
    case .manual: return true
    case .until(let end): return end > now
    case nil: return false
    }
  }

  /// Check the target and deadline again at the point of disconnection, including after sleep.
  public mutating func shouldDisconnect(
    _ address: String?, connected: Bool, now: Date = Date(),
    uptime: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> Bool {
    guard active(at: now), let target, DeviceID(address) == target.id else { return false }
    guard connected else {
      lastAttempt = nil
      return false
    }
    if let lastAttempt, uptime - lastAttempt < 1 { return false }
    lastAttempt = uptime
    return true
  }
}
