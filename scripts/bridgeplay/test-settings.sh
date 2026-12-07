#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
game=${1:?path to the compiled game helper}
base=$(mktemp -d)
trap 'rm -rf "$base"' EXIT
bottle="$base/Steam Games"
other="$base/other"
for b in "$bottle" "$other"; do
    mkdir -p "$b/drive_c/一" "$b/drive_c/B" "$b/dosdevices"
    ln -s ../drive_c "$b/dosdevices/c:"
    touch "$b/drive_c/一/game.exe" "$b/drive_c/B/game.exe"
done
expect() { "$game" check "$1" "$2" | grep -F "Bridgeplay 2x $3:"; }
exe="$bottle/drive_c/一/game.exe"
expect "$bottle" "$exe" off
"$game" on "$bottle" "$exe"
"$game" on "$bottle" "$exe"
expect "$bottle" "$bottle/dosdevices/c:/一/game.exe" on
expect "$bottle" "$bottle/drive_c/B/game.exe" off
expect "$other" "$other/drive_c/一/game.exe" off
touch "$base/game.exe"
"$game" on "$bottle" "$base/game.exe"
expect "$bottle" "$base/game.exe" on
expect "$other" "$base/game.exe" off
mv "$bottle" "$base/moved"
bottle="$base/moved"
exe="$bottle/drive_c/一/game.exe"
expect "$bottle" "$exe" on
"$game" off "$bottle" "$exe"
expect "$bottle" "$exe" off
ln -s "$bottle/.whisky-bridgeplay-2x" "$other/.whisky-bridgeplay-2x"
if "$game" on "$other" "$other/drive_c/一/game.exe"; then
    echo "Followed a symlinked settings directory." >&2
    exit 1
fi
