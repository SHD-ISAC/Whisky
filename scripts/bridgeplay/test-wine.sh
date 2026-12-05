#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Test the actual Wine program path in an isolated prefix on the hosted runner.
set -euo pipefail
pkg=$1
archive=$2
script=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
tar -xzf "$archive"
libs="$tmp/Libraries"
bash "$script/test-settings.sh" "$pkg/game"
bash "$script/test-runtime.sh" "$pkg" "$libs"
bash "$pkg/runtime.sh" install "$libs"
export WINEPREFIX="$tmp/prefix"
export DYLD_FALLBACK_LIBRARY_PATH="$libs/Wine/lib"
export WINEDLLOVERRIDES='mscoree=d;mshtml=d'
export WINEDEBUG=-all
wine="$libs/Wine/bin/wine64"
"$wine" wineboot -u
drive="$WINEPREFIX/drive_c"
x86_64-w64-mingw32-gcc -O2 "$script/window-test.c" -luser32 -o "$drive/launcher.exe"
cp "$drive/launcher.exe" "$drive/child.exe"
for toggle in on off; do
    rm -f "$drive/ready" "$drive/go"
    "$wine" 'C:\launcher.exe' launch > test.log 2>&1 &
    pid=$!
    for ((i=0; i<600; i++)); do
        if [[ -f "$drive/ready" ]] || ! kill -0 "$pid" 2>/dev/null; then break; fi
        sleep 0.1
    done
    if [[ ! -f "$drive/ready" ]]; then cat test.log; exit 1; fi
    if grep -F 'framegen: enabled' test.log; then echo 'Launcher opted in unexpectedly.'; exit 1; fi
    bash "$pkg/game.sh" "$toggle" "$drive/child.exe"
    touch "$drive/go"
    wait "$pid" || { cat test.log; exit 1; }
    cat test.log
    grep -Fq 'Child window OK' test.log
    if [[ "$toggle" == on ]]; then
        grep -Fq 'framegen: enabled mode=2x' test.log
    elif grep -F 'framegen: enabled' test.log; then
        echo 'Unexpected activation after switching off.'
        exit 1
    fi
done
"$libs/Wine/bin/wineserver" -k || true
