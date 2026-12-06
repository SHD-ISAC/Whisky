#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build against clean, pinned checkouts and the verified stock 4.8.11 archive.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
wine=$(cd "${1:?winecx checkout}" && pwd)
bridge=$(cd "${2:?Bridgeplay checkout}" && pwd)
archive=${3:?stock Libraries.tar.gz}
mkdir -p "${4:?output folder}"
out=$(cd "$4" && pwd)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
wine_rev=9f3f6447844add700bc0dde650e4f398fd5f69ab
bridge_rev=b88a8edb2967fa67de16ae33aed2a3ec8dd0df1f
stock_sha=3eaf9e3679942b614ad7360ee99edbdb4fd4e053653d1adefa680b3d4307b852
test "$(git -C "$wine" rev-parse HEAD)" = "$wine_rev"
test "$(git -C "$bridge" rev-parse HEAD)" = "$bridge_rev"
test "$(shasum -a 256 "$archive" | cut -d' ' -f1)" = "$stock_sha"

mkdir -p "$stage/wine" "$stage/bridge" "$stage/build"
git -C "$wine" archive HEAD | tar -x -C "$stage/wine"
git -C "$bridge" archive HEAD overlay-shim app/Sources/BridgeplayUI/Resources/Fonts/geist.woff2 \
    LICENSE LICENSE.fonts NOTICE | tar -x -C "$stage/bridge"
(cd "$stage/wine" && git apply "$root/scripts/bridgeplay/wine-driver.patch")
(cd "$stage/bridge" && git apply "$root/scripts/bridgeplay/framegen.patch")
settings="$root/WhiskyKit/Sources/BridgeplaySettings"
driver="$stage/wine/dlls/winemac.drv"
cp "$settings/include/BridgeplaySettings.h" "$driver/"
{
    printf '%s\n' '#if 0' '#pragma makedep unix' '#endif' '#include "config.h"'
    cat "$settings/BridgeplaySettings.c"
} > "$driver/whisky_bridgeplay_settings.c"

unix=Libraries/Wine/lib/wine/x86_64-unix
tar -xf "$archive" -C "$stage" "$unix/ntdll.so" "$unix/win32u.so" "$unix/winemac.so"
stock="$stage/$unix"
module=whisky-bridgeplay-0.7.74.dylib

# Compile the graphics-only entry point. It is an ordinary driver dependency, loaded on demand.
(
    cd "$stage/bridge"
    xcrun clang -arch x86_64 -mmacosx-version-min=15.0 -dynamiclib -O2 -fblocks \
        -fvisibility=hidden -Wl,-dead_strip -Wl,-exported_symbol,_whisky_bridgeplay_start \
        -install_name "@rpath/$module" \
        '-DNP_GEIST_PATH="app/Sources/BridgeplayUI/Resources/Fonts/geist.woff2"' \
        -framework QuartzCore -framework Metal -framework CoreGraphics -framework CoreFoundation \
        -framework Foundation -framework CoreText -framework IOKit \
        overlay-shim/overlay_shim.m -o "$out/$module"
)
if otool -l "$out/$module" | grep 'sectname __interpose' >/dev/null; then
    echo 'unexpected process-wide interpose section in graphics module' >&2
    exit 1
fi
# Bind the lazy loader and the recovery script to the final, signed bytes.
codesign --force --sign - "$out/$module"
module_sha=$(shasum -a 256 < "$out/$module" | cut -d' ' -f1)
{
    printf '#define WHISKY_MODULE_NAME "%s"\n' "$module"
    printf '#define WHISKY_MODULE_SHA256 "%s"\n' "$module_sha"
    printf '#define WHISKY_MODULE_SIZE %s\n' "$(stat -f %z "$out/$module")"
    cat "$root/scripts/bridgeplay/driver-module.h"
} > "$driver/whisky_bridgeplay_module.h"

