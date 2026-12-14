import Foundation

/// Recognize only a matching pair of Smart Routing observations. Never infer
/// that silence, a missing field, or Bluetooth proximity alone permits a handoff.
public struct RecoveryEvidence {
  private let address: String
  private var idleAt: Date?
  private var deniedAt: Date?

  public init(target: DeviceID) {
    address = target.address.uppercased().replacingOccurrences(of: "-", with: ":")
  }

  public mutating func observe(_ message: String, at date: Date) {
    if message.contains("srDiscDevice btAddress \(address) ") {
      idleAt = nil
      deniedAt = nil
      guard let fields = message.components(separatedBy: " isNb ").last,
        fields.hasPrefix("yes ts1 Idle "),
        fields.contains(" nbInEar InEar "), fields.contains(" nbSt Idle "),
        ["Watch", "Idle", "Unknown"].contains(where: { fields.contains(" ts2 \($0) ") })
      else { return }
      idleAt = date
    } else if message.contains("Skip, Wx \(address) reason ") {
      deniedAt = message.hasSuffix("reason manually disconnect previously") ? date : nil
    } else if message.contains("IsManualDisconnectLastTime \(address)") {
      idleAt = nil
      deniedAt = nil
    }
  }

  public func ready(at now: Date) -> Bool {
    guard let idleAt, let deniedAt else { return false }
    return (0...1).contains(deniedAt.timeIntervalSince(idleAt))
      && (0...12).contains(now.timeIntervalSince(deniedAt))
  }
}
