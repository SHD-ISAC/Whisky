#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# All operations run on a disposable runtime copy.
set -euo pipefail
pkg=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
libs="$tmp/Libraries"
dir="$libs/Wine/lib/wine/x86_64-unix"
mkdir -p "$dir"
cp "$2/Wine/lib/wine/x86_64-unix/winemac.so" "$tmp/original"
cp "$tmp/original" "$dir/winemac.so"
runtime() { bash "$pkg/runtime.sh" "$1" "$libs"; }
runtime install
runtime install
runtime status
cmp "$dir/winemac.so" "$pkg/winemac.so"
cmp "$dir/.whisky-bridgeplay-stock.so" "$tmp/original"
runtime restore
runtime restore
cmp "$dir/winemac.so" "$tmp/original"
test ! -e "$dir/whisky-bridgeplay-0.7.74.dylib"
test ! -e "$dir/.whisky-bridgeplay-driver.sha256"
test ! -e "$dir/.whisky-bridgeplay-stock.so"
# Do not touch a runtime someone else has replaced.
echo 'mismatch' > "$tmp/different"
cp "$tmp/different" "$dir/winemac.so"
if runtime install; then exit 1; fi
cmp "$tmp/different" "$dir/winemac.so"
cp "$tmp/original" "$dir/winemac.so"
