#!/usr/bin/env bash
# build_kit: build this project on macOS / Linux (same code path as build.ps1 and CI).
# The iOS build machine (the user's Mac) uses this for the ios target:
#   ./build.sh --target=ios --debug      export the Xcode project to build/<version>-debug/ios/
#   ./build.sh --target=ios --check      only check build.cfg, the iOS preset, templates and Xcode
#   ./build.sh                           every target in build.cfg this machine can build
# Options are passed to res://addons/build_kit/tools/build.gd unchanged
# (--target=web|windows|macos|android|ios|all, --skip-tests, --tests-only, --check, --debug,
#  --device-test [--device=<serial>]: Android device test, see the build_kit README).
# Godot is found by: $GODOT_BIN, else the build.cfg godot_version under $GODOT_HOME
# (default: the folder that holds this project) or /Applications, else "godot" on PATH.
# --dry-run prints the Godot command instead of running it.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
dry_run=0
args=()
for arg in "$@"; do
  if [ "$arg" = "--dry-run" ]; then dry_run=1; else args+=("$arg"); fi
done

find_godot() {
  if [ -n "${GODOT_BIN:-}" ] && [ -x "$GODOT_BIN" ]; then echo "$GODOT_BIN"; return 0; fi
  local version=""
  if [ -f "$here/build.cfg" ]; then
    version="$(sed -n 's/^[[:space:]]*godot_version[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' "$here/build.cfg" | head -n 1)"
  fi
  if [ -n "$version" ]; then
    local root="${GODOT_HOME:-$(dirname "$here")}"
    local candidate
    for candidate in "$root"/Godot_v"$version"*.app/Contents/MacOS/Godot /Applications/Godot_v"$version"*.app/Contents/MacOS/Godot \
        "$root"/Godot_v"$version"*_linux.x86_64 "$root"/Godot_v"$version"*/Godot_v"$version"*_linux.x86_64; do
      if [ -x "$candidate" ]; then echo "$candidate"; return 0; fi
    done
    echo "Godot $version (build.cfg godot_version) not found under $root or /Applications: put Godot_v${version}_macos.universal there (rename the app to Godot_v${version}.app), or set GODOT_BIN / GODOT_HOME." >&2
    return 1
  fi
  command -v godot || return 1
}

godot="$(find_godot)" || exit 2
echo "Using $godot"
cmd=("$godot" --headless --path "$here" -s res://addons/build_kit/tools/build.gd -- ${args[@]+"${args[@]}"})
if [ "$dry_run" = 1 ]; then
  printf '%q ' "${cmd[@]}"; echo
  exit 0
fi

build_kit_imported() {
  grep -q BuildPipeline "$here/.godot/global_script_class_cache.cfg" 2>/dev/null
}

# Every build imports first: -s scripts only see class_name and assets the last import registered (ADR-0006).
echo "Importing the project..."
"$godot" --headless --path "$here" --import > /dev/null 2>&1 || true
if ! build_kit_imported; then
  "$godot" --headless --path "$here" --import > /dev/null 2>&1 || true
fi
"${cmd[@]}"
