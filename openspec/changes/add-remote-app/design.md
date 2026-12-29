# Design

## Context

See `proposal.md` for motivation. Facts that shape the approach:

- The wire format is the same on both transports, including the message type byte.
- Godot has a TCP server but no Bluetooth or service announcement. On Android, a Bluetooth peripheral needs a subclass of the abstract `BluetoothGattServerCallback`. Godot 4.7's Java bridge can only implement interfaces, so a native plugin is unavoidable.
- `~/cyckling-project` already has a working setup for this machine: Gradle project, AAR, export plugin, and a Nix shell with a patched `aapt2`. Its plugin is a Bluetooth *central*, so the build setup is reusable and the Bluetooth code is not.
- Godot's editor settings already point at the Android SDK and JDK links in `~/cyckling-project/build`.

## Goals / Non-Goals

**Goals:** the least code that serves both transports; protocol and network parts testable on a computer without a phone.

**Non-Goals:** sharing code with Roulibrr or copying code from BikeControl; protocol certification.

## Decisions

### Layout

| File | Role |
|---|---|
| `obc.gd` | button table, message encoding, incoming message parser; no I/O |
| `link.gd` | clients on both transports, TCP server, plugin calls |
| `main.gd`, `main.tscn` | the one screen |
| `android-plugin/` | Kotlin plugin, built to an AAR in `addons/obc_remote_android/` |
| `tests/` | headless Godot tests |

### GDScript does the work, Kotlin only what Godot cannot
Kotlin holds the GATT server, Bluetooth advertising and `NsdManager` registration. TCP, parsing and layout are GDScript, so they run on the desktop. A Kotlin-only app would be smaller to ship, but the request is for Godot. Writing an mDNS responder in GDScript was rejected: Android already has one.

### Events are polled
Android calls back on other threads. The plugin queues events and `link.gd` drains them each frame, the pattern already proven in Roulibrr.

### Both transports always on
No transport or app picker. The rider only acts in the indoor app. The cost is a little battery.

### One stream parser per client
TCP chunks and Bluetooth writes (plain or prepared) are appended to the same bounded buffer. The parser consumes haptic commands (4 bytes) and App Information (length-prefixed), and clears the buffer on an unknown type. The buffer is dropped on disconnect.

### Bluetooth notifications are queued per client
Android allows one notification in flight per device. Sending the next before `onNotificationSent` can lose a release and leave a button stuck, so each client has a queue.

### Bluetooth advertisement
The service UUID goes in the advertisement and the phone's Bluetooth name in the scan response. If the name is too long, advertising restarts without it. We do not rename the phone's adapter, as that would change a system-wide setting. Some apps may therefore list the phone's name instead of "OBC Remote"; the status text shows both names.

### Port and identity
Preferred port 36867, the one BikeControl uses, else any free port. `id` and the serial number are a random value made on first start and stored in `user://`, so no hardware identifier is sent.

### No device status message
`MDNS.md` suggests a periodic status message. Button messages have no length field, so one arriving right behind another can be misread. BikeControl does not send it from its network controller either.

### Button sizes
36 on/off ids: two large shift buttons and up to 34 in a four-column grid. About nine rows fit a normal phone in portrait at 48 dp or more. With fewer supported buttons, they grow.

### Names and licence
Display name "OBC Remote", package `io.github.florianvazelle.obcremote`, Apache-2.0 like `openbikecontrol-device`. The package name is hard to change after a store release, but nothing is published here.

## Risks / Trade-offs

- [Some phones cannot act as a Bluetooth peripheral] → reported on screen; the network still works.
- [Guest or filtered Wi-Fi blocks discovery] → README says both devices need the same normal network.
- [Anyone on the network can connect and see presses; the protocol has no authentication] → incoming data can only change which buttons are shown; input size and client count are limited.
- [Newer Android versions restrict local network access for apps that target them] → target SDK 36 for now; check before raising it.
- [Godot buttons follow one finger] → one button at a time in this version.
- [Clearing on an unknown type may drop a valid message behind garbage] → the app then counts as supporting every button, so nothing stops working.
- [Bluetooth and real indoor apps cannot be tested on the computer] → separate phone tasks, left open until done on a device.
