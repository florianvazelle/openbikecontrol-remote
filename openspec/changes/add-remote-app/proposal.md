# Proposal

## Why

BikeControl can control most indoor cycling apps from a phone, but puts that behind a paywall and carries far more than a rider needs who only wants on-screen buttons. The OpenBikeControl protocol is open and more than 30 apps list support for it, so a small free app can do that one job.

## What Changes

- Add a new Godot 4.7 Android app, "OBC Remote", that acts as an OpenBikeControl version 1 controller. The indoor app runs on another device.
- Offer the controller over Bluetooth LE and over the local network (mDNS + TCP) at the same time. Most apps use Bluetooth; MyWhoosh uses the network. There is no app list and no transport setting: the rider picks "OBC Remote" inside their indoor app.
- Show one screen: connection status on top, large Shift Down / Shift Up buttons, and a grid with the other protocol buttons. Once an app says which buttons it supports, only those are shown.
- No paywall, account, trial, ads, analytics or online service.

Not included:

- Zwift and Rouvy. They do not speak OpenBikeControl; BikeControl reaches them by imitating proprietary controllers.
- TrainingPeaks Virtual over the network, which uses a different "DirCon" wrapping. It is reachable over Bluetooth.
- Controlling an indoor app on the same phone, or while this app is in the background.
- Connecting physical controllers, custom layouts, several buttons at once, analog controls (steering angle, direct gear choice), vibration, iOS, and publishing to a store.

## Capabilities

### New Capabilities

- `app-connection`: how indoor apps find, connect to and exchange OpenBikeControl messages with the remote over Bluetooth and the network, and what status the rider sees.
- `remote-buttons`: which buttons are on screen and what pressing and releasing them sends.

### Modified Capabilities

None.

## Impact

- New repository `~/openbikecontrol-app`: Godot project, a small Kotlin Android plugin, tests, a Nix development shell and a README.
- Android permissions: Bluetooth advertise and connect, and network access.
- Dependencies: Godot 4.7.2, and the Android SDK and JDK 17 to build. No third-party runtime library.
- `cyckling-project` and `openbikecontrol-device` are not changed. Roulibrr can serve as the Bluetooth test app.
