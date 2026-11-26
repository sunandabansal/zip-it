# Verification and hardware checks

## What has been checked

- The original implementation compiled and was installed on an Apple Silicon Mac. A read-only CoreAudio report confirmed that its default microphone exposed writable native mute and that native mute was enabled after startup.
- The menu-bar artwork and app artwork were rendered and visually checked. Native menu-bar movement and Finder icon-cache refresh were not independently inspected through automation.
- The user reported testing the app and approved its appearance. This is not a claim that every call, notification, shortcut or login scenario passed.
- The Zip It rename preserves the original bundle identifier, preference keys and menu-bar autosave identifier. Source was separated into audio, app, icon and entry-point files.

The renamed app was compiled, installed and confirmed running. Its installed signature passed strict verification. A read-only driver check reported native mute enabled and launch at login enabled. Existing device, shortcut, fallback, startup-policy and notification-preference values were compared before/after and were unchanged. Actual logout/login and remote call-silence tests have not been repeated for the rename. No personal hardware names, local home-directory paths, compiler caches or conversation transcripts belong in this repository.

## Hardware checklist

1. Launch Zip It while the selected input is unmuted, then while it is muted. Confirm launch preserves each state. When an app uses the unmuted input, check for the dark green capsule and animated waveform (macOS 14.2+). No microphone sample capture or microphone permission is used.
2. Click once: confirm green and audible input. Click again: confirm red and silence. Verify no ON/OFF text or app list appears.
3. With the same input selected, test Meet, Discord and WhatsApp separately with their own mute buttons off. Ask a remote listener to confirm actual silence and restoration.
4. While muted, start input in a call app. Allow notifications and disable Focus for this test. Confirm the banner; Keep muted/dismiss must not unmute. Turn microphone on must unmute only the same selected device.
5. Change devices before acting on an old notification. It must not unmute a different input. Test denied notification permission and Focus: muting must still work.
6. Follow the default input and change it. Confirm selecting a new input does not change its mute or volume state. Check disconnect/reconnect, a named selection and Bluetooth route changes. Unsupported controls must produce a warning only when the user tries to toggle.
7. Test the global shortcut with another app frontmost. Test Escape during shortcut recording and an unavailable/reserved combination.
8. Opt into volume fallback on appropriate hardware. Confirm zero input gain and restoration of the original level, including after relaunch. Test a device with neither mute nor volume controls if available.
9. Approve launch at login, log out/in, and confirm Zip It appears without changing the selected input state. Test turning the login item off.
10. Command-drag the icon to a new position, quit/reopen, and check its saved position. Inspect the app icon in Applications.
11. When upgrading from MicBar, check device choice, shortcut, fallback restoration data, notification permission and menu-bar position. Avoid running both versions at once.

Do not infer hardware privacy from an icon alone. Driver behavior and actual audio suppression need testing on each intended device.

## Passive indicator update

- Version 1.7 removes automatic muting on app launch and selected-device changes. It keeps the existing microphone state and still supports manual mute/unmute.
- Periodic mute-state and input-activity reads run on a serial background queue. The menu-bar image and accessibility label update on the main thread.
- The signal meter uses CoreAudio process activity available on macOS 14.2+. Older systems show activity as unknown. Hardware, driver, notification and login behavior for this revision have not been retested on the user's Mac.

## Active mic waves update

- Version 1.8 moves the binary activity cue to waves around the microphone and uses an inverted green capsule while unmuted input is active.
- The waves are driven by process-level input activity, not voice amplitude. Zip It does not open an input stream, inspect audio samples, or request microphone permission.
- The new icon has been compiled into the installed bundle. Its live menu-bar appearance has not been checked on the user's Mac.

## Animated waveform update

- Version 1.9 replaces the mic-with-waves glyph with nine rounded bars cycling through varied heights about seven times per second while the selected unmuted input is active.
- The animation follows only CoreAudio's in-use status; it does not track voice volume, capture audio, or request microphone permission.
- The source has been compiled into the installed bundle. Live motion and menu-bar fit have not been visually verified on the user's Mac.

## Smoothed waveform update

- Version 1.10 chooses new pseudo-random target heights every six animation frames and eases each of nine bars toward its target at 60 ms intervals.
- The motion remains a decorative in-use cue. It does not measure speech or access microphone samples.

## Shortcut update

- Replaced the function-key default with Option+M to avoid depending on F-key/Fn mappings. The menu displays the configured key and reports CoreGraphics registration errors. A real keypress in another app has not been verified.

## Shortcut tab

- The shortcut is subtly engraved in the open right side of a dark track. The colored mic capsule is the thumb at left. The outer top and bottom edges form one continuous switch shape. The shorthand uses the current shortcut modifiers and key. The tab is omitted when the shortcut is disabled or failed to register. Visual preview rendering succeeded; live menu-bar layout and Option+M key delivery have not yet been exercised.
