#!/usr/bin/env bash
# physfs.sh <folder>: PhysicsFS as a static library, so the program does not depend on the version a system has.
set -eu; to="$(mkdir -p "$1" && cd "$1" && pwd)"; tmp="$(mktemp -d)"; v=3.2.0
curl -fsSL --retry 3 "https://github.com/icculus/physfs/archive/refs/tags/release-$v.tar.gz" | tar -xz -C "$tmp"
cmake -S "$tmp/physfs-release-$v" -B "$tmp/b" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DPHYSFS_BUILD_SHARED=OFF -DPHYSFS_BUILD_TEST=OFF \
	-DPHYSFS_BUILD_DOCS=OFF -DPHYSFS_DISABLE_INSTALL=OFF -DCMAKE_INSTALL_PREFIX="$to" -DCMAKE_INSTALL_LIBDIR=lib ${SAM_CMAKE:-} > "$tmp/log" || { cat "$tmp/log"; exit 1; }
cmake --build "$tmp/b" --target install >> "$tmp/log" 2>&1 || { tail -30 "$tmp/log"; exit 1; }
ls "$to/lib"; rm -rf "$tmp"
