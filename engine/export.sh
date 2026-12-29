#!/usr/bin/env bash
# Exports the smallest release APK, using the engine from `just engine`. Run it with `just release`.
# Signs with GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER and _PASSWORD, or with Godot's debug key when they are not set.
set -euo pipefail
cd "$(dirname "$0")/.."

version=4.7.2
data=${XDG_DATA_HOME:-$HOME/.local/share}/godot
libs=build/godot-$version-stable/platform/android/java/lib/libs/release
template=android/build

if [ ! -d "$libs" ]; then
	echo "Build the engine first: just engine" >&2
	exit 1
fi

# Godot's build template, with our library instead of the official ones, and unused Java code removed by R8.
mkdir -p "$template"
unzip -qo "$data/export_templates/$version.stable/android_source.zip" -d "$template"
echo "$version.stable" > android/.build_version
touch "$template/.gdignore"
zip -qd "$template/libs/release/godot-lib.template_release.aar" 'jni/*'
for library in "$libs"/*/libgodot_android.so; do
	install -D "$library" "$template/libs/release/$(basename "$(dirname "$library")")/libgodot_android.so"
done
# Godot adds the advanced text server's data for Japanese and Chinese; our engine has only the simple one.
sed -i 's/ignoreAssetsPattern "/&!icudt_godot.dat:/' "$template/build.gradle"
cat >> "$template/build.gradle" <<EOF

android.buildTypes.release {
    minifyEnabled true
    shrinkResources true
    proguardFiles android.getDefaultProguardFile('proguard-android-optimize.txt'), '$PWD/engine/keep.pro'
}
EOF

if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]; then
	echo "Signing with the debug key: fine for your own phone, not for a store." >&2
	export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$data/keystores/debug.keystore
	export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
fi
godot --headless --export-release Android build/obc-remote-release.apk
ls -lh build/obc-remote-release.apk
