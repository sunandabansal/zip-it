# Zip It

A small, local-only microphone switch for the macOS menu bar.

<img src="Assets/ZipIt.png" alt="Zip It: a muted microphone on a soft red tile" width="128">

Click to mute. Click again to unmute. A soft red capsule and slashed microphone mean muted; a subtle green capsule means unmuted. While another app is using the selected, unmuted input, a decorative wave glides across the capsule. It is not driven by voice level: Zip It does not capture audio or request microphone permission. It never changes the input mute or volume when it launches or when the selected device changes.

## Features

- Native CoreAudio input mute, with an explicit opt-in input-volume fallback when hardware lacks native mute.
- Starts at login without changing the microphone's current mute or volume state.
- Shows selected-input activity when macOS provides input-activity data, and animates a decorative wave while the selected unmuted input is in use.
- Does not open an audio stream, inspect microphone samples, or request microphone permission.
- Follows the default input, or targets a named device.
- Local notifications offer **Turn microphone on** or **Keep muted** when an app starts input on the muted device.
- Configurable global shortcut, initially **Option+M**, shown in a subtle recessed style inside the continuous dark track to the right of the colored microphone capsule.
- Launch at login using Apple's ServiceManagement API.
- No network requests, account, analytics, captured audio, third-party packages, or audio drivers.

## Requirements

Apple Silicon Mac, macOS 13 or later, and Apple's Command Line Tools. Input-activity detection and muted-input reminders require macOS 14.2 or later. Driver support determines whether a device offers usable native mute or volume controls.

## Install

Double-click **Install Zip It.command**, or run:

```sh
mkdir -p "$HOME/Applications"
./build.sh "$HOME/Applications/Zip It.app"
open "$HOME/Applications/Zip It.app"
```

Quit a running copy before updating. Allow notifications if you want muted-input reminders. Approve the login item in System Settings if macOS requests it.

`./build.sh` alone builds `build/Zip It.app`. The build compiles locally and ad-hoc signs the app. It does not require a paid developer account or an external unsigned binary. It is not Developer ID signed or notarized. Do not disable Gatekeeper to run an unknown downloaded app. If the source folder is managed by a file provider, build into the local Applications folder; a file provider can attach Finder metadata that interferes with strict signature checks.

## Use

- **Left-click:** toggle the selected input.
- **Right-click:** a compact menu with separate **Input device**, **Keyboard shortcut**, and **Options** submenus, plus About and Quit. Version and build details are under About.
- **Command-drag:** move the icon along the menu bar. The placement is saved by macOS.
- **Amber triangle:** input mute status is unavailable; right-click for details.

Select the same microphone inside Meet, Discord, WhatsApp, or your other call app. The app's own mute button may continue to show unmuted while Zip It suppresses the selected device. Other microphones are unaffected. Apple's microphone privacy indicator remains separate.

The default shortcut is **Option+M**. The right-click menu shows the current combination and whether macOS registered it. A registration failure includes its status code; choose another combination if needed. Bare F5 can still be configured, but Fn/F-key mappings and system keyboard shortcuts can take precedence. Zip It does not change them or require global keyboard monitoring.

## Startup and reminders

When enabled, macOS launches Zip It at login. Zip It reads the current input state but never changes mute or input volume at launch or after an input-device change. Use the icon or Option+M to mute and unmute.

A new input stream on the muted selected device can trigger a local notification. Opening an app without input activity does not. Nothing automatically unmutes: choose the notification's explicit **Turn microphone on** action, click the icon, or use the shortcut. Dismissing the banner keeps the input muted. An old notification cannot unmute a different selected device.

Notifications require permission and may be suppressed by Focus. Browser helpers, virtual devices and driver restrictions can make input attribution incomplete. Zip It does not show an app-usage list in its menu.

## Volume fallback

If the input lacks a writable native mute control, clicking the icon reports a failure unless you explicitly allow the volume fallback. The fallback saves the previous input levels locally and sets them to zero, then restores them when you unmute. If an input was already at zero without saved levels, Zip It asks you to set a level in Sound settings instead of inventing one.

Gain zero is not a physical disconnection. Multi-channel changes are sequential and may partly succeed before an error. Hardware and drivers differ, and neither mode is an absolute hardware privacy guarantee. Quitting keeps the device's current mute/volume state.

## Source

| File | Purpose |
| --- | --- |
| `Sources/Audio.swift` | Device discovery, CoreAudio controls and input activity |
| `Sources/App.swift` | Menu, startup policy, hotkey, notifications and login |
| `Sources/StatusIcon.swift` | Colored capsule and decorative animated wave |
| `Sources/main.swift` | App entry point and read-only diagnostics |
| `Assets/` | App artwork, ICNS resource and source renderer |
| `build.sh` | Compile, bundle and locally sign |
| `docs/TESTING.md` | Checks performed and hardware test checklist |

To inspect driver capabilities without changing settings:

```sh
"$HOME/Applications/Zip It.app/Contents/MacOS/ZipIt" --diagnose
```

To regenerate the app icon:

```sh
swift -module-cache-path build/ModuleCache Assets/GenerateIcon.swift Assets/ZipIt.iconset
python3 Assets/PackageIcon.py
```

The tracked icon resource is ready to use; regeneration is optional. Build outputs, compiler caches, regenerated icon intermediates and local configuration are excluded from Git.

## Existing installations

Zip It was originally named MicBar. The original bundle identifier and menu-bar autosave key are intentionally retained so existing device choices, shortcut, saved fallback levels, notification permission and icon position can survive the rename. The first Zip It launch refreshes the login registration; macOS may request approval again. The installer does not delete an old installation automatically.

Apple API references: [native input mute](https://developer.apple.com/documentation/coreaudio/kaudiodevicepropertymute), [input-process activity](https://developer.apple.com/documentation/coreaudio/kaudioprocesspropertyisrunninginput), [launch at login](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp).
