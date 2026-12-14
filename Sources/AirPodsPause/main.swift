import AppKit
import PauseCore
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let monitor = ConnectionMonitor()
  private let preference = "selectedHeadphones"
  private var status: NSStatusItem!
  private let menu = NSMenu()
  private var menuOpen = false

  func applicationDidFinishLaunching(_ note: Notification) {
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    guard let button = status.button else {
      NSApp.terminate(nil)
      return
    }
    button.target = self
    button.action = #selector(clicked)
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    button.imagePosition = .imageLeading
    button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    button.setAccessibilityLabel("AirPods Pause")
    menu.delegate = self
    menu.autoenablesItems = false
    monitor.recovery.watch(monitor, afterPause: false)
    monitor.onChange = { [weak self] in self?.refresh() }
    refresh()
    let event = NSAppleEventManager.shared().currentAppleEvent
    let atLogin =
      event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    if !atLogin && !CommandLine.arguments.contains("--quiet") {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.show() }
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    DispatchQueue.main.async { self.show() }
    return true
  }

  func applicationWillTerminate(_ note: Notification) { monitor.stop() }

  @objc private func clicked() {
    if monitor.reconnect == nil && NSApp.currentEvent?.modifierFlags.contains(.option) == true {
      if monitor.pause.active() { resume() } else { begin(.until(Date().addingTimeInterval(1800))) }
    } else {
      show()
    }
  }

  private func show() {
    guard !menuOpen, let b = status.button else { return }
    monitor.expireIfNeeded()
    populate()
    if let window = b.window, window.occlusionState.contains(.visible), window.screen != nil {
      menu.popUp(
        positioning: nil, at: NSPoint(x: 0, y: b.isFlipped ? b.bounds.maxY + 4 : -4), in: b)
    } else {
      menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
  }

  @discardableResult private func add(
    _ text: String, _ symbol: String? = nil, _ action: Selector? = nil, key: String = ""
  ) -> NSMenuItem {
    let item = NSMenuItem(title: text, action: action, keyEquivalent: key)
    item.target = self
    item.isEnabled = action != nil
    if let symbol {
      item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
    }
    menu.addItem(item)
    return item
  }

  private func selected(_ list: [Headphones]) -> Headphones? {
    let saved = UserDefaults.standard.string(forKey: preference)
    let chosen = Headphones.selection(in: list, saved: saved)
    if saved == nil, let chosen {
      UserDefaults.standard.set(chosen.id.address, forKey: preference)
    }
    return chosen
  }

  private func populate() {
    menu.removeAllItems()
    if let operation = monitor.reconnect {
      menu.addItem(.sectionHeader(title: operation.target.name))
      add("Connecting to this Mac…", "antenna.radiowaves.left.and.right")
      menu.addItem(.separator())
      add("Quit AirPods Pause", nil, #selector(quit), key: "q")
      return
    }
    let devices = Bluetooth.paired()
    let target = monitor.pause.target ?? selected(devices)
    menu.addItem(.sectionHeader(title: target?.name ?? "AirPods Pause"))
    if monitor.pause.mode != nil {
      add(
        monitor.warning ?? stateText,
        monitor.warning == nil ? "pause.circle" : "exclamationmark.triangle")
      add("Resume switching", "play.fill", #selector(resume), key: "r")
      add("Connect to Mac now", "headphones", #selector(connectToMac))
      if case .until = monitor.pause.mode {
        let item = add("Reconnect when timer ends", nil, #selector(toggleReconnect))
        item.state = monitor.pause.reconnectAtEnd ? .on : .off
        item.toolTip = "For this timer only. May move audio from another device."
      }
    } else if let target {
      if Bluetooth.connected(target.id) {
        add("Connected to this Mac", "checkmark.circle")
      } else {
        if let warning = monitor.warning { add(warning, "exclamationmark.triangle") }
        add("Connect to Mac", "headphones", #selector(connectToMac), key: "r")
      }
    } else {
      add(
        devices.isEmpty ? "No paired headphones found" : "Choose headphones to start", "headphones")
    }

    if target != nil {
      menu.addItem(.separator())
      if monitor.pause.mode != .manual {
        add("Pause until I resume", "pause.fill", #selector(manual), key: "p")
      }
      menu.addItem(
        .sectionHeader(title: monitor.pause.mode == nil ? "Pause for" : "Set a new timer"))
      for (minutes, label) in [
        (15, "15 minutes"), (30, "30 minutes"), (60, "1 hour"), (120, "2 hours"),
      ] {
        let item = add(label, "timer", #selector(startTimer(_:)))
        item.tag = minutes
        item.toolTip =
          "Disconnect from this Mac until " + time(Date().addingTimeInterval(Double(minutes * 60)))
      }
    }

    menu.addItem(.separator())
    if monitor.pause.mode == nil {
      if !devices.isEmpty {
        let list = NSMenu()
        for device in devices {
          let duplicate = devices.filter { $0.name == device.name }.count > 1
          let title = device.name + (duplicate ? " · " + device.id.address.suffix(5) : "")
          let item = list.addItem(
            withTitle: title, action: #selector(choose(_:)), keyEquivalent: "")
          item.target = self
          item.representedObject = device.id.address
          item.state = device.id == target?.id ? .on : .off
        }
        let chooser = add("Choose headphones", "headphones")
        chooser.submenu = list
        chooser.isEnabled = true
      }
      if target == nil {
        add("Bluetooth settings…", "gearshape", #selector(openBluetooth))
        add("Bluetooth permissions…", "hand.raised", #selector(openPrivacy))
      }
    }
    if #available(macOS 14.2, *) {
      let automatic = add("Recover on next playback", nil, #selector(toggleRecovery))
      automatic.state = monitor.recovery.enabled ? .on : .off
      automatic.toolTip =
        "After a pause, check for a blocked connection when the frontmost app plays audio."
    }
    let login = add("Open at login", nil, #selector(loginToggle))
    let state = SMAppService.mainApp.status
    login.state = state == .enabled ? .on : .off
    if state == .requiresApproval { login.title = "Allow in Login Items…" }
    add(
      monitor.pause.mode != nil ? "End pause and quit" : "Quit AirPods Pause", nil, #selector(quit),
      key: "q")
  }

  func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
  func menuDidClose(_ menu: NSMenu) { menuOpen = false }

  @objc private func choose(_ item: NSMenuItem) {
    guard monitor.pause.mode == nil, let id = item.representedObject as? String else { return }
    monitor.recovery.forget()
    monitor.stop()
    UserDefaults.standard.set(id, forKey: preference)
    DispatchQueue.main.async { self.show() }
  }

  @objc private func openBluetooth() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
  }

  @objc private func openPrivacy() {
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!)
  }

  @objc private func toggleRecovery() {
    monitor.recovery.enabled.toggle()
    if monitor.recovery.enabled { monitor.recovery.watch(monitor, afterPause: true) }
    refresh()
  }

  @objc private func loginToggle() {
    let service = SMAppService.mainApp
    do {
      switch service.status {
      case .enabled: try service.unregister()
      case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
      default: try service.register()
      }
    } catch { NSAlert(error: error).runModal() }
  }

  @objc private func quit() { NSApp.terminate(nil) }
  @objc private func startTimer(_ item: NSMenuItem) {
    begin(.until(Date().addingTimeInterval(Double(item.tag * 60))))
  }
  @objc private func manual() { begin(.manual) }
  @objc private func resume() { monitor.stop() }
  @objc private func toggleReconnect() { monitor.toggleTimerReconnect() }

  @objc private func connectToMac() {
    guard let target = monitor.pause.target ?? selected(Bluetooth.paired()) else {
      DispatchQueue.main.async { self.show() }
      return
    }
    monitor.connect(target)
  }

  private func begin(_ mode: PauseMode) {
    guard let target = monitor.pause.target ?? selected(Bluetooth.paired()) else {
      DispatchQueue.main.async { self.show() }
      return
    }
    monitor.start(mode, target: target)
  }

  private func time(_ end: Date) -> String { end.formatted(date: .omitted, time: .shortened) }

  private var stateText: String {
    switch monitor.pause.mode {
    case .manual: return "Paused until you resume"
    case .until(let end): return "Paused until " + time(end)
    case nil: return monitor.recovery.armed ? "Waiting for Mac playback" : "AirPods Pause is off"
    }
  }

  private func refresh() {
    guard let b = status.button else { return }
    let paused = monitor.pause.mode != nil
    b.image = paused ? StatusIcon.paused : StatusIcon.idle
    if monitor.reconnect != nil {
      b.title = " …"
      b.toolTip = "Connecting to this Mac…"
      if menuOpen { menu.cancelTracking() }
      return
    }
    if monitor.warning != nil {
      b.title = " !"
    } else if case .until(let end) = monitor.pause.mode {
      let minutes = max(1, Int(ceil(end.timeIntervalSinceNow / 60)))
      b.title = " \(minutes)m"
    } else {
      b.title = ""
    }
    let shortcut =
      paused ? "Option-click to resume switching" : "Option-click to pause for 30 minutes"
    b.toolTip = (monitor.warning ?? stateText) + " · " + shortcut
    if menuOpen && !paused { menu.cancelTracking() }
  }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.run()
