#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ODIN_LIBS=$(CDPATH= cd -- "$ROOT/../odin_libraries" && pwd)
python3 "$ODIN_LIBS/hw_odin_devlog/scripts/lint_devlog.py" "$ROOT"
BUILD="$ROOT/build"
mkdir -p "$BUILD"
python3 "$ROOT/scripts/check_dependencies.py" debug
# Embed the precompiled hw_interface shader library (shaders.odin).
UI_METAL="$ROOT/../hw_interface/hw_interface/ui.metal"
if [ ! -s "$BUILD/ui.metallib" ] || [ "$UI_METAL" -nt "$BUILD/ui.metallib" ]; then
  xcrun -sdk macosx metal -c "$UI_METAL" -o "$BUILD/ui.air"
  xcrun -sdk macosx metallib "$BUILD/ui.air" -o "$BUILD/ui.metallib"
  rm -f "$BUILD/ui.air"
fi
cd "$BUILD"
python3 "$ROOT/scripts/test_host_control_lint.py" "$ROOT"
hw-odin test "$ROOT" -vet \
  -collection:devlog="$ODIN_LIBS/hw_odin_devlog" \
  -collection:hw_interface="$ROOT/../hw_interface/hw_interface" \
  -collection:native_update="$ODIN_LIBS/hw_odin_native_update" \
  -collection:diagnostics="$ODIN_LIBS/hw_odin_diagnostics" \
  -define:ODIN_TEST_THREADS=1 \
  -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true \
  -extra-linker-flags:"-framework AppKit -framework Foundation -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics"
echo "[hw_diagnostics] tests passed"

# Headless: build the app, then render it offscreen so the trail is exercised.
"$ROOT/build.sh" debug >/dev/null
"$ROOT/build/diagnostics-debug.app/Contents/MacOS/diagnostics" --offscreen "$BUILD/offscreen.ppm" >/dev/null
echo "Dev logs: headless render passed."
