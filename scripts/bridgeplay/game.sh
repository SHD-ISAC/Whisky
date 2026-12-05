#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Stock Whisky users can select a game with the macOS file chooser.
set -euo pipefail
case "${1:-}" in
    on|off|check) ;;
    *) echo 'Usage: bash game.sh on|off|check [GAME.exe [BOTTLE]]' >&2; exit 2 ;;
esac
pkg=$(cd "$(dirname "$0")" && pwd)
exe=${2:-}
prefix=${3:-}
if [[ -z "$exe" ]]; then
    exe=$(osascript -e 'POSIX path of (choose file with prompt "Select the game .exe / 选择实际运行游戏的 .exe")')
fi
if [[ -z "$prefix" && "$exe" == */drive_c/* ]]; then
    prefix=${exe%/drive_c/*}
fi
if [[ -z "$prefix" ]]; then
    prefix=$(osascript -e 'POSIX path of (choose folder with prompt "Select the Whisky bottle containing drive_c / 选择包含 drive_c 的容器目录")')
fi
[[ -d "$prefix/drive_c" && -d "$prefix/dosdevices" ]] || { echo 'Invalid Wine bottle.' >&2; exit 2; }
(cd "$pkg" && shasum -a 256 game | cmp - game.sha256)
exec "$pkg/game" "$1" "$prefix" "$exe"
