#!/bin/sh
# Build ftpd-EX for the Switch and package the NRO file.
#
# Usage: scripts/build-switch.sh [version-label] [Release|Beta]
# Output: dist/ftpd-ex-<label>.nro
#
# Needs devkitA64 + libnx and the Switch portlibs (switch-curl switch-libzstd
# switch-jansson switch-zlib switch-mbedtls switch-glm), plus ImageMagick and zstd
# for the texture assets.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LABEL=${1:-dev}
CHANNEL=${2:-Release}
DIST=$ROOT/dist
export DEVKITPRO=${DEVKITPRO:-/opt/devkitpro}
export DEVKITA64=${DEVKITA64:-$DEVKITPRO/devkitA64}
export PATH="$DEVKITPRO/tools/bin:$PATH"

BETA_FLAG="-DFTPD_BETA=OFF"
if [ "$CHANNEL" = "Beta" ] || [ "$CHANNEL" = "beta" ]; then
	BETA_FLAG="-DFTPD_BETA=ON"
fi

BUILD=$ROOT/build-switch
mkdir -p "$DIST"
cmake -S "$ROOT" -B "$BUILD" -DCMAKE_TOOLCHAIN_FILE="$DEVKITPRO/cmake/Switch.cmake" \
	-DCMAKE_BUILD_TYPE=Release "$BETA_FLAG"
cmake --build "$BUILD" -j"$(nproc)"
cp "$BUILD/ftpd.nro" "$DIST/ftpd-ex-$LABEL.nro"

ls -l "$DIST"
