# OBC Remote

[![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org)
[![Licence: Apache-2.0](https://img.shields.io/badge/licence-Apache--2.0-blue)](LICENSE)

A free Android app that turns your phone into a button remote for indoor cycling apps: shift, steer, pause, skip an interval, change the camera, and so on. There is no account, paywall, advert or online service.

It speaks [OpenBikeControl](https://github.com/OpenBikeControl/openbikecontrol-protocol) version 1, over Bluetooth and over your home network at the same time. The indoor app must run on **another device**, such as a computer, tablet or TV box.

| Waiting for an app | Connected | In French |
|---|---|---|
| <img src="docs/mock/all-buttons.png" width="280" alt="Two large shift buttons above a grid of 34 smaller buttons, each with an icon and a name"> | <img src="docs/mock/connected.png" width="280" alt="Connected to an example app: the shift buttons and nine larger buttons, such as Brake, Pause and Lap"> | <img src="docs/mock/french.png" width="280" alt="The same screen with every button in French"> |

These were made on a computer, with an example app and the Bluetooth status filled in, and the phone drawn around them.

## Which apps work with it?

Apps that support OpenBikeControl controllers. More than 30 [say they do](https://github.com/OpenBikeControl/openbikecontrol-protocol#trainer-apps), including MyWhoosh (over the network), TrainingPeaks Virtual (over Bluetooth only), icTrainer, Biketerra, Auuki and Incyclist. None has been checked with this remote yet.

It does **not** work with:

- Zwift and Rouvy, which do not support OpenBikeControl
- an indoor app on the same phone, or while another app is in front of this one

## Connect

1. Open OBC Remote and allow "Nearby devices", which Android asks for so the app can use Bluetooth.
2. In your indoor app, look for a controller and choose "OBC Remote". Over Bluetooth it may be listed under your phone's own name, which the remote shows at the top.
3. Press buttons. If the indoor app says which buttons it supports, the remote shows only those.

If your app does not find it:

- Bluetooth: turn it on, then tap Retry. Some phones cannot act as a Bluetooth controller; the screen says so.
- Network: both devices must be on the same normal Wi-Fi or wired network. Guest networks often keep devices apart.

You can press one button at a time. Anyone on your network can connect and see your presses, because the protocol has no password; they cannot change anything but which buttons are shown.

## Build and install

You need Linux, [Nix](https://nixos.org/download/) with flakes turned on, [just](https://just.systems), and Godot 4.7.2 with its export templates. The first build downloads the Android SDK and accepts its licence for you.

Tell Godot once where the Android tools are. Run `nix develop -c true`, which creates the two links below, then in Editor Settings > Export > Android set the Android SDK path to this folder's `build/android-sdk` and the Java SDK path to `build/jdk`.

Turn on USB debugging on the phone, plug it in, and run:

```sh
just install
```

`just apk` only builds `build/obc-remote.apk`. Run `just` to see every task.

### Small release APK

```sh
just engine   # once, and after changing engine/: compiles Godot without what this app does not use
just release  # build/obc-remote-release.apk, about 6 MB instead of 60
```

The first `just engine` also downloads the Android NDK and Godot's source. Without `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD` set, the APK is signed with Godot's debug key, which is fine for your own phone but not for a store.

The app may then use only the Godot classes and modules left in by `engine/options.txt` and `engine/classes.gdbuild`. The tests run on the full engine and do not notice a missing one, so try the release APK after using something new. It has no advanced text engine, which Arabic, Hebrew, Hindi and Thai would need. It runs on 64-bit ARM phones only.

## Languages

English, Chinese (Simplified), Dutch, French, German, Italian, Japanese, Korean, Polish, Portuguese, Russian and Spanish. The app follows the phone's language when it starts, and uses English for any other. To add one, copy a file in `i18n/`, translate it and list it under `locale/translations` in `project.godot`. Button names must fit on one line; `just test` checks that.

## Working on the code

| Path | What it holds |
|---|---|
| `obc.gd` | the buttons and the protocol's messages |
| `link.gd` | connected apps, on the network and over Bluetooth |
| `main.gd`, `main.tscn`, `theme.tres` | the screen |
| `engine/` | how the small engine for the release APK is built |
| `i18n/` | translations, one file per language |
| `icons/` | one icon per button, named after it |
| `android-plugin/` | Kotlin: the Bluetooth controller and the network announcement |
| `docs/` | the screenshots above; `just mockups` puts them in the phone, `docs/phone.svg` |
| `tests/` | tests that run without a phone |
| `openspec/` | the plan and the exact behaviour |

`just test` runs the tests. `just run` starts the app on a computer. It accepts network connections there but is not announced, so apps cannot find it by themselves.

## Licence

Apache-2.0, except the button icons in `icons/`. Those are from [Phosphor Icons](https://phosphoricons.com), recoloured white, under the [MIT licence](icons/LICENSE).

This is an independent project, not affiliated with or certified by OpenBikeControl.
