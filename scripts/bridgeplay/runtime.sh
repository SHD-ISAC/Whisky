#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build.sh embeds this build's two payload hashes. Restore needs only this
# script and a verified stock backup, never a checksum supplied by the runtime.
set -euo pipefail
unset CDPATH
die() { printf '%s\n' "$*" >&2; exit 1; }
sha() { shasum -a 256 < "$1" | cut -d ' ' -f 1; }
exists() { [[ -e "$1" || -L "$1" ]]; }
regular() { [[ ! -L "$1" && -f "$1" ]]; }
matches() { regular "$1" && [[ "$(sha "$1")" == "$2" ]]; }

# WhiskyWine 4.8.11 from the digest-checked Libraries.tar.gz.
stock=b5d3fe87f1c19286f383e947b640c02b60910f6f7e83a25d809c5e30c968a0a8
patched=@DRIVER_SHA256@
module_sha=@MODULE_SHA256@
# Recovery only for the original 850b6ca artifact (15932795089).
legacy_driver=9ad7246224393af634a7fb00f3416e1056b28f5b2309ea3f143e4284b9bbb9fc
legacy_module=36e6a841a521853e5f3a471ba07df21dd58d15b1665230d36f5661314a9c11b6

case "${1:-}" in
    install|restore|status) action=$1 ;;
    *) die 'Usage: bash runtime.sh install|restore|status [path/to/Libraries]' ;;
esac
pkg=$(cd "$(dirname "$0")" && pwd -P)
self="$pkg/${0##*/}"
module=whisky-bridgeplay-0.7.74.dylib
backup=.whisky-bridgeplay-stock.so
receipt=.whisky-bridgeplay-driver.sha256
helper=.whisky-bridgeplay-runtime.sh
libs=${2:-"$HOME/Library/Application Support/com.franke.Whisky/Libraries"}
dir="$libs/Wine/lib/wine/x86_64-unix"
if [[ ${0##*/} == "$helper" && $# -eq 1 ]]; then dir=$pkg; fi
[[ -d "$dir" ]] || die "No Whisky runtime at $dir"
cd "$dir"
self_sha=$(sha "$self")

manifest() { printf '%s  %s\n' "$patched" winemac.so "$module_sha" "$module"; }
# Whisky reads these four fixed names. The receipt never authorizes a restore.
installed_receipt() {
    manifest
    printf '%s  %s\n' "$stock" "$backup" "$self_sha" "$helper"
}
receipt_matches() { regular "$receipt" && installed_receipt | cmp -s - "$receipt"; }
legacy_receipt() { regular "$receipt" && printf '%s\n' "$legacy_driver" | cmp -s - "$receipt"; }

# Check the complete payload only for installation.
if [[ "$action" == install ]]; then
    [[ "$(pwd -P)" != "$pkg" ]] || die 'Unpack the driver outside the installed runtime.'
    [[ "$patched" =~ ^[0-9a-f]{64}$ && "$module_sha" =~ ^[0-9a-f]{64}$ && "$patched" != "$stock" ]] ||
        die 'Install from a built package.'
    regular "$pkg/stock-driver.sha256" && printf '%s\n' "$stock" | cmp -s - "$pkg/stock-driver.sha256" &&
        regular "$pkg/SHA256SUMS" && manifest | cmp -s - "$pkg/SHA256SUMS" &&
        matches "$pkg/winemac.so" "$patched" && matches "$pkg/$module" "$module_sha" ||
        die 'Driver package is incomplete or damaged. Download it again.'
fi

mkdir .whisky-bridgeplay.lock || die 'Another driver operation may be in progress.'
tmp=
cleanup() {
    if [[ -n "$tmp" ]]; then rm -rf "$tmp"; fi
    rmdir .whisky-bridgeplay.lock
}
trap cleanup EXIT
trap 'exit 1' INT HUP TERM
regular winemac.so || die 'Missing or unexpected winemac.so. No driver replaced.'
current=$(sha winemac.so)
case "$current" in
    "$stock"|"$patched") ;;
    "$legacy_driver") [[ "$action" == restore ]] || die 'Legacy Bridgeplay driver. Run restore before installing.' ;;
    *) die "Unknown winemac.so ($current). Use the recovery script saved by its installer. No driver replaced." ;;
