#!/usr/bin/env bash
# needs.sh <program>: the Linux version may only need what Steam's environment (sniper: glibc 2.31) and the game bring.
set -eu; bad=0
have="libSDL2-2.0.so.0 libSDL2_image-2.0.so.0 libSDL2_net-2.0.so.0 libSDL2_ttf-2.0.so.0 libsteam_api.so libfmod.so.13 libOpenGL.so.0 libGL.so.1 libGLX.so.0 libstdc++.so.6 libgcc_s.so.1 libm.so.6 libc.so.6 libpthread.so.0 libdl.so.2 ld-linux-x86-64.so.2"
for l in $(readelf -d "$1" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do case " $have " in *" $l "*) ;; *) echo "needs $l, which a player may not have"; bad=1;; esac; done
top="$(objdump -T "$1" | grep -oE 'GLIBC_[0-9.]+' | sort -uV | tail -1)"; echo "needs $top"
[ "$(printf '%s\nGLIBC_2.31\n' "$top" | sort -V | tail -1)" = GLIBC_2.31 ] || { echo "that is newer than Steam's environment has"; bad=1; }
readelf -d "$1" | grep -E 'RPATH|RUNPATH' | grep -q 'ORIGIN' || { echo "does not look for libraries next to itself"; bad=1; }
exit $bad
