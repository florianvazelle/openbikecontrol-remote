#!/usr/bin/env bash
# Compiles the trimmed Godot engine into build/. Run it with `just engine`.
# Usage: engine/build.sh [arm64|x86_64 ...]
set -euo pipefail
cd "$(dirname "$0")/.."

version=4.7.2
sha256=a18ce0ccec3ecc40b0dd6c4f5132ca934e9fb7c2979717940ff32aee1eb35481
source=build/godot-$version-stable

if [ ! -d "$source" ]; then
	curl -fL -o build/godot.tar.xz "https://github.com/godotengine/godot/releases/download/$version-stable/godot-$version-stable.tar.xz"
	echo "$sha256  build/godot.tar.xz" | sha256sum -c
	tar -C build -xf build/godot.tar.xz
fi

# Godot's own flag comes after ours and would win over -fno-unwind-tables.
sed -i 's/"-funwind-tables", //' "$source/platform/android/detect.py"

mapfile -t options < <(grep -v -e '^#' -e '^$' engine/options.txt)
for arch in "${@:-arm64}"; do
	(cd "$source" && scons platform=android arch="$arch" build_profile="$PWD/../../engine/classes.gdbuild" progress=no "${options[@]}")
done
