# Changelog

## 2.0 — Decorative waveform (build 29)

- Removed microphone audio capture, the live level meter, and the microphone permission request.
- Replaced the dense, nearly uniform bars with a sparse, varied waveform that glides while CoreAudio reports input activity.
- Added more space around the bars; the wave stops as soon as CoreAudio no longer reports an active input client.
- Reorganized the right-click menu into Input Device, Keyboard Shortcut, and Options submenus; build details now live under About.
- Keep CoreAudio polling and waveform animation timers active while the menu is open.
- Add the standard macOS bundle metadata used for app discovery and launch.
- Kept the waveform decorative; it does not follow voice level.
- Removed obsolete AVFoundation and AudioToolbox framework links and updated the help and hardware checklist.
- Show version and build under About.
- Keep the previous native mute, device selection, shortcut and login behavior.

## 1.10 — Smoothed waveform

- Replace the short repeating waveform loop with eased pseudo-random bar motion.
- Keep the animation active only while the selected unmuted input is in use; do not sample audio.

## 1.9 — Animated in-use waveform

- Replace the active mic glyph with a compact waveform inside the capsule.
- Animate decorative bars only while the selected unmuted input is in use.
- Generate animation locally without sampling audio or requesting microphone permission.

## 1.8 — Active mic waves

- Move the activity cue beside and around the mic instead of to its right.
- Invert the green capsule colors while an unmuted input is active.
- Keep the cue binary and permission-free; do not capture audio samples.

## 1.7 — Passive input indicator

- Keep the current microphone state unchanged at app launch and input-device changes.
- Show a signal meter when macOS reports that the selected input is in use.
- Move periodic CoreAudio status and activity polling off the main UI thread.

## 1.6 — Integrated shortcut switch

- Keep the mic and shortcut inside one continuous capsule.
- Use one dark outer track with the colored microphone capsule on the left and the shortcut recessed in the open right side.

## 1.5 — Shortcut pill

- Changed the default global shortcut to Option+M.
- Added a recessed shortcut tab beside the microphone pill while the hotkey is active.

## 1.4 — Shortcut clarity

- Changed the default global shortcut to Option+Shift+M.
- Show the configured shortcut and registration failure in the right-click menu.
- Keep the per-user shortcut disabled when the user explicitly turns it off.

## 1.3 — Zip It

- Renamed the app to Zip It and preserved its original settings identity.
- Organized the native source into audio, app, icon and entry-point files.
- Added a clean source repository layout and installation/testing documentation.

## 1.2 — App artwork

- Added a native muted-microphone app icon in standard and Retina sizes.

## 1.1 — Menu-bar controls

- Added soft red/green backgrounds, a larger capsule and filled native symbols.
- Removed ON/OFF text and the app-usage list.
- Added startup muting, muted-input reminders, configurable shortcut and login support.