esac
if exists "$backup"; then
    matches "$backup" "$stock" || die 'Invalid backup. No driver replaced.'
elif [[ "$current" != "$stock" ]]; then
    die 'Missing original driver. Recover the stock runtime through Whisky.'
fi

if [[ "$action" == status ]]; then
    if [[ "$current" == "$stock" ]]; then
        echo 'Stock driver. Bridgeplay is inactive.'
    else
        matches "$module" "$module_sha" && matches "$helper" "$self_sha" && receipt_matches ||
            die 'Incomplete or modified Bridgeplay installation. Run restore.'
        echo 'Bridgeplay driver installed. Only selected executables opt in.'
    fi
    exit 0
fi

# Stage on the same filesystem. Install recovery files before switching the driver.
tmp=$(mktemp -d .whisky-bridgeplay.XXXXXXXX)
if [[ "$action" == install ]]; then
    ! exists "$module" || matches "$module" "$module_sha" || die "Will not overwrite $module."
    ! exists "$receipt" || receipt_matches || die "Will not overwrite $receipt."
    ! exists "$helper" || matches "$helper" "$self_sha" || die "Will not overwrite $helper."
    cp "$pkg/winemac.so" "$tmp/winemac.so"
    cp "$pkg/$module" "$tmp/$module"
    cp "$self" "$tmp/$helper"
    matches "$tmp/winemac.so" "$patched" && matches "$tmp/$module" "$module_sha" &&
        matches "$tmp/$helper" "$self_sha" || die 'Failed to stage the driver package.'
    installed_receipt > "$tmp/$receipt"
    if ! exists "$backup"; then
        cp -p winemac.so "$tmp/stock"
        matches "$tmp/stock" "$stock" || die 'Failed to back up stock driver.'
        mv "$tmp/stock" "$backup"
    fi
    mv -f "$tmp/$helper" "$helper"
    mv -f "$tmp/$module" "$module"
    mv -f "$tmp/$receipt" "$receipt"
    matches winemac.so "$current" || die 'Driver changed during installation.'
    mv -f "$tmp/winemac.so" winemac.so
    echo "Installed. Recovery script: $(pwd -P)/$helper"
    exit 0
fi

# Switch the driver first. A damaged module or stale receipt cannot block recovery.
if [[ "$current" == "$stock" ]] && ! exists "$backup"; then
    echo 'Stock driver already present. No files changed.'
    exit 0
fi
if [[ "$current" != "$stock" ]]; then
    cp -p "$backup" "$tmp/stock"
    matches "$tmp/stock" "$stock" && matches winemac.so "$current" ||
        die 'Failed to stage stock driver or current driver changed.'
    mv -f "$tmp/stock" winemac.so
fi
matches winemac.so "$stock" && matches "$backup" "$stock" && cmp -s winemac.so "$backup" ||
    die 'Could not verify restoration. Backup retained.'

# The stock driver ignores these files. Never follow links or delete unrecognized data.
preserve() { printf 'Preserved unrecognized %s. Review it before reinstalling.\n' "$(pwd -P)/$1" >&2; }
if exists "$module"; then
    if matches "$module" "$module_sha" || matches "$module" "$legacy_module"; then
        rm "$module"
    else
        preserve "$module"
    fi
fi
if exists "$receipt"; then
    if receipt_matches || legacy_receipt; then rm "$receipt"; else preserve "$receipt"; fi
fi
if exists "$helper"; then
    if matches "$helper" "$self_sha"; then rm "$helper"; else preserve "$helper"; fi
fi
rm "$backup"
echo 'Stock driver restored and compared byte for byte. Saved game preferences are inactive.'
