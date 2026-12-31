#!/usr/bin/env bash
# Builds the game with S.A.M for Linux or macOS: build.sh <build folder> [Barony folder]
#
# DEPS (default: deps beside the Barony folder) holds the headers S.A.M may not ship: fmod/inc/fmod.hpp (FMOD 2.02) and
# steam/public/steam/steam_api.h (Steamworks SDK 1.58). The libraries themselves come with the player's game.
set -e
here="$(cd "$(dirname "$0")" && pwd)"; out="$(mkdir -p "$1" && cd "$1" && pwd)"; src="$(cd "${2:-$here/../../../Barony}" && pwd)"
deps="${DEPS:-$src/../deps}"; deps="$(cd "$deps" && pwd)"; mac=; [ "$(uname)" = Darwin ] && mac=1
[ "$mac" ] && lib=dylib || lib=so
export OPTIMIZATION_LEVEL="${OPTIMIZATION_LEVEL:--O2}" EDITOR_ENABLED=0   # Barony takes the second one from here only
mkdir -p "$out/first"; echo 'int none;' > "$out/first/none.c"
for l in fmod steam_api; do [ -f "$out/first/lib$l.$lib" ] || ${CC:-cc} -shared -fPIC -o "$out/first/lib$l.$lib" "$out/first/none.c"; done
configure() { cmake -S "$src" -B "$out" -G Ninja -DCMAKE_BUILD_TYPE=Release -DSTEAMWORKS_ENABLED=1 -DGAME_ENABLED=1 -DFMOD_ENABLED=ON -DCMAKE_SKIP_RPATH=ON \
	-DFMOD_INCLUDE_DIR="$deps/fmod/inc" -DFMOD_LIBRARY="$1/libfmod.$lib" -DSTEAMWORKS_INCLUDE_DIR="$deps/steam/public" \
	-DSTEAMWORKS_LIBRARY="$1/libsteam_api.$lib" -DSTEAMWORKS_LIBRARIES="$1/libsteam_api.$lib" ${SAM_CMAKE:-} > "$out/cmake.log" 2>&1 || { tail -25 "$out/cmake.log"; exit 1; }; }
# Twice: the compiled files say which functions of FMOD and Steam the program needs, and the stand-ins are made from that.
[ -f "$out/stand_ins/libfmod.$lib" ] || { configure "$out/first"; ninja -C "$out" -t targets all | grep -oE '^[^:]+\.o:' | tr -d : | tr '\n' '\0' | xargs -0 ninja -C "$out" ${NINJA_FLAGS:-} > "$out/ninja.log" 2>&1 || { grep -E "error:|FAILED:" "$out/ninja.log" | sort -u | cut -c1-300 | head -100; exit 1; }; }
python3 "$here/stand_ins.py" "$out" "$out/stand_ins" "$deps/fmod/inc"
configure "$out/stand_ins"
ninja -C "$out" ${NINJA_FLAGS:-} barony > "$out/ninja.log" 2>&1 || { grep -vE "warning|note:" "$out/ninja.log" | tail -40; exit 1; }
find "$out" -maxdepth 4 \( -name barony -o -name Barony \) -type f | head -1