export MACOSX_DEPLOYMENT_TARGET=15.0
export ac_cv_func_pipe2=no
export ac_cv_lib_soname_MoltenVK=libMoltenVK.dylib
export CC='/usr/bin/clang -arch x86_64'
export CXX='/usr/bin/clang++ -arch x86_64'
export CFLAGS='-O3 -Wno-error=implicit-function-declaration'
# Only the Mac driver's Unix objects are required. Linking to the exact shipping
# ntdll and win32u also detects imports absent from the supported stock runtime.
(
    cd "$stage/build"
    # Target Rosetta while allowing the shell and compiler to run natively.
    ../wine/configure --build="x86_64-apple-darwin$(uname -r)" --enable-archs=i386,x86_64 --disable-tests \
        --without-x --without-wayland --without-freetype --without-gstreamer --without-ffmpeg \
        --without-oss --without-alsa --without-pulse --without-sane --without-usb \
        --without-v4l2 --without-pcap --without-capi --without-opencl --without-cups
    objects=$(python3 "$root/scripts/bridgeplay/driver-objects.py" Makefile)
    # Wine generates the object list; filenames in this target contain no spaces.
    # shellcheck disable=SC2086
    make -j"$(sysctl -n hw.ncpu)" $objects
    # shellcheck disable=SC2086
    xcrun clang -arch x86_64 -dynamiclib -install_name @rpath/winemac.so \
        -Wl,-rpath,@loader_path/ -Wl,-rpath,@loader_path/../../ \
        -o "$out/winemac.so" $objects "$stock/ntdll.so" "$stock/win32u.so" \
        -framework AppKit -framework Carbon -framework CoreVideo -framework Foundation \
        -framework IOKit -framework Metal -framework OpenGL -framework QuartzCore -framework Security
)
codesign --force --sign - "$out/winemac.so"
for file in "$out/winemac.so" "$out/$module"; do
    codesign --verify "$file"
    lipo "$file" -verify_arch x86_64
done
nm -gU "$out/$module" | grep -q ' _whisky_bridgeplay_start$'
nm -gU "$out/winemac.so" | grep '__wine_unix_call_funcs' >/dev/null
shasum -a 256 "$stock/winemac.so" | cut -d' ' -f1 > "$out/stock-driver.sha256"
printf 'WhiskyWine 4.8.11 stock winemac.so SHA-256: %s\n' "$(cat "$out/stock-driver.sha256")"
(cd "$out" && shasum -a 256 winemac.so "$module" > SHA256SUMS)
driver_sha=$(shasum -a 256 < "$out/winemac.so" | cut -d' ' -f1)
sed -e "s/@DRIVER_SHA256@/$driver_sha/g" -e "s/@MODULE_SHA256@/$module_sha/g" \
    "$root/scripts/bridgeplay/runtime.sh" > "$out/runtime.sh"
chmod +x "$out/runtime.sh"
cp "$root/scripts/bridgeplay/README.md" "$out/"
cp "$stage/wine/COPYING.LIB" "$out/Wine-LICENSE.txt"
cp "$stage/bridge/LICENSE" "$out/Bridgeplay-LICENSE.txt"
cp "$stage/bridge/LICENSE.fonts" "$out/Bridgeplay-Fonts-LICENSE.txt"
cp "$stage/bridge/NOTICE" "$out/Bridgeplay-NOTICE.txt"

# Native helper for people keeping the stock Whisky app.
xcrun clang -arch arm64 -mmacosx-version-min=15.0 -O2 -Wall -Wextra -Werror \
    -I"$settings/include" "$settings/BridgeplaySettings.c" "$root/scripts/bridgeplay/game.c" -o "$out/game"
codesign --force --sign - "$out/game"
codesign --verify "$out/game"
(cd "$out" && shasum -a 256 game > game.sha256)
cp "$root/scripts/bridgeplay/game.sh" "$out/"

# A standalone, locally signed preview. It neither loads Wine nor modifies a runtime.
xcrun clang -arch x86_64 -mmacosx-version-min=15.0 -O2 -fobjc-arc -iquote "$driver" \
    -framework Metal -framework AppKit -framework Foundation -framework QuartzCore \
    "$root/scripts/bridgeplay/metal-test.m" -o "$out/preview"
codesign --force --sign - "$out/preview"
codesign --verify "$out/preview"
