import AppKit
import CoreAudio
import ServiceManagement

if CommandLine.arguments.contains("--diagnose") {
  let a = Audio()
  print("Zip It read-only hardware report; no settings changed")
  let loginStatus = SMAppService.mainApp.status
  print(
    "Launch at login: \(loginStatus == .enabled ? "enabled" : loginStatus == .requiresApproval ? "requires approval" : "not enabled")"
  )
  for d in a.devices() {
    let mute = a.controls(d, kAudioDevicePropertyMute)
    let volume = a.controls(d, kAudioDevicePropertyVolumeScalar)
    print(
      "Device: \(a.string(d,kAudioObjectPropertyName)) | default: \(d == a.defaultInput) | channels: \(a.channels(d))"
    )
    print(
      "  Native mute elements: \(mute.map{$0.element}); state: \(String(describing:a.muted(d,mute)))"
    )
    print(
      "  Volume elements: \(volume.map{$0.element}); levels: \(String(describing:a.volumes(d,volume)))"
    )
  }
  let activity = a.inputActivity()
  print("Input activity complete: \(activity.complete)")
  for client in activity.clients {
    print(
      "  Input app: \(client.name) | pid: \(client.pid) | devices: \(String(describing:client.devices))"
    )
  }
  exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = App()
app.delegate = delegate
app.run()
