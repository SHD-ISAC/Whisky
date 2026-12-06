#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# All fault injection takes place in disposable copies, including the package.
set -euo pipefail
src=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pkg="$tmp/unpacked driver"
libs="$tmp/test Libraries"
dir="$libs/Wine/lib/wine/x86_64-unix"
driver="$dir/winemac.so"
dylib=whisky-bridgeplay-0.7.74.dylib
backup="$dir/.whisky-bridgeplay-stock.so"
receipt="$dir/.whisky-bridgeplay-driver.sha256"
helper="$dir/.whisky-bridgeplay-runtime.sh"
mkdir -p "$dir" "$pkg"
cp "$2/Wine/lib/wine/x86_64-unix/winemac.so" "$tmp/original"
cp "$tmp/original" "$driver"
echo mismatch > "$tmp/different"
files=(winemac.so "$dylib" SHA256SUMS stock-driver.sha256)
cp "$src/runtime.sh" "$pkg/"
for file in "${files[@]}"; do cp "$src/$file" "$pkg/"; done

runtime() { bash "$pkg/runtime.sh" "$1" "$libs"; }
rejected() {
    if runtime "$1"; then echo "Expected $1 to fail." >&2; exit 1; fi
}
restored() {
    cmp "$driver" "$tmp/original"
    test ! -e "$backup"
    test ! -e "$helper"
}

runtime install
runtime install
runtime status
cmp "$driver" "$src/winemac.so"
cmp "$backup" "$tmp/original"
cmp "$helper" "$pkg/runtime.sh"
(cd "$dir" && shasum -a 256 winemac.so "$dylib" .whisky-bridgeplay-stock.so \
    .whisky-bridgeplay-runtime.sh | cmp - "$receipt")
runtime restore
runtime restore
restored
test ! -e "$dir/$dylib"
test ! -e "$receipt"

# Package verification is mandatory for install only.
for fault in missing modified; do
    runtime install
    for file in "${files[@]}"; do
        if [[ "$fault" == missing ]]; then rm "$pkg/$file"; else cp "$tmp/different" "$pkg/$file"; fi
    done
    runtime status
    runtime restore
    restored
    rejected install
    restored
    for file in "${files[@]}"; do cp "$src/$file" "$pkg/"; done
done

runtime install
rm "$dir/$dylib" "$receipt"
rejected status
runtime restore
restored

# A stale receipt or damaged/symlinked module must neither veto recovery nor be deleted.
runtime install
cp "$tmp/different" "$receipt"
rm "$dir/$dylib"
ln -s "$src/$dylib" "$dir/$dylib"
rejected status
runtime restore
restored
test -L "$dir/$dylib"
cmp "$receipt" "$tmp/different"
rm "$dir/$dylib" "$receipt"

# Never trust a receipt in place of the pinned driver, or overwrite a foreign driver.
runtime install
cp "$tmp/different" "$driver"
(cd "$dir" && shasum -a 256 winemac.so "$dylib" .whisky-bridgeplay-stock.so \
    .whisky-bridgeplay-runtime.sh > "$receipt")
rejected install
rejected restore
cmp "$driver" "$tmp/different"
cmp "$backup" "$tmp/original"
rm "$driver" "$receipt"
ln -s "$src/winemac.so" "$driver"
rejected restore
test -L "$driver"
rm "$driver"
cp "$src/winemac.so" "$driver"

# A missing, invalid or symlinked backup must leave the patched driver in place.
rm "$backup"
rejected restore
cmp "$driver" "$src/winemac.so"
cp "$tmp/different" "$backup"
rejected restore
cmp "$driver" "$src/winemac.so"
cmp "$backup" "$tmp/different"
rm "$backup"
ln -s "$tmp/original" "$backup"
rejected restore
test -L "$backup"
cmp "$driver" "$src/winemac.so"
rm "$backup"
cp "$tmp/original" "$backup"
mkdir "$dir/.whisky-bridgeplay.lock"
rejected restore
rmdir "$dir/.whisky-bridgeplay.lock"
runtime restore
restored

# Simulate interruption just before the atomic driver swap.
runtime install
cp "$tmp/original" "$driver"
runtime restore
restored
test ! -e "$receipt"
test ! -e "$dir/$dylib"

# Both reported faults at once. Run the installed helper without a Libraries argument.
runtime install
cp "$tmp/different" "$dir/$dylib"
rejected status
rm -rf "$pkg"
bash "$helper" restore
restored
cmp "$tmp/different" "$dir/$dylib"
test ! -e "$receipt"
echo 'Rollback scenarios passed. Each restored winemac.so matched the original byte for byte.'
