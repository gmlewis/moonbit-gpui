#!/bin/bash -ex

# Build the Rust GPUI shim, then relink the MoonBit app against it.
# MoonBit does not know the static library changed, so drop the native
# build directory before asking it to link.
cd "$(dirname "$0")"

(cd native/gpui_shim && cargo build --release)

rm -rf _build/native
moon build --target native "$@"
