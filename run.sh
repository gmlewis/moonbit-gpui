#!/bin/bash -ex

cd "$(dirname "$0")"
./build.sh
exec moon run examples/demo
