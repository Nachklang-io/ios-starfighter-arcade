#!/usr/bin/env bash
# Builds the mame2003-plus libretro core as a static library for
#   - iOS device (arm64-apple-ios)
#   - iOS simulator (arm64-apple-ios-simulator)
# and packages both into build/MameCore.xcframework.
#
# The core's own Makefile is used (platform=ios-arm64 gives the iOS defines);
# scripts/core_static.mk adds a `static-lib` goal that archives all objects (see there
# why the core's own STATIC_LINKING=1 mode is not used).
# Variables passed on the command line override the Makefile's assignments,
# which is how compiler, target triple and archive name are set per slice.
#
# Usage: scripts/build_core.sh [--clean] [--jobs N]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CORE_SRC="$ROOT/vendor/mame2003-plus"
BUILD="$ROOT/build/core"
OUT="$ROOT/build/MameCore.xcframework"
MIN_IOS="17.0"
JOBS="$(sysctl -n hw.ncpu)"
CLEAN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean) CLEAN=1 ;;
    --jobs) JOBS="$2"; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

if [[ ! -f "$CORE_SRC/Makefile" ]]; then
  git -C "$ROOT" submodule update --init vendor/mame2003-plus
fi

# The per-slice source copies have no .git, so the Makefile's own `git rev-parse`
# would report "unknown"; pass the submodule revision explicitly.
CORE_REV="$(git -C "$CORE_SRC" rev-parse --short HEAD)"

build_slice() {
  local name="$1" sdk="$2" triple="$3"
  local dir="$BUILD/$name"
  local sysroot cc
  sysroot="$(xcrun --sdk "$sdk" --show-sdk-path)"
  # -Dfdopen=fdopen: the bundled zlib 1.2.8 (src/lib/zlib/zutil.h) defines
  # `fdopen(fd,mode)` as NULL whenever TARGET_OS_MAC is defined and fdopen is not
  # already a macro; that breaks the SDK's own fdopen declaration in <_stdio.h>.
  # Defining it to itself satisfies the `#ifndef fdopen` guard without patching
  # the submodule.
  # -fno-common: the core has large tentative definitions (e.g. _cdregister) that
  # otherwise land in __DATA,__common and make ld warn about reduced alignment.
  cc="$(xcrun --sdk "$sdk" --find clang) -target $triple -isysroot $sysroot -Dfdopen=fdopen -fno-common"

  [[ $CLEAN == 1 ]] && rm -rf "$dir"
  mkdir -p "$dir"
  # Objects are written next to the sources, so every slice gets its own copy.
  rsync -a --delete --exclude .git --exclude '*.o' --exclude '*.d' --exclude '*.a' \
    "$CORE_SRC/" "$dir/src/"

  echo "==> building $name ($triple)"
  make -C "$dir/src" -j "$JOBS" \
    -f Makefile -f "$ROOT/scripts/core_static.mk" static-lib \
    platform=ios-arm64 \
    IOSSDK="$sysroot" \
    CC="$cc" \
    AR="$(xcrun --sdk "$sdk" --find ar)" \
    MINVERSION= \
    GIT_VERSION=" $CORE_REV" \
    STATIC_OUT=libmame2003plus.a \
    > "$dir/build.log" 2>&1 || { tail -40 "$dir/build.log"; exit 1; }

  mkdir -p "$dir/lib"
  cp "$dir/src/libmame2003plus.a" "$dir/lib/"
}

build_slice ios-arm64 iphoneos "arm64-apple-ios$MIN_IOS"
build_slice ios-arm64-simulator iphonesimulator "arm64-apple-ios$MIN_IOS-simulator"

HEADERS="$BUILD/headers"
rm -rf "$HEADERS" && mkdir -p "$HEADERS"
cp "$CORE_SRC/src/libretro-common/include/libretro.h" "$HEADERS/"

rm -rf "$OUT"
xcodebuild -create-xcframework \
  -library "$BUILD/ios-arm64/lib/libmame2003plus.a" -headers "$HEADERS" \
  -library "$BUILD/ios-arm64-simulator/lib/libmame2003plus.a" -headers "$HEADERS" \
  -output "$OUT"

# Support files the core reads from the system directory at runtime.
mkdir -p "$ROOT/build/CoreSupport"
cp "$CORE_SRC/metadata/hiscore.dat" "$ROOT/build/CoreSupport/"

echo "==> $OUT"
