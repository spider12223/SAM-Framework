#!/usr/bin/env bash
# build_mac.sh <out>: one program for Apple Silicon and Intel, <out>/barony-macos, and <out>/libs with what it needs to be tried
# without the game. Run it next to the folders SAM-Framework, Barony and deps (see build.sh).
#
# Barony.app brings SDL, FMOD and Steam in Contents/Frameworks, and S.A.M uses those. It is linked against SDL versions
# from the time Barony's own Mac project was made, so it asks for nothing newer. PhysicsFS and libpng are built in.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; top="$PWD"; out="$(mkdir -p "$1/libs" && cd "$1" && pwd)"; w="$top/mac"; mkdir -p "$w/frameworks"
export DEPS="$top/deps"
framework() { # name, project, version
	[ -d "$w/frameworks/$1.framework" ] && return 0
	curl -fsSL --retry 3 -o "$w/$1.dmg" "https://github.com/libsdl-org/$2/releases/download/release-$3/$1-$3.dmg"
	hdiutil attach -quiet -nobrowse -mountpoint "$w/$1.mnt" "$w/$1.dmg"; cp -R "$w/$1.mnt/$1.framework" "$w/frameworks/"; hdiutil detach -quiet "$w/$1.mnt"
}
framework SDL2 SDL 2.24.2; framework SDL2_image SDL_image 2.6.2; framework SDL2_net SDL_net 2.2.0; framework SDL2_ttf SDL_ttf 2.20.1
[ -d "$w/rapidjson" ] || { curl -fsSL --retry 3 https://github.com/Tencent/rapidjson/archive/refs/heads/master.tar.gz | tar -xz -C "$w"; mv "$w/rapidjson-master" "$w/rapidjson"; }
[ -d "$w/libpng" ] || { curl -fsSL --retry 3 https://github.com/pnggroup/libpng/archive/refs/tags/v1.6.43.tar.gz | tar -xz -C "$w"; mv "$w/libpng-1.6.43" "$w/libpng"; }

for arch in arm64 x86_64; do
	[ $arch = arm64 ] && min=11.0 || min=10.15
	export MACOSX_DEPLOYMENT_TARGET=$min; flags="-DCMAKE_OSX_ARCHITECTURES=$arch -DCMAKE_OSX_DEPLOYMENT_TARGET=$min -DCMAKE_POLICY_VERSION_MINIMUM=3.5"
	d="$w/$arch"; mkdir -p "$d"
	[ -f "$d/physfs/lib/libphysfs.a" ] || SAM_CMAKE="$flags" bash "$here/physfs.sh" "$d/physfs"
	[ -f "$d/png/lib/libpng.a" ] || { cmake -S "$w/libpng" -B "$d/png-build" -DCMAKE_BUILD_TYPE=Release $flags -DPNG_SHARED=OFF -DPNG_TESTS=OFF -DPNG_TOOLS=OFF -DPNG_EXECUTABLES=OFF \
		-DPNG_HARDWARE_OPTIMIZATIONS=OFF -DCMAKE_INSTALL_PREFIX="$d/png" -DCMAKE_INSTALL_LIBDIR=lib > "$d/png.log" 2>&1 && cmake --build "$d/png-build" --target install >> "$d/png.log" 2>&1 || { tail -30 "$d/png.log"; exit 1; }; }
	export CFLAGS="-arch $arch" CXXFLAGS="-F$w/frameworks -arch $arch" OBJCXXFLAGS="-F$w/frameworks -arch $arch" LDFLAGS="-F$w/frameworks -arch $arch"
	CC="cc -arch $arch" SAM_ARCHS="-arch $arch" PHYSFSDIR="$d/physfs" SAM_CMAKE="$flags -DCMAKE_C_COMPILER=cc -DCMAKE_CXX_COMPILER=c++ -DCMAKE_FRAMEWORK_PATH=$w/frameworks -DCMAKE_FIND_FRAMEWORK=FIRST -DRAPID_JSON_INCLUDE_DIR=$w/rapidjson/include \
		-DPNG_PNG_INCLUDE_DIR=$d/png/include -DPNG_LIBRARY=$d/png/lib/libpng.a -DPHYSFS_INCLUDE_DIR=$d/physfs/include -DPHYSFS_LIBRARY=$d/physfs/lib/libphysfs.a" bash "$here/build.sh" "$d/game" "$top/Barony"
	unset CFLAGS CXXFLAGS OBJCXXFLAGS LDFLAGS
done
lipo -create "$w/arm64/game/barony" "$w/x86_64/game/barony" -output "$out/barony-macos"
for l in libfmod libsteam_api; do lipo -create "$w/arm64/game/stand_ins/$l.dylib" "$w/x86_64/game/stand_ins/$l.dylib" -output "$out/libs/$l.dylib"; done
python3 "$here/any_version.py" "$out/barony-macos"
strip -x "$out/barony-macos"; codesign --force --sign - "$out/barony-macos"
cp -R "$w/frameworks/"*.framework "$out/libs/"; lipo -info "$out/barony-macos"; otool -L "$out/barony-macos"
# Only the system's own libraries and the ones in the app, or a player's Mac will not start it.
bad="$(otool -L "$out/barony-macos" | grep '^\t' | grep -vE '@rpath/(SDL2|libfmod|libsteam_api)|/usr/lib/|/System/Library/' || true)"; [ -z "$bad" ] || { echo "a player does not have: $bad"; exit 1; }
