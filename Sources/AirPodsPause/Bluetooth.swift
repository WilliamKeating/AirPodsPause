import AppKit
import Foundation
import IOBluetooth
import PauseCore

/// Only expose paired headphone / headset devices. No discovery or pairing.
enum Bluetooth {
  static func connected(_ id: DeviceID) -> Bool {
    IOBluetoothDevice(addressString: id.address)?.isConnected() == true
  }

  static func paired() -> [Headphones] {
    let devices = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
    let types = [
      kBluetoothDeviceClassMinorAudioHeadphones, kBluetoothDeviceClassMinorAudioHeadset,
      kBluetoothDeviceClassMinorAudioHandsFree,
    ]
    var seen = Set<DeviceID>()
    return devices.compactMap { device -> Headphones? in
      guard device.deviceClassMajor == kBluetoothDeviceClassMajorAudio,
        types.contains(Int(device.deviceClassMinor)),
        let id = DeviceID(device.addressString), seen.insert(id).inserted
      else { return nil }
      let name = device.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      return Headphones(id: id, name: name.isEmpty ? "Headphones" : name)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}

/// The observer and fallback poll only exist during a pause.
final class ConnectionMonitor: NSObject {
  let recovery = RecoveryMonitor()
  private var notice: IOBluetoothUserNotification?
  private var expiry: Timer?
  private var fallback: Timer?
  private(set) var pause = Pause()
  private(set) var reconnect: Reconnect?
  private var verification: Timer?
  private var lastDisconnect: (id: DeviceID, date: Date)?
  private var pendingDevice: IOBluetoothDevice?
  private(set) var warning: String?
  var onChange: (() -> Void)?

  override init() {
    super.init()
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(check), name: NSWorkspace.didWakeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(check), name: .NSSystemClockDidChange, object: nil)
  }

  func start(_ mode: PauseMode, target: Headphones) {
    recovery.suspend()
    let previous = pause
    clear()
    pause = previous
    pause.start(mode, for: target)
    notice = IOBluetoothDevice.register(
      forConnectNotifications: self, selector: #selector(connected(_:device:)))
    if case .until(let end) = mode {
      let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.check() }
      expiry = timer
      RunLoop.main.add(timer, forMode: .common)
    }
    // Some Bluetooth stacks miss connect callbacks during wake and handoff.
    let poll = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
    poll.tolerance = 0.5
    fallback = poll
    RunLoop.main.add(poll, forMode: .common)
    check()
  }

  func toggleTimerReconnect() {
    guard case .until = pause.mode else { return }
    pause.reconnectAtEnd.toggle()
  }

  func expireIfNeeded() {
    guard pause.mode != nil, !pause.active() else { return }
    if let target = pause.restoreTarget() {
      connect(target)
    } else {
      stop()
    }
  }

  func connect(_ target: Headphones) {
    clear()
    recovery.suspend()
    let last = lastDisconnect?.id == target.id ? lastDisconnect?.date : nil
    reconnect = Reconnect(target: target, lastDisconnect: last)
    let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.verify() }
    verification = timer
    RunLoop.main.add(timer, forMode: .common)
    onChange?()
    verify()
  }

  private func verify() {
    guard let target = reconnect?.target else { return }
    guard let device = IOBluetoothDevice(addressString: target.id.address) else {
      finishConnection(false)
      return
    }
    let step = reconnect?.step(address: device.addressString, connected: device.isConnected())
    switch step {
    case .open:
      // Never pair or substitute another headset when the original disappeared.
      guard Bluetooth.paired().contains(where: { $0.id == target.id }) else {
        finishConnection(false)
        return
      }
      pendingDevice = device
      if device.openConnection(self) != 0 && !device.isConnected() { finishConnection(false) }
    case .connected: finishConnection(true)
    case .failed: finishConnection(false)
    case .wait, nil: break
    }
  }

  // IOBluetooth calls this selector for asynchronous opens. The timer verifies
  // the actual link, including callbacks that arrive before the link settles.
  @objc(connectionComplete:status:)
  func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.pendingDevice === device else { return }
      self.verify()
    }
  }

  private func finishConnection(_ connected: Bool) {
    clear()
    if connected {
      recovery.forget()
    } else {
      warning = "Couldn’t connect. Try Control Center."
      recovery.watch(self, afterPause: true)
    }
    onChange?()
  }

  func stop() {
    clear()
    recovery.watch(self, afterPause: true)
    onChange?()
  }

  private func clear() {
    verification?.invalidate()
    verification = nil
    reconnect = nil
    pendingDevice = nil
    pause.stop()
    warning = nil
    notice?.unregister()
    notice = nil
    expiry?.invalidate()
    expiry = nil
    fallback?.invalidate()
    fallback = nil
  }

  @objc private func connected(
    _ notification: IOBluetoothUserNotification, device: IOBluetoothDevice
  ) {
    let id = DeviceID(device.addressString)
    DispatchQueue.main.async { [weak self] in
      guard let self, let id, self.pause.target?.id == id else { return }
      self.check()
    }
  }

  @objc private func check() {
    guard let target = pause.target else { return }
    guard pause.active() else {
      expireIfNeeded()
      return
    }
    defer { onChange?() }
    guard let device = IOBluetoothDevice(addressString: target.id.address),
      DeviceID(device.addressString) == target.id
    else {
      warning = "Bluetooth unavailable. Retrying…"
      return
    }

    let connected = device.isConnected()
    if !connected { warning = nil }
    guard pause.shouldDisconnect(device.addressString, connected: connected) else { return }
    let result = device.closeConnection()
    if result == 0 {
      pause.recordDisconnect(for: target.id)
      lastDisconnect = (target.id, Date())
      recovery.record(target.id)
    }
    warning = result == 0 || !device.isConnected() ? nil : "Couldn’t disconnect. Retrying…"
  }
}
