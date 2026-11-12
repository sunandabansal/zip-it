import AppKit
import Carbon
import CoreAudio
import ServiceManagement
import UserNotifications

final class App: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
  let audio = Audio()
  let defaults = UserDefaults.standard
  var lastDevice: AudioDeviceID?
  var activeClients = Set<Int32>()
  var startupFailure: String?
  var loginFailure: String?
  var notificationStatus = "Notifications: checking permission…"
  let notifications = UNUserNotificationCenter.current()
  var item: NSStatusItem!
  var timer: Timer?
  var hotKey: EventHotKeyRef?
  var shortcutFailure: OSStatus?
  var handler: EventHandlerRef?
  var selected: AudioDeviceID {
    let uid = defaults.string(forKey: "device")
    return uid == nil
      ? audio.defaultInput
      : audio.devices().first { audio.string($0, kAudioDevicePropertyDeviceUID) == uid } ?? 0
  }
  var saved: [String: [String: Float]] {
    get { defaults.dictionary(forKey: "restore") as? [String: [String: Float]] ?? [:] }
    set { defaults.set(newValue, forKey: "restore") }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    defaults.register(defaults: ["startMuted": true, "notifyMuted": true])
    notifications.delegate = self
    let turnOn = UNNotificationAction(
      identifier: "unmute", title: "Turn microphone on", options: [.foreground])
    let keepOff = UNNotificationAction(identifier: "keepMuted", title: "Keep muted", options: [])
    notifications.setNotificationCategories([
      UNNotificationCategory(
        identifier: "mutedInput", actions: [turnOn, keepOff], intentIdentifiers: [], options: [])
    ])
    if defaults.bool(forKey: "notifyMuted") {
      notifications.requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
        self?.checkNotificationPermission()
      }
    }
    checkNotificationPermission()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    // Retain the original autosave key so the chosen menu-bar position survives renaming.
    item.autosaveName = "MicBar"
    item.button?.imageScaling = .scaleNone
    item.button?.target = self
    item.button?.action = #selector(click)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, context in
        guard let context else { return OSStatus(eventNotHandledErr) }
        let app = Unmanaged<App>.fromOpaque(context).takeUnretainedValue()
        DispatchQueue.main.async { app.toggle() }
        return noErr
      }, 1,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      ], Unmanaged.passUnretained(self).toOpaque(), &handler)
    tick()
    registerShortcut()
    // The user requested that the icon be available after login.
    if !defaults.bool(forKey: "zipItLoginConfigured") {
      do {
        if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
        if SMAppService.mainApp.status != .requiresApproval { try SMAppService.mainApp.register() }
        defaults.set(true, forKey: "zipItLoginConfigured")
      } catch {
        loginFailure = "Launch at login could not be enabled: \(error.localizedDescription)"
      }
    }
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick()
    }
  }
  func state() -> (Bool?, String) {
    let d = selected
    guard d != 0 else { return (nil, "Input unavailable") }
    let c = audio.controls(d, kAudioDevicePropertyMute)
    if !c.isEmpty { return (audio.muted(d, c), "Native input mute") }
    let v = audio.volumes(d, audio.controls(d, kAudioDevicePropertyVolumeScalar))
    return (
      v.map { $0.allSatisfy { $0 == 0 } }, v == nil ? "Mute unsupported" : "Input volume fallback"
    )
  }
  func refresh() {
    let (muted, mode) = state()
    let symbol =
      startupFailure?.hasPrefix("Could not start muted:") == true
      ? "exclamationmark.triangle"
      : muted == true ? "mic.slash.fill" : muted == false ? "mic.fill" : "exclamationmark.triangle"
    let label =
      muted == true
      ? "Microphone muted" : muted == false ? "Microphone unmuted" : "Microphone status unavailable"
    item.button?.image = Self.statusImage(
      muted: muted, warning: startupFailure?.hasPrefix("Could not start muted:") == true,
      symbol: symbol, label: label, shortcut: hotKey == nil ? nil : shortcutDisplay)
    item.button?.title = ""
    item.button?.setAccessibilityLabel(label)
    item.button?.toolTip =
      "\(label) · \(audio.string(selected,kAudioObjectPropertyName)) — \(mode). Click to toggle; right-click for settings."
  }
  func tick() {
    let device = selected
    if lastDevice != device {
      lastDevice = device
      activeClients = []
      if defaults.bool(forKey: "startMuted"), device != 0 {
        do {
          try muteForStartup(device)
          startupFailure = nil
        } catch {
          startupFailure = "Could not start muted: \(error.localizedDescription)"
          sendNotice(title: "Microphone could not be muted", body: error.localizedDescription)
        }
      }
    }
    refresh()
    let activity = audio.inputActivity()
    let relevant = activity.clients.filter { $0.devices?.contains(device) == true }
    let newlyActive = relevant.filter { !activeClients.contains($0.pid) }
    // Keep the previous set through incomplete snapshots to avoid repeated prompts.
    let current = Set(relevant.map { $0.pid })
    activeClients = activity.complete ? current : activeClients.union(current)
    if defaults.bool(forKey: "notifyMuted"), state().0 == true, !newlyActive.isEmpty {
      let names = Array(Set(newlyActive.map { $0.name })).sorted().joined(separator: ", ")
      sendNotice(
        title: "Your microphone is muted",
        body:
          "\(names) started using this input. Turn on \(audio.string(device,kAudioObjectPropertyName))?",
        device: device)
    }
  }
  func muteForStartup(_ device: AudioDeviceID) throws {
    let controls = audio.controls(device, kAudioDevicePropertyMute)
    if !controls.isEmpty {
      for control in controls { try audio.write(device, control, UInt32(1)) }
      guard audio.muted(device, controls) == true else {
        throw AudioFailure(message: "The device did not retain native mute.")
      }
    } else {
      guard defaults.bool(forKey: "fallback") else {
        throw AudioFailure(
          message:
            "This input has no native mute. Enable volume fallback in Zip It to allow automatic muting."
        )
      }
      let cs = audio.controls(device, kAudioDevicePropertyVolumeScalar)
      guard let levels = audio.volumes(device, cs) else {
        throw AudioFailure(message: "This input cannot be muted by Zip It.")
      }
      if !levels.allSatisfy({ $0 == 0 }) {
        let uid = audio.string(device, kAudioDevicePropertyDeviceUID)
        var values = saved
        values[uid] = Dictionary(
          uniqueKeysWithValues: zip(cs, levels).map { (String($0.0.element), $0.1) })
        saved = values
        for control in cs { try audio.write(device, control, Float32(0)) }
      }
      guard audio.volumes(device, cs)?.allSatisfy({ $0 == 0 }) == true else {
        throw AudioFailure(message: "The input did not retain volume zero.")
      }
    }
  }
  func sendNotice(title: String, body: String, device: AudioDeviceID? = nil) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    if let device {
      content.categoryIdentifier = "mutedInput"
      content.userInfo = ["uid": audio.string(device, kAudioDevicePropertyDeviceUID)]
    }
    notifications.add(
      UNNotificationRequest(
        identifier: device == nil ? "muteFailure" : "mutedInput", content: content, trigger: nil)
    ) { error in
      if let error { NSLog("Zip It notification: %@", error.localizedDescription) }
    }
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) { completionHandler([.banner, .list]) }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    DispatchQueue.main.async {
      if response.actionIdentifier == "unmute" {
        let uid = response.notification.request.content.userInfo["uid"] as? String
        if uid == self.audio.string(self.selected, kAudioDevicePropertyDeviceUID) {
          if self.state().0 == true { self.toggle() }
        } else {
          self.alert(
            "The selected input has changed. Use the microphone icon to turn on the intended device."
          )
        }
      }
      completionHandler()
    }
  }
  func checkNotificationPermission() {
    notifications.getNotificationSettings { [weak self] settings in
      DispatchQueue.main.async {
        if settings.authorizationStatus == .authorized,
          self?.notificationStatus != "Notifications allowed (subject to Focus)"
        {
          self?.activeClients = []
        }
        self?.notificationStatus =
          settings.authorizationStatus == .authorized
          ? "Notifications allowed (subject to Focus)"
          : "Notifications not allowed — enable in System Settings"
      }
    }
  }
  @objc func startMuted() {
    defaults.set(!defaults.bool(forKey: "startMuted"), forKey: "startMuted")
    if defaults.bool(forKey: "startMuted") {
      lastDevice = nil
      tick()
    }
  }
  @objc func notificationSetting() {
    let enabled = !defaults.bool(forKey: "notifyMuted")
    defaults.set(enabled, forKey: "notifyMuted")
    if enabled {
      notifications.requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
        self?.checkNotificationPermission()
      }
    }
  }
  @objc func click() {
    if NSApp.currentEvent?.type == .rightMouseUp { showMenu() } else { toggle() }
  }
  func alert(_ text: String) {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Zip It"
    a.informativeText = text
    a.runModal()
  }
  @objc func toggle() {
    let d = selected
    guard d != 0 else {
      alert("The selected input is disconnected. Choose an available input from the menu.")
      return
    }
    let c = audio.controls(d, kAudioDevicePropertyMute)
    do {
      if !c.isEmpty {
        guard let old = audio.muted(d, c) else {
          throw AudioFailure(message: "Cannot read native mute state.")
        }
        for control in c { try audio.write(d, control, UInt32(old ? 0 : 1)) }
        guard audio.muted(d, c) == !old else {
          throw AudioFailure(message: "The device did not retain the requested mute state.")
        }
      } else {
        guard defaults.bool(forKey: "fallback") else {
          alert(
            "This input has no writable native mute control. Right-click and enable volume fallback to use input volume zero instead. This is not a hardware privacy switch; another app can raise the volume."
          )
          return
        }
        let cs = audio.controls(d, kAudioDevicePropertyVolumeScalar)
        guard let values = audio.volumes(d, cs) else {
          throw AudioFailure(
            message:
              "This input supports neither native mute nor a complete writable input-volume control. Use the call app’s mute or the device’s physical switch."
          )
        }
        let uid = audio.string(d, kAudioDevicePropertyDeviceUID)
        if values.allSatisfy({ $0 == 0 }) {
          guard let previous = saved[uid], cs.allSatisfy({ previous[String($0.element)] != nil })
          else {
            throw AudioFailure(
              message:
                "Input volume is already zero, but no saved level exists. Raise it in System Settings → Sound → Input first."
            )
          }
          for control in cs { try audio.write(d, control, previous[String(control.element)]!) }
          // Keep restoration levels until the read-back check succeeds.
        } else {
          var s = saved
          s[uid] = Dictionary(
            uniqueKeysWithValues: zip(cs, values).map { (String($0.0.element), $0.1) })
          saved = s
          for control in cs { try audio.write(d, control, Float32(0)) }
        }
        guard let after = audio.volumes(d, cs),
          after.allSatisfy({ $0 == 0 }) != values.allSatisfy({ $0 == 0 })
        else {
          throw AudioFailure(message: "The device did not retain the requested volume change.")
        }
        if values.allSatisfy({ $0 == 0 }) {
          var s = saved
          s.removeValue(forKey: uid)
          saved = s
        }
      }
      startupFailure = nil
    } catch {
      alert(
        "\(error.localizedDescription) Some channels may have changed; check Sound settings before continuing."
      )
    }
    refresh()
  }
  func row(
    _ menu: NSMenu, _ title: String, _ action: Selector? = nil, _ object: Any? = nil,
    _ checked: Bool = false
  ) {
    let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
    i.target = self
    i.representedObject = object
    i.state = checked ? .on : .off
    menu.addItem(i)
  }
  func showMenu() {
    checkNotificationPermission()
    let m = NSMenu()
    let (s, mode) = state()
    row(m, "\(s == true ? "Muted" : s == false ? "Unmuted" : "Unavailable") · \(mode)")
    let running = audio.read(
      selected,
      audio.address(kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal),
      UInt32(0))
    row(
      m,
      running == nil
        ? "Device activity: unknown"
        : running! > 0 ? "Device active (input or output)" : "Device idle (driver report)")
    if let startupFailure { row(m, startupFailure) }
    if let loginFailure { row(m, loginFailure) }
    if defaults.bool(forKey: "notifyMuted") { row(m, notificationStatus) }
    row(m, "Toggle microphone", #selector(toggle))
    m.addItem(.separator())
    row(
      m, "Follow system default input", #selector(choose), "",
      defaults.string(forKey: "device") == nil)
    for d in audio.devices() {
      let uid = audio.string(d, kAudioDevicePropertyDeviceUID)
      row(
        m,
        audio.string(d, kAudioObjectPropertyName)
          + (d == audio.defaultInput ? " (system default)" : ""), #selector(choose), uid,
        defaults.string(forKey: "device") == uid)
    }
    m.addItem(.separator())
    row(
      m, "Allow input volume fallback", #selector(fallback), nil, defaults.bool(forKey: "fallback"))
    row(m, shortcutStatusLabel)
    if let shortcutFailure { row(m, "Registration failed (OSStatus \(shortcutFailure))") }
    row(m, "Set global shortcut…", #selector(shortcut))
    if !defaults.bool(forKey: "shortcutDisabled") {
      row(m, "Disable global shortcut", #selector(disableShortcut))
    }
    row(
      m, "Start muted / mute newly selected inputs", #selector(startMuted), nil,
      defaults.bool(forKey: "startMuted"))
    row(
      m, "Notify when an app uses a muted input", #selector(notificationSetting), nil,
      defaults.bool(forKey: "notifyMuted"))
    row(m, "Launch at login", #selector(login), nil, SMAppService.mainApp.status == .enabled)
    if SMAppService.mainApp.status == .requiresApproval {
      row(m, "Login item needs approval in System Settings")
    }
    row(m, "About / limitations…", #selector(about))
    row(m, "Quit (keeps current input state)", #selector(quit))
    item.menu = m
    item.button?.performClick(nil)
    item.menu = nil
  }
  @objc func choose(_ sender: NSMenuItem) {
    let uid = sender.representedObject as! String
    if uid.isEmpty {
      defaults.removeObject(forKey: "device")
    } else {
      defaults.set(uid, forKey: "device")
    }
    tick()
  }
  @objc func fallback() {
    defaults.set(!defaults.bool(forKey: "fallback"), forKey: "fallback")
    if defaults.bool(forKey: "fallback"), defaults.bool(forKey: "startMuted") {
      lastDevice = nil
      tick()
    }
  }
  @objc func about() {
    alert(
      "Left-click toggles the selected input. Right-click opens this menu. A plain microphone means unmuted; a slash means muted. Muted-input reminders use CoreAudio activity on macOS 14.2+. macOS’s own privacy indicator cannot be extended by this app. Start muted applies when Zip It launches or its selected device changes; it is not enforced before the app starts or against changes by other apps. Notifications require macOS permission and may be suppressed by Focus. This app never records audio or uses the network. Mute affects this device only: choose the same input in WhatsApp/Meet. With Start muted enabled, selecting a new input also attempts to mute it. Quitting preserves mute/volume. No absolute hardware privacy guarantee."
    )
  }
  @objc func login() {
    if SMAppService.mainApp.status == .requiresApproval {
      SMAppService.openSystemSettingsLoginItems()
      return
    }
    do {
      if SMAppService.mainApp.status == .enabled {
        try SMAppService.mainApp.unregister()
      } else {
        try SMAppService.mainApp.register()
      }
      if SMAppService.mainApp.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      }
    } catch { alert(error.localizedDescription) }
  }
  @objc func quit() { NSApp.terminate(nil) }
  var shortcutDisplay: String {
    let key = defaults.object(forKey: "key") as? UInt32 ?? UInt32(kVK_ANSI_M)
    let mods = defaults.object(forKey: "mods") as? UInt32 ?? UInt32(optionKey)
    return shortcutModifiers(mods) + shortcutKeyName(key)
  }
  var shortcutStatusLabel: String {
    if defaults.bool(forKey: "shortcutDisabled") { return "Global shortcut: Off" }
    let display = shortcutDisplay
    return hotKey == nil ? "Global shortcut unavailable: \(display)" : "Global shortcut: \(display)"
  }
  func shortcutModifiers(_ modifiers: UInt32) -> String {
    var value = ""
    if modifiers & UInt32(controlKey) != 0 { value += "⌃" }
    if modifiers & UInt32(optionKey) != 0 { value += "⌥" }
    if modifiers & UInt32(shiftKey) != 0 { value += "⇧" }
    if modifiers & UInt32(cmdKey) != 0 { value += "⌘" }
    return value
  }
  func shortcutKeyName(_ key: UInt32) -> String {
    let names: [Int: String] = [
      Int(kVK_ANSI_A): "A", Int(kVK_ANSI_B): "B", Int(kVK_ANSI_C): "C", Int(kVK_ANSI_D): "D",
      Int(kVK_ANSI_E): "E", Int(kVK_ANSI_F): "F", Int(kVK_ANSI_G): "G", Int(kVK_ANSI_H): "H",
      Int(kVK_ANSI_I): "I", Int(kVK_ANSI_J): "J", Int(kVK_ANSI_K): "K", Int(kVK_ANSI_L): "L",
      Int(kVK_ANSI_M): "M", Int(kVK_ANSI_N): "N", Int(kVK_ANSI_O): "O", Int(kVK_ANSI_P): "P",
      Int(kVK_ANSI_Q): "Q", Int(kVK_ANSI_R): "R", Int(kVK_ANSI_S): "S", Int(kVK_ANSI_T): "T",
      Int(kVK_ANSI_U): "U", Int(kVK_ANSI_V): "V", Int(kVK_ANSI_W): "W", Int(kVK_ANSI_X): "X",
      Int(kVK_ANSI_Y): "Y", Int(kVK_ANSI_Z): "Z", Int(kVK_ANSI_0): "0", Int(kVK_ANSI_1): "1",
      Int(kVK_ANSI_2): "2", Int(kVK_ANSI_3): "3", Int(kVK_ANSI_4): "4", Int(kVK_ANSI_5): "5",
      Int(kVK_ANSI_6): "6", Int(kVK_ANSI_7): "7", Int(kVK_ANSI_8): "8", Int(kVK_ANSI_9): "9",
      Int(kVK_F1): "F1", Int(kVK_F2): "F2", Int(kVK_F3): "F3", Int(kVK_F4): "F4",
      Int(kVK_F5): "F5", Int(kVK_F6): "F6", Int(kVK_F7): "F7", Int(kVK_F8): "F8",
      Int(kVK_F9): "F9", Int(kVK_F10): "F10", Int(kVK_F11): "F11", Int(kVK_F12): "F12",
      Int(kVK_Space): "Space", Int(kVK_Return): "Return", Int(kVK_Tab): "Tab",
      Int(kVK_Escape): "Esc", Int(kVK_Delete): "Delete", Int(kVK_ForwardDelete): "Forward Delete",
      Int(kVK_LeftArrow): "←", Int(kVK_RightArrow): "→", Int(kVK_UpArrow): "↑",
      Int(kVK_DownArrow): "↓",
    ]
    return names[Int(key)] ?? "Key \(key)"
  }
  func registerShortcut() {
    if let hotKey {
      UnregisterEventHotKey(hotKey)
      self.hotKey = nil
    }
    shortcutFailure = nil
    guard !defaults.bool(forKey: "shortcutDisabled") else { return }
    let key = defaults.object(forKey: "key") as? UInt32 ?? UInt32(kVK_ANSI_M)
    let mods = defaults.object(forKey: "mods") as? UInt32 ?? UInt32(optionKey)
    let status = RegisterEventHotKey(
      key, mods, EventHotKeyID(signature: 0x4D49_4342, id: 1), GetApplicationEventTarget(), 0,
      &hotKey)
    if status != noErr {
      hotKey = nil
      shortcutFailure = status
      alert(
        "Shortcut could not be registered (\(status)). Choose another combination; it may be reserved."
      )
    }
  }
  @objc func disableShortcut() {
    defaults.set(true, forKey: "shortcutDisabled")
    registerShortcut()
    refresh()
  }
  @objc func shortcut() {
    if let hotKey {
      UnregisterEventHotKey(hotKey)
      self.hotKey = nil
    }
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Press your shortcut"
    a.informativeText =
      "Default: Option+M. Press a key with Control, Option, Command or Shift. Escape cancels."
    a.addButton(withTitle: "Cancel")
    let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
      if e.keyCode == 53 {
        NSApp.abortModal()
        return nil
      }
      var mods: UInt32 = 0
      let f = e.modifierFlags
      if f.contains(.command) { mods |= UInt32(cmdKey) }
      if f.contains(.option) { mods |= UInt32(optionKey) }
      if f.contains(.control) { mods |= UInt32(controlKey) }
      if f.contains(.shift) { mods |= UInt32(shiftKey) }
      guard mods != 0 || e.keyCode == UInt16(kVK_F5) else { return nil }
      self.defaults.set(UInt32(e.keyCode), forKey: "key")
      self.defaults.set(mods, forKey: "mods")
      self.defaults.set(false, forKey: "shortcutDisabled")
      NSApp.abortModal()
      return nil
    }
    a.runModal()
    if let monitor { NSEvent.removeMonitor(monitor) }
    registerShortcut()
    refresh()
  }
}
