#!/bin/bash -e
# Build the native shim and the demo, then launch the demo as a proper
# macOS .app bundle (proper Dock icon, app menu and window activation).
#
# For quick iteration without the bundle, `moon run examples/demo` still works.

cd "$(dirname "$0")"
./build.sh

./tools/make-app.sh examples/demo "MoonBit GPUI Demo" io.github.gmlewis.moonbit-gpui.demo demo
./tools/make-app.sh examples/hello "MoonBit GPUI Hello" io.github.gmlewis.moonbit-gpui.hello hello

open "_build/apps/MoonBit GPUI Demo.app"
