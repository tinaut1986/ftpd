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

# Windows: devkitPro's tools only work from devkitPro's own MSYS2 shell. Run from another one (Git Bash) they get
# no environment at all (make sees DEVKITARM empty), so the script runs itself again there, with the variables it
# reads passed on by hand. The list is built in the positional parameters: env VAR=... sh script args...
case "$(uname -s)" in
MINGW*|MSYS*|CYGWIN*)
	if [ ! -d /opt/devkitpro ]; then
		DKP_BASH=${DKP_BASH:-C:/devkitpro/msys2/usr/bin/bash.exe}
		[ -x "$DKP_BASH" ] || { echo "build-3ds.sh: devkitPro's MSYS2 shell not found ($DKP_BASH)" >&2; exit 1; }
		nargs=$#
		for v in MAKEROM BANNERTOOL MAKEROM_FORK_URL; do
			if eval "[ -n \"\${$v+x}\" ]"; then
				eval "set -- \"\$@\" \"$v=\$$v\""
			fi
		done
		set -- "$@" sh scripts/build-3ds.sh
		# Move the script's own arguments behind the forwarded variables
		while [ "$nargs" -gt 0 ]; do
			a=$1
			shift
			set -- "$@" "$a"
			nargs=$((nargs - 1))
		done
		exec "$DKP_BASH" -lc 'cd "$(cygpath -u "$1")" && shift && exec env "$@"' _ "$(cygpath -m "$ROOT")" "$@"
	fi
	;;
esac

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
