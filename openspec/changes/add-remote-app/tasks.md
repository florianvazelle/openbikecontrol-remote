# Tasks

## 1. Project setup

- [x] 1.1 Add the Godot 4.7 project (portrait, screen kept on), `.gitignore`, Apache-2.0 licence and a `flake.nix` based on `cyckling-project`'s; verify `godot --headless --import` and `nix develop` succeed

## 2. Protocol

- [x] 2.1 Add `obc.gd` with the 36-button table, button state encoding and the bounded incoming parser, with `tests/test_obc.gd`; verify the headless test passes for the protocol's example messages, split and joined messages, an empty button list, haptic commands, unknown types and oversized input

## 3. Network connection

- [x] 3.1 Add the TCP side of `link.gd` (preferred port with fallback, several clients, supported-button union, disconnects) with `tests/test_link.gd`; verify the headless test covers two clients, one leaving, and a taken port

## 4. Button screen

- [x] 4.1 Build the screen: status, Retry, shift buttons and grid; verify with desktop screenshots at a phone size, with all buttons and with a short list, that nothing is cut off
- [x] 4.2 Send press and release, and release on hide and on leaving the foreground; verify with a headless test of the bytes received for a hold, three fast taps, a hidden held button and a pause
- [x] 4.3 Run the protocol repository's Python TCP example app against the desktop build; verify it decodes presses and that its App Information changes the grid

## 5. Android plugin

- [x] 5.1 Add the Kotlin plugin project and export plugin with network service registration (all TXT fields); verify the AAR builds
- [x] 5.2 Add the Bluetooth services, advertising with name fallback, reads, writes, subscriptions and the per-client notification queue; verify the AAR builds and lint reports no missing permission or API-level error
- [x] 5.3 Connect the plugin to `link.gd`, with permission request, failure reasons and Retry; verify the existing headless tests pass with a fake plugin feeding split writes and disconnects
- [x] 5.4 Add the Android export preset; verify a debug APK is produced and its manifest holds only the planned permissions
- [x] 5.5 Write the README: what it does, supported and unsupported apps, build, install and connect steps; verify its build commands run as written

## 6. Checks on a phone

- [ ] 6.1 Install the APK; verify the screen, permission request, refused permission, Bluetooth off then Retry, and long idle behave as specified
- [ ] 6.2 Verify the network service is found from a computer with `avahi-browse -rt _openbikecontrol._tcp` and that the Python example app receives presses
- [ ] 6.3 Verify over Bluetooth with Roulibrr or the Python Bluetooth example: found, connected, press, hold, fast taps, reconnect
- [ ] 6.4 Verify with one real third-party indoor app and record the result in the README
