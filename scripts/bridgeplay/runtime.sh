#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Only the shared Mac graphics driver is replaced. Bottle data, GPTK and Steam stay in place.
set -euo pipefail
die() { printf '%s\n' "$*" >&2; exit 1; }
sha() { shasum -a 256 < "$1" | cut -d ' ' -f 1; }

case "${1:-}" in
    install|restore|status) action=$1 ;;
    *) die 'Usage: bash runtime.sh install|restore|status [path/to/Libraries]' ;;
esac
pkg=$(cd "$(dirname "$0")" && pwd -P)
libs=${2:-"$HOME/Library/Application Support/com.franke.Whisky/Libraries"}
dir="$libs/Wine/lib/wine/x86_64-unix"
module=whisky-bridgeplay-0.7.74.dylib
backup=.whisky-bridgeplay-stock.so
receipt=.whisky-bridgeplay-driver.sha256
[[ -d "$dir" ]] || die "No Whisky runtime at $dir"
cd "$dir"
[[ "$(pwd -P)" != "$pkg" ]] || die 'Unpack the driver outside the installed runtime.'
stock=$(cat "$pkg/stock-driver.sha256")
[[ "$stock" =~ ^[0-9a-f]{64}$ ]] || die 'Invalid stock reference in the package.'
# Compare exactly the two expected lines, without interpreting arbitrary manifest paths.
(cd "$pkg" && shasum -a 256 winemac.so "$module" | cmp - SHA256SUMS) ||
    die 'Damaged driver package. Download it again.'
patched=$(sha "$pkg/winemac.so")
[[ "$patched" != "$stock" ]] || die 'The package contains the stock driver.'

mkdir .whisky-bridgeplay.lock || die 'Another driver operation may be in progress.'
tmp=
cleanup() {
    if [[ -n "$tmp" ]]; then rm -rf "$tmp"; fi
    rmdir .whisky-bridgeplay.lock
}
trap cleanup EXIT
trap 'exit 1' INT HUP TERM
for item in winemac.so "$backup" "$receipt" "$module"; do
    [[ ! -L "$item" && ( ! -e "$item" || -f "$item" ) ]] || die "Unexpected file type: $item"
done
[[ -f winemac.so ]] || die 'Missing winemac.so.'
current=$(sha winemac.so)
[[ "$current" == "$stock" || "$current" == "$patched" ]] ||
    die "Unknown winemac.so SHA-256 ($current). Expected WhiskyWine 4.8.11 or this exact build. No files changed."
[[ ! -e "$backup" || "$(sha "$backup")" == "$stock" ]] || die 'Backup checksum mismatch.'
[[ ! -e "$receipt" || "$(cat "$receipt")" == "$patched" ]] || die 'Different driver receipt. Use its original installer.'
[[ ! -e "$module" ]] || cmp -s "$module" "$pkg/$module" || die 'Different Bridgeplay module. Restore with its original installer.'
if [[ "$current" == "$patched" && ! -f "$backup" ]]; then
    die 'Missing original driver. Restore the stock runtime through Whisky.'
fi

if [[ "$action" == status ]]; then
    if [[ "$current" == "$stock" ]]; then
        echo 'Stock driver. Bridgeplay is inactive.'
    elif [[ -e "$receipt" && -e "$module" ]]; then
        echo 'Bridgeplay driver installed. Only selected executables opt in.'
    else
        die 'Incomplete installation. Run install or restore again.'
    fi
    exit 0
fi

# Stage on the same filesystem. Switch the driver last on install and first on restore.
tmp=$(mktemp -d .whisky-bridgeplay.XXXXXXXX)
if [[ "$action" == install ]]; then
    if [[ ! -e "$backup" ]]; then
        cp -p winemac.so "$tmp/stock"
        [[ "$(sha "$tmp/stock")" == "$stock" ]] || die 'Failed to back up stock driver.'
        mv "$tmp/stock" "$backup"
    fi
    cp "$pkg/winemac.so" "$tmp/winemac.so"
    cp "$pkg/$module" "$tmp/$module"
    (cd "$tmp" && shasum -a 256 winemac.so "$module" | cmp - "$pkg/SHA256SUMS")
    printf '%s\n' "$patched" > "$tmp/receipt"
    mv -f "$tmp/$module" "$module"
    mv -f "$tmp/receipt" "$receipt"
    mv -f "$tmp/winemac.so" winemac.so
    echo 'Installed. Enable 2x only for the game executable in Whisky.'
else
    if [[ "$current" == "$patched" ]]; then
        cp -p "$backup" "$tmp/stock"
        [[ "$(sha "$tmp/stock")" == "$stock" ]] || die 'Failed to stage stock driver.'
        mv -f "$tmp/stock" winemac.so
    fi
    rm -f "$receipt" "$module" "$backup"
    echo 'Stock driver restored. Saved game preferences are inactive.'
fi
