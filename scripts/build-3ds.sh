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

# The CIA's title version (what FBI and the HOME Menu show) is the fork's own version: CMake's project version, the
# one the app shows and the v<version>-EX release tags carry (the v2.x/v3.x tags are upstream's). The label only
# names the files. Read from the configured cache; 0.0.0 when it is not there. Limits: major/minor 0-63, micro
# 0-15 (a larger micro is clamped to 15).
version=$(sed -n 's/^CMAKE_PROJECT_VERSION:STATIC=//p' "$BUILD/CMakeCache.txt" 2>/dev/null || true)
IFS=. read -r VER_MAJOR VER_MINOR VER_MICRO _ <<EOF || true
$version
EOF
case "$VER_MAJOR$VER_MINOR$VER_MICRO" in
'' | *[!0-9]*)
	echo "build-3ds.sh: no project version found, the CIA gets title version 0.0.0" >&2
	VER_MAJOR=0 VER_MINOR=0 VER_MICRO=0
	;;
esac
[ -n "$VER_MINOR" ] || VER_MINOR=0
[ -n "$VER_MICRO" ] || VER_MICRO=0
[ "$VER_MAJOR" -le 63 ] || VER_MAJOR=63
[ "$VER_MINOR" -le 63 ] || VER_MINOR=63
[ "$VER_MICRO" -le 15 ] || VER_MICRO=15
case "$LABEL" in
v[0-9]*-EX*)
	[ "${LABEL%%-*}" = "v$version" ] ||
		echo "build-3ds.sh: warning: label $LABEL does not match the project version $version" >&2
	;;
esac
echo "build-3ds.sh: CIA title version $VER_MAJOR.$VER_MINOR.$VER_MICRO"

(
	cd "$BUILD"
	# The RSF paths are relative to the build directory
	sed 's#\.\./romfs#romfs#' "$ROOT/meta/ftpd-cia.rsf" > ftpd-cia.rsf
	# -major/-minor/-micro set the title version; VERSION_MAJOR fills the RSF's RemasterVersion placeholder
	"$MAKEROM" -f cia -o "$DIST/ftpd-ex-$LABEL.cia" -elf ftpd.elf -rsf ftpd-cia.rsf \
		-icon ftpd.smdh -banner "$DIST/ftpd.bnr" -exefslogo -target t \
		-major "$VER_MAJOR" -minor "$VER_MINOR" -micro "$VER_MICRO" -DVERSION_MAJOR="$VER_MAJOR"
)
cp "$BUILD/ftpd.3dsx" "$DIST/ftpd-ex-$LABEL.3dsx"

rm -f "$DIST/ftpd.bnr"
ls -l "$DIST"
