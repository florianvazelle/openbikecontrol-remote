# OBC Remote tasks. `just` lists them.

default:
    @just --list

# Open the project in the Godot editor
edit:
    godot -e

# Run the app on this computer (network only, not announced)
run:
    godot

# Reimport assets (needed once before tests or exports on a fresh checkout)
import:
    godot --headless --import

# Headless tests
test: import
    godot --headless -s tests/run_tests.gd

# Kotlin plugin: build the AAR into addons/
android-plugin:
    nix develop -c sh -c 'cd android-plugin && ./gradlew --no-daemon assembleRelease'

# Android lint on the Kotlin plugin
lint:
    nix develop -c sh -c 'cd android-plugin && ./gradlew --no-daemon lintRelease'

# Debug APK: build/obc-remote.apk
apk: android-plugin import
    nix develop -c godot --headless --install-android-build-template --export-debug Android build/obc-remote.apk

# Compile the trimmed Godot engine for `release` (once, or after changing engine/)
engine:
    nix develop .#engine -c engine/build.sh

# Smallest APK: build/obc-remote-release.apk
release: android-plugin import
    nix develop -c engine/export.sh

# Build the APK and install it on the phone plugged in with USB debugging on
install: apk
    nix develop -c adb install -r build/obc-remote.apk

# Follow the app's log on the phone (the app must be running)
log:
    nix develop -c sh -c 'adb logcat --pid=$(adb shell pidof io.github.florianvazelle.obcremote)'

# Put the screenshots in docs/ inside a phone, in docs/mock/ (after changing one)
mockups:
    nix shell --inputs-from . nixpkgs#imagemagick -c sh -ec 'mkdir -p docs/mock; for f in docs/*.png; do magick -background none docs/phone.svg "$f" -geometry +120+176 -composite -strip "docs/mock/${f##*/}"; done'
