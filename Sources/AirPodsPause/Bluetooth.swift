import AppKit
import Foundation
import IOBluetooth
import PauseCore

/// Only expose paired headphone / headset devices. No discovery or pairing.
enum Bluetooth {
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
  private var notice: IOBluetoothUserNotification?
  private var expiry: Timer?
  private var fallback: Timer?
  private(set) var pause = Pause()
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
    clear()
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

  func stop() {
    clear()
    onChange?()
  }

  private func clear() {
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
      stop()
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
    warning = result == 0 || !device.isConnected() ? nil : "Couldn’t disconnect. Retrying…"
  }
}
