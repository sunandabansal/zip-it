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
  var inputInUse: Bool?
  var inputWaveActive = false
  var lastExternalActivityAt: TimeInterval?
  var displayedMuteState: Bool?
  var displayedMode = "Checking input status…"
  var displayedDeviceName = "Input unavailable"
  let activityQueue = DispatchQueue(label: "local.sunanda.ZipIt.audio-status")
  var activityScanInFlight = false
  var loginFailure: String?
  var notificationStatus = "Notifications: checking permission…"
  let notifications = UNUserNotificationCenter.current()
  var item: NSStatusItem!
  var timer: Timer?
  var waveformAnimationTimer: Timer?
  var hotKey: EventHotKeyRef?
  var shortcutFailure: OSStatus?
  var handler: EventHandlerRef?
  var selected: AudioDeviceID {
    resolveSelectedInput(uid: defaults.string(forKey: "device"))
  }
  func resolveSelectedInput(uid: String?) -> AudioDeviceID {
    return uid == nil
      ? audio.defaultInput
      : audio.devices().first { audio.string($0, kAudioDevicePropertyDeviceUID) == uid } ?? 0
  }
  var saved: [String: [String: Float]] {
    get { defaults.dictionary(forKey: "restore") as? [String: [String: Float]] ?? [:] }
    set { defaults.set(newValue, forKey: "restore") }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    defaults.register(defaults: ["notifyMuted": true])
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
    let statusTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(statusTimer, forMode: .common)
    timer = statusTimer
  }
  func state() -> (Bool?, String) {
    let d = selected
    return state(for: d)
  }
  func state(for d: AudioDeviceID) -> (Bool?, String) {
    guard d != 0 else { return (nil, "Input unavailable") }
    let c = audio.controls(d, kAudioDevicePropertyMute)
    if !c.isEmpty { return (audio.muted(d, c), "Native input mute") }
    let v = audio.volumes(d, audio.controls(d, kAudioDevicePropertyVolumeScalar))
    return (
      v.map { $0.allSatisfy { $0 == 0 } }, v == nil ? "Mute unsupported" : "Input volume fallback"
    )
  }
  func refresh() {
    renderStatusIcon()
    let activityLabel = inputInUse == true ? "in use" : inputInUse == false ? "idle" : "unknown"
    let label = displayedMuteState == true ? "Microphone muted" : "Microphone unmuted"
    item.button?.toolTip =
      "\(label) · input \(activityLabel) · \(displayedDeviceName) — \(displayedMode). Click to toggle; right-click for settings."
    updateWaveformAnimationTimer()
  }
  func renderStatusIcon() {
    let muted = displayedMuteState
    let activityLabel = inputInUse == true ? "in use" : inputInUse == false ? "idle" : "unknown"
    let symbol =
      muted == true ? "mic.slash.fill" : muted == false ? "mic.fill" : "exclamationmark.triangle"
    let label =
      muted == true
      ? "Microphone muted · input \(activityLabel)"
      : muted == false
        ? "Microphone unmuted · input \(activityLabel)" : "Microphone status unavailable"
    item.button?.image = Self.statusImage(
      muted: muted, warning: false, symbol: symbol, label: label,
      shortcut: hotKey == nil ? nil : shortcutDisplay, activity: inputWaveActive)
    item.button?.title = ""
    item.button?.setAccessibilityLabel(label)
  }
  func updateWaveformAnimationTimer() {
    let shouldAnimate = displayedMuteState == false && inputWaveActive
    if shouldAnimate, waveformAnimationTimer == nil {
      let animationTimer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
        self?.renderStatusIcon()
      }
      RunLoop.main.add(animationTimer, forMode: .common)
      waveformAnimationTimer = animationTimer
    } else if !shouldAnimate {
      waveformAnimationTimer?.invalidate()
      waveformAnimationTimer = nil
    }
  }
  func tick() {
    guard !activityScanInFlight else { return }
    activityScanInFlight = true
    let selectionUID = defaults.string(forKey: "device")
    activityQueue.async { [weak self] in
      guard let self else { return }
      let device = self.resolveSelectedInput(uid: selectionUID)
      let (muted, mode) = self.state(for: device)
      let name =
        device == 0 ? "Input unavailable" : self.audio.string(device, kAudioObjectPropertyName)
      let activity = self.audio.inputActivity()
      DispatchQueue.main.async {
        self.activityScanInFlight = false
        guard self.defaults.string(forKey: "device") == selectionUID else {
          self.tick()
          return
        }
        if self.lastDevice != device {
          self.lastDevice = device
          self.activeClients = []
          self.lastExternalActivityAt = nil
          self.inputInUse = nil
          self.inputWaveActive = false
        }
        self.displayedMuteState = muted
        self.displayedMode = mode
        self.displayedDeviceName = name
        self.updateActivity(activity, device: device)
      }
    }
  }
  func updateActivity(_ activity: InputActivity, device: AudioDeviceID) {
    let relevant = activity.clients.filter {
      $0.pid != ProcessInfo.processInfo.processIdentifier && $0.devices?.contains(device) == true
    }
    let newlyActive = relevant.filter { !activeClients.contains($0.pid) }
    // Stop the decorative animation as soon as CoreAudio stops reporting an input client.
    inputWaveActive = !relevant.isEmpty
    // Keep the previous set through incomplete snapshots to avoid repeated prompts.
    let current = Set(relevant.map { $0.pid })
    activeClients = activity.complete ? current : activeClients.union(current)
    let now = ProcessInfo.processInfo.systemUptime
    if !relevant.isEmpty {
      lastExternalActivityAt = now
      inputInUse = true
    } else if let lastExternalActivityAt, now - lastExternalActivityAt < 5.0 {
      // Debounce intermittent CoreAudio process snapshots so the icon and meter do not flap.
      inputInUse = true
    } else if activity.complete {
      self.lastExternalActivityAt = nil
      inputInUse = false
    } else {
      inputInUse = nil
    }
    refresh()
    if defaults.bool(forKey: "notifyMuted"), displayedMuteState == true, !newlyActive.isEmpty {
      let names = Array(Set(newlyActive.map { $0.name })).sorted().joined(separator: ", ")
      sendNotice(
        title: "Your microphone is muted",
        body:
          "\(names) started using this input. Turn on \(audio.string(device,kAudioObjectPropertyName))?",
        device: device)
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
    var resultingMuted: Bool?
    do {
      if !c.isEmpty {
        guard let old = audio.muted(d, c) else {
          throw AudioFailure(message: "Cannot read native mute state.")
        }
        for control in c { try audio.write(d, control, UInt32(old ? 0 : 1)) }
        guard audio.muted(d, c) == !old else {
          throw AudioFailure(message: "The device did not retain the requested mute state.")
        }
        resultingMuted = !old
        displayedMode = "Native input mute"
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
        resultingMuted = !values.allSatisfy({ $0 == 0 })
        displayedMode = "Input volume fallback"
      }
    } catch {
      tick()
      alert(
        "\(error.localizedDescription) Some channels may have changed; check Sound settings before continuing."
      )
    }
    if let resultingMuted { displayedMuteState = resultingMuted }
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
    m.addItem(.separator())
    row(m, "Toggle microphone", #selector(toggle))
    m.addItem(.separator())

    let deviceName = selected == 0 ? "Unavailable" : audio.string(selected, kAudioObjectPropertyName)
    let deviceItem = NSMenuItem(title: "Input device · \(deviceName)", action: nil, keyEquivalent: "")
    let deviceMenu = NSMenu()
    row(
      deviceMenu, "Follow system default input", #selector(choose), "",
      defaults.string(forKey: "device") == nil)
    for d in audio.devices() {
      let uid = audio.string(d, kAudioDevicePropertyDeviceUID)
      row(
        deviceMenu,
        audio.string(d, kAudioObjectPropertyName)
          + (d == audio.defaultInput ? " (system default)" : ""), #selector(choose), uid,
        defaults.string(forKey: "device") == uid)
    }
    deviceItem.submenu = deviceMenu
    m.addItem(deviceItem)

    let shortcutTitle = defaults.bool(forKey: "shortcutDisabled")
      ? "Keyboard shortcut" : "Keyboard shortcut · \(shortcutDisplay)"
    let shortcutItem = NSMenuItem(title: shortcutTitle, action: nil, keyEquivalent: "")
    let shortcutMenu = NSMenu()
    row(shortcutMenu, shortcutStatusLabel)
    if let shortcutFailure {
      row(shortcutMenu, "Registration failed (OSStatus \(shortcutFailure))")
    }
    row(shortcutMenu, "Set shortcut…", #selector(shortcut))
    if !defaults.bool(forKey: "shortcutDisabled") {
      row(shortcutMenu, "Disable shortcut", #selector(disableShortcut))
    }
    shortcutItem.submenu = shortcutMenu
    m.addItem(shortcutItem)

    let optionsItem = NSMenuItem(title: "Options", action: nil, keyEquivalent: "")
    let optionsMenu = NSMenu()
    row(
      optionsMenu, "Allow input volume fallback", #selector(fallback), nil,
      defaults.bool(forKey: "fallback"))
    row(
      optionsMenu, "Notify when an app uses a muted input", #selector(notificationSetting), nil,
      defaults.bool(forKey: "notifyMuted"))
    row(
      optionsMenu, "Launch at login", #selector(login), nil,
      SMAppService.mainApp.status == .enabled)
    if SMAppService.mainApp.status == .requiresApproval {
      row(optionsMenu, "Login item needs approval in System Settings")
    }
    if let loginFailure { row(optionsMenu, loginFailure) }
    optionsItem.submenu = optionsMenu
    m.addItem(optionsItem)
    m.addItem(.separator())
    row(m, "About / limitations…", #selector(about))
    row(m, "Quit Zip It", #selector(quit))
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
    tick()
  }
  @objc func about() {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
    alert(
      "Zip It \(version) · build \(build)\n\nLeft-click toggles the selected input. A plain microphone means unmuted; a slash means muted. While another app uses the selected input, a decorative wave glides across the capsule. It is not driven by voice level; Zip It does not capture audio or request microphone permission. Input activity detection uses CoreAudio on macOS 14.2+; older systems show unknown. macOS’s own privacy indicator remains visible. Zip It never changes mute or input volume on launch or when you select another device. Notifications require macOS permission and may be suppressed by Focus. Mute affects this device only: choose the same input in WhatsApp/Meet. Quitting preserves mute/volume. No absolute hardware privacy guarantee."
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
