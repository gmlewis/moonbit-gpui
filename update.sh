#!/bin/bash -ex

cd "$(dirname "$0")"

moon update && rm -rf _build .mooncakes

(cd native/gpui_shim && cargo build --release)

moon fmt && moon info
moon check -j 12 --target native --deny-warn
moon test -j 12 --target native --deny-warn

# The static library changed, so force a fresh link.
rm -rf _build/native
moon build --target native
