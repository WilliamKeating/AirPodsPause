import Foundation

/// A single, bounded connection request. A successful openConnection return code
/// only acknowledges the request, so observe the link separately.
public struct Reconnect {
  public enum Step: Equatable { case wait, open, connected, failed }
  public let target: Headphones
  private let earliest: Date
  private let deadline: Date
  private var requested = false
  private var connectedSince: Date?

  public init(target: Headphones, lastDisconnect: Date?, now: Date = Date()) {
    self.target = target
    earliest = max(now, lastDisconnect?.addingTimeInterval(3) ?? now)
    deadline = now.addingTimeInterval(14)
  }

  public mutating func step(address: String?, connected: Bool, now: Date = Date()) -> Step {
    guard DeviceID(address) == target.id, now < deadline else { return .failed }
    guard now >= earliest else { return .wait }
    if connected {
      let since = connectedSince ?? now
      connectedSince = since
      return now.timeIntervalSince(since) >= 1 ? .connected : .wait
    }
    connectedSince = nil
    guard !requested else { return .wait }
    requested = true
    return .open
  }
}
