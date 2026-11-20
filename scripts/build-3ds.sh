#!/bin/sh
# Build both 3DS variants (ftpd-EX and classic) and package 3dsx + CIA files.
#
# Usage: scripts/build-3ds.sh [version-label]
# Output: dist/ftpd-ex-<label>.{3dsx,cia} and dist/ftpd-classic-<label>.{3dsx,cia}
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

mkdir -p "$DIST"
"$BANNERTOOL" makebanner -i "$ROOT/meta/banner.png" -a "$ROOT/meta/audio.wav" -o "$DIST/ftpd.bnr" > /dev/null

# build_variant <build dir> <cmake target name> <output name> <rsf> [extra cmake args...]
build_variant() {
	dir=$ROOT/$1 target=$2 name=$3 rsf=$4
	shift 4
	cmake -S "$ROOT" -B "$dir" -DCMAKE_TOOLCHAIN_FILE="$DEVKITPRO/cmake/3DS.cmake" \
		-DCMAKE_BUILD_TYPE=Release "$@"
	cmake --build "$dir" -j"$(nproc)"

	(
		cd "$dir"
		# The RSF paths are relative to the build directory
		sed 's#\.\./romfs#romfs#' "$rsf" > "$dir/$target-cia.rsf"
		"$MAKEROM" -f cia -o "$DIST/$name-$LABEL.cia" -elf "$target.elf" -rsf "$target-cia.rsf" \
			-icon "$target.smdh" -banner "$DIST/ftpd.bnr" -exefslogo -target t
	)
	cp "$dir/$target.3dsx" "$DIST/$name-$LABEL.3dsx"
}

BETA_FLAG="-DFTPD_BETA=OFF"
if [ "$CHANNEL" = "Beta" ] || [ "$CHANNEL" = "beta" ]; then
	BETA_FLAG="-DFTPD_BETA=ON"
fi

build_variant build-3ds ftpd ftpd-ex "$ROOT/meta/ftpd-cia.rsf" -DFTPD_CLASSIC=OFF "$BETA_FLAG"
build_variant build-3ds-classic ftpd-classic ftpd-classic "$ROOT/meta/ftpd-classic-cia.rsf" -DFTPD_CLASSIC=ON "$BETA_FLAG"

rm -f "$DIST/ftpd.bnr"
ls -l "$DIST"
