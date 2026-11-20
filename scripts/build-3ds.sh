#!/bin/sh
# Build ftpd-EX for the 3DS and package the 3dsx + CIA files.
#
# Usage: scripts/build-3ds.sh [version-label] [Release|Beta]
# Output: dist/ftpd-ex-<label>.{3dsx,cia}
#
# Needs devkitARM + 3DS portlibs (3ds-curl 3ds-mbedtls 3ds-zlib 3ds-jansson) and
# the CMake toolchain at /opt/devkitpro/cmake/3DS.cmake. makerom/bannertool come
# from tools/bin (Linux); on Windows see below. MAKEROM=/BANNERTOOL= override them.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LABEL=${1:-dev}
CHANNEL=${2:-Release}
DIST=$ROOT/dist
export DEVKITPRO=${DEVKITPRO:-/opt/devkitpro}
export DEVKITARM=${DEVKITARM:-$DEVKITPRO/devkitARM}
export PATH="$ROOT/tools/bin:$DEVKITPRO/tools/bin:$PATH"

# On Windows tools/bin's Linux binaries do not run: use devkitPro's bannertool.exe and
# a fixed makerom, since devkitPro's makerom.exe 0.19.0 drops the title version's minor
# number (3DSGuy/Project_CTR#169). Never fall back to devkitPro's makerom.exe.
case "$(uname -s)" in
MINGW*|MSYS*|CYGWIN*)
	BANNERTOOL=${BANNERTOOL:-$DEVKITPRO/tools/bin/bannertool.exe}
	if [ -z "${MAKEROM:-}" ]; then
		MAKEROM=$(sh "$ROOT/tools/fetch-makerom.sh") || exit 1
	fi
	;;
*)
	BANNERTOOL=${BANNERTOOL:-bannertool}
	MAKEROM=${MAKEROM:-makerom}
	;;
esac

BETA_FLAG="-DFTPD_BETA=OFF"
if [ "$CHANNEL" = "Beta" ] || [ "$CHANNEL" = "beta" ]; then
	BETA_FLAG="-DFTPD_BETA=ON"
fi

BUILD=$ROOT/build-3ds
mkdir -p "$DIST"
"$BANNERTOOL" makebanner -i "$ROOT/meta/banner.png" -a "$ROOT/meta/audio.wav" -o "$DIST/ftpd.bnr" > /dev/null

cmake -S "$ROOT" -B "$BUILD" -DCMAKE_TOOLCHAIN_FILE="$DEVKITPRO/cmake/3DS.cmake" \
	-DCMAKE_BUILD_TYPE=Release "$BETA_FLAG"
cmake --build "$BUILD" -j"$(nproc)"

(
	cd "$BUILD"
	# The RSF paths are relative to the build directory
	sed 's#\.\./romfs#romfs#' "$ROOT/meta/ftpd-cia.rsf" > ftpd-cia.rsf
	"$MAKEROM" -f cia -o "$DIST/ftpd-ex-$LABEL.cia" -elf ftpd.elf -rsf ftpd-cia.rsf \
		-icon ftpd.smdh -banner "$DIST/ftpd.bnr" -exefslogo -target t
)
cp "$BUILD/ftpd.3dsx" "$DIST/ftpd-ex-$LABEL.3dsx"

rm -f "$DIST/ftpd.bnr"
ls -l "$DIST"
