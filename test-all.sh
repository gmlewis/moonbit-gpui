#!/bin/bash -ex

cd "$(dirname "$0")"
./build.sh
moon test -j 12 --target native --deny-warn
