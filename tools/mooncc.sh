#!/bin/sh
# Cross-platform `cc` for MoonBit's native backend.
#
# MoonBit's `moon.pkg` has no per-OS link configuration, so this wrapper
# supplies the platform-specific flags and finds (or builds, on first use) the
# Rust shim library. Use it from any project that depends on gmlewis/gpui:
#   options(link: { "native": { "cc": ".mooncakes/gmlewis/gpui/tools/mooncc.sh" } })
# It is invoked once to probe the compiler
# (`-dumpmachine`) and once to link the final binary, with the working
# directory set to the workspace root.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

# Compiler probes (e.g. `-dumpmachine`) never link, so they must not trigger
# a shim build.
LINKING=1
for arg in "$@"; do
  case "$arg" in
    -dumpmachine|-dumpversion|--version|-v|-E|-c) LINKING=0 ;;
  esac
done

# Locate libgpui_shim.a, in order:
#   1. $MOONBIT_GPUI_SHIM        (a directory containing it, or the file itself)
#   2. $ROOT/native/gpui_shim/target/release   (in-repo development build)
#   3. a per-user cache, built on demand from the shim source shipped here.
find_shim_dir() {
  if [ -n "${MOONBIT_GPUI_SHIM:-}" ]; then
    if [ -f "$MOONBIT_GPUI_SHIM" ]; then
      dirname -- "$MOONBIT_GPUI_SHIM"
      return 0
    fi
    if [ -f "$MOONBIT_GPUI_SHIM/libgpui_shim.a" ]; then
      echo "$MOONBIT_GPUI_SHIM"
      return 0
    fi
    echo "mooncc: MOONBIT_GPUI_SHIM=$MOONBIT_GPUI_SHIM has no libgpui_shim.a" >&2
    return 1
  fi
  if [ -f "$ROOT/native/gpui_shim/target/release/libgpui_shim.a" ]; then
    echo "$ROOT/native/gpui_shim/target/release"
    return 0
  fi
  VERSION=$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$ROOT/moon.mod" | head -1)
  case "$(uname -s)" in
    Darwin) CACHE_BASE="${XDG_CACHE_HOME:-$HOME/Library/Caches}" ;;
    *) CACHE_BASE="${XDG_CACHE_HOME:-$HOME/.cache}" ;;
  esac
  CACHE="${MOONBIT_GPUI_CACHE:-$CACHE_BASE/moonbit-gpui}/${VERSION:-dev}-$(uname -s)-$(uname -m)"
  if [ ! -f "$CACHE/release/libgpui_shim.a" ]; then
    build_shim "$CACHE" || return 1
  fi
  echo "$CACHE/release"
}

build_shim() {
  if ! command -v cargo >/dev/null 2>&1; then
    echo "mooncc: libgpui_shim.a not found and 'cargo' is not installed." >&2
    echo "mooncc: install Rust from https://rustup.rs and re-run, or set" >&2
    echo "mooncc: MOONBIT_GPUI_SHIM to a prebuilt libgpui_shim.a." >&2
    return 1
  fi
  echo "mooncc: building the gpui shim (first run only; this downloads and" >&2
  echo "mooncc: compiles gpui and can take several minutes and a few GB)." >&2
  echo "mooncc: cache: $1" >&2
  mkdir -p "$1"
  # Build output goes to stderr so the linker's stdout stays clean.
  if ! (cd "$ROOT/native/gpui_shim" && CARGO_TARGET_DIR="$1" cargo build --release --locked >&2); then
    echo "mooncc: building the gpui shim failed (see cargo output above)." >&2
    echo "mooncc: the shim needs the Rust toolchain pinned in" >&2
    echo "mooncc: native/gpui_shim/rust-toolchain.toml (rustup installs it automatically)." >&2
    return 1
  fi
}

if [ "$LINKING" = 1 ]; then
  SHIM_LIB_DIR=$(find_shim_dir) || exit 1
else
  SHIM_LIB_DIR=/nonexistent
fi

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
