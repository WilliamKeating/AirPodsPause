import AppKit
import CoreAudio
import PauseCore

enum Playback {
  private static func property(_ id: AudioObjectID, _ key: AudioObjectPropertySelector) -> [UInt32]
  {
    var a = AudioObjectPropertyAddress(
      mSelector: key, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
    var n: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
    var values = [UInt32](repeating: 0, count: Int(n) / 4)
    guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &values) == noErr else { return [] }
    return Array(values.prefix(Int(n) / 4))
  }

  static func foregroundPlayer() -> String? {
    guard #available(macOS 14.2, *),
      let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
      let output = property(1, kAudioHardwarePropertyDefaultOutputDevice).first,
      property(output, kAudioDevicePropertyTransportType).first == kAudioDeviceTransportTypeBuiltIn,
      property(output, kAudioDevicePropertyDeviceIsRunningSomewhere).first == 1
    else { return nil }
    for player in property(1, kAudioHardwarePropertyProcessObjectList) {
      guard property(player, kAudioProcessPropertyIsRunningOutput).first == 1 else { continue }
      var a = AudioObjectPropertyAddress(
        mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: 0)
      var value: Unmanaged<CFString>?
      var size = UInt32(MemoryLayout.size(ofValue: value))
      guard AudioObjectGetPropertyData(player, &a, 0, nil, &size, &value) == noErr,
        let id = value?.takeRetainedValue() as String?
      else { continue }
      if id == front || id.hasPrefix(front + ".") { return front }
    }
    return nil
  }
}

/// This check runs only after our own disconnect, when a foreground app starts
/// playback on the Mac. Read just this pair's latest routing decisions in memory.
enum RoutingHistory {
  static func blockedAndIdle(_ id: DeviceID) -> Bool {
    let address = id.address.uppercased().replacingOccurrences(of: "-", with: ":")
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/log")
    let filter = """
      process == "audioaccessoryd" AND (
        eventMessage CONTAINS "srDiscDevice btAddress \(address) " OR
        eventMessage CONTAINS "Skip, Wx \(address) reason " OR
        eventMessage CONTAINS "IsManualDisconnectLastTime \(address)")
      """
    task.arguments = ["show", "--last", "12s", "--style", "ndjson", "--predicate", filter]
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = FileHandle.nullDevice
    do { try task.run() } catch { return false }
    let timeout = DispatchWorkItem { if task.isRunning { task.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + 4, execute: timeout)
    defer { timeout.cancel() }
    let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { return false }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZ"
    var evidence = RecoveryEvidence(target: id)
    for line in bytes.split(separator: 10) {
      guard let event = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
        let stamp = event["timestamp"] as? String,
        let time = formatter.date(from: stamp),
        let message = event["eventMessage"] as? String
      else { continue }
      evidence.observe(message, at: time)
    }
    return evidence.ready(at: Date())
  }
}

final class RecoveryMonitor {
  private let key = "pendingPlaybackRestore"
  private var timer: Timer?
  private var generation = UUID()
  private var player: String?
  private var ticks = 0
  private var busy = false
  private var ignoredPlayer: String?
  private var wakeObserver: NSObjectProtocol?

  init() {
    wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      guard let self, self.armed else { return }
      self.generation = UUID()
      self.ignoredPlayer = nil
      self.player = nil
      self.ticks = 0
    }
  }

  deinit {
    timer?.invalidate()
    if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
  }
  private var pending: DeviceID? {
    get { DeviceID(UserDefaults.standard.string(forKey: key)) }
    set { UserDefaults.standard.set(newValue?.address, forKey: key) }
  }
  private weak var monitor: ConnectionMonitor?
  var armed: Bool { timer != nil }

  var enabled: Bool {
    get { !UserDefaults.standard.bool(forKey: "disablePlaybackRecovery") }
    set {
      UserDefaults.standard.set(!newValue, forKey: "disablePlaybackRecovery")
      if !newValue { forget() }
    }
  }

  func record(_ id: DeviceID) {
    if #available(macOS 14.2, *), enabled, pending != id { pending = id }
  }

  func suspend() {
    generation = UUID()
    timer?.invalidate()
    timer = nil
    player = nil
    ticks = 0
  }

  func forget() {
    suspend()
    pending = nil
  }

  func watch(_ monitor: ConnectionMonitor, afterPause: Bool) {
    suspend()
    guard enabled, let id = pending, monitor.pause.mode == nil, monitor.reconnect == nil else {
      return
    }
    guard DeviceID(UserDefaults.standard.string(forKey: "selectedHeadphones")) == id else {
      forget()
      return
    }
    self.monitor = monitor
    ignoredPlayer = afterPause ? Playback.foregroundPlayer() : nil
    let check = Timer(fire: Date() + 3, interval: 2, repeats: true) { [weak self] _ in self?.tick()
    }
    check.tolerance = 0.35
    timer = check
    RunLoop.main.add(check, forMode: .common)
  }

  private func tick() {
    guard let monitor, let id = pending, monitor.pause.mode == nil, monitor.reconnect == nil else {
      suspend()
      return
    }
    if Bluetooth.connected(id) {
      forget()
      monitor.onChange?()
      return
    }
    guard let source = Playback.foregroundPlayer() else {
      player = nil
      ticks = 0
      ignoredPlayer = nil
      return
    }
    guard source != ignoredPlayer else { return }
    ignoredPlayer = nil
    if player != source {
      player = source
      ticks = 0
    }
    ticks += 1
    // Two bounded checks per playback session. No continuous log stream.
    guard !busy, ticks == 2 || ticks == 5 else { return }
    busy = true
    let token = generation
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let eligible = RoutingHistory.blockedAndIdle(id)
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.busy = false
        guard eligible, self.generation == token, self.pending == id,
          self.player == source, Playback.foregroundPlayer() == source,
          let monitor = self.monitor, monitor.pause.mode == nil, monitor.reconnect == nil,
          !Bluetooth.connected(id),
          let pair = Bluetooth.paired().first(where: { $0.id == id })
        else { return }
        self.forget()
        monitor.connect(pair)
      }
    }
  }
}
