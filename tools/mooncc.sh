#!/bin/sh
# Cross-platform `cc` for MoonBit's native backend.
#
# MoonBit's `moon.pkg` has no per-OS link configuration, so this wrapper
# supplies the platform-specific flags. It is used via `"cc": "tools/mooncc.sh"`
# in the examples' moon.pkg files; it is invoked once to probe the compiler
# (`-dumpmachine`) and once to link the final binary, with the working
# directory set to the workspace root.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SHIM_LIB_DIR="$ROOT/native/gpui_shim/target/release"

case "$(uname -s)" in
  Darwin)
    exec cc "$@" \
      -L"$SHIM_LIB_DIR" -lgpui_shim \
      -framework ApplicationServices -framework CoreFoundation -framework CoreVideo \
      -framework Carbon -framework Security -framework CoreGraphics -framework AppKit \
      -framework QuartzCore -framework Foundation -framework Metal -framework OpenGL \
      -framework SystemConfiguration -framework UserNotifications -framework UniformTypeIdentifiers \
      -lobjc -liconv
    ;;
  Linux)
    # gpui's Linux backend talks to Wayland via dlopen(). The remaining
    # system libraries linked directly: xkbcommon (keyboard), fontconfig and
    # freetype (font loading via font-kit).
    #   libxkbcommon-dev libfontconfig-dev libfreetype-dev on Debian/Ubuntu.
    exec cc "$@" \
      -L"$SHIM_LIB_DIR" -lgpui_shim \
      -lxkbcommon -lfontconfig -lfreetype -ldl -lm
    ;;
  *)
    echo "mooncc: unsupported operating system '$(uname -s)'." >&2
    echo "mooncc: MoonBit's native backend supports macOS and Linux." >&2
    echo "mooncc: Windows is supported by the Rust shim but not by MoonBit yet." >&2
    exit 1
    ;;
esac
