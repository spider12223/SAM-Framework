#!/usr/bin/env bash
# install.sh in made-up Steam folders: bash installer/unix/test.sh. Touches nothing but a folder of its own.
set -u; here="$(cd "$(dirname "$0")" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; export HOME="$T/home" SAM_TEST=1; pass=0; fail=0
ok() { if eval "$2"; then pass=$((pass + 1)); echo "PASS  $1"; else fail=$((fail + 1)); echo "FAIL  $1"; echo "$out" | sed 's/^/      /'; fi; }
fill() { head -c 6000000 /dev/zero; echo "$1"; }
mkdir -p "$T/new"; for f in barony.x86_64 barony-macos barony.exe; do fill "S.A.M Framework one" > "$T/new/$f"; done; fill js > "$T/new/typescript.js"
# "is Barony running?" is answered here: no, unless a test says so
mkdir -p "$T/bin"; printf '#!/bin/sh\nexit ${RUNNING:-1}\n' > "$T/bin/pgrep"; chmod 755 "$T/bin/pgrep"; export PATH="$T/bin:$PATH"
go() { out="$(RUNNING=${RUNNING:-1} bash "$here/install.sh" --from "${N:-$T/new}" "$@" 2>&1)"; code=$?; }
S="$HOME/.local/share/Steam/steamapps"; mkdir -p "$S" "$T/second drive/steamapps/common/Barony"; G="$T/second drive/steamapps/common/Barony"

go;                                         ok "no Barony: says so" '[ $code = 1 ] && [[ "$out" == *"was not found"* ]]'
printf '"libraryfolders"\n{\n\t"1"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' "$T/second drive" > "$S/libraryfolders.vdf"
echo original > "$G/barony.x86_64"; chmod 755 "$G/barony.x86_64"
RUNNING=0 go;                               ok "a running game is left alone" '[ $code = 1 ] && [[ "$out" == *"is running"* ]] && [ "$(cat "$G/barony.x86_64")" = original ]'
go;                                         ok "Linux: found on a second drive with a space in its name" '[ $code = 0 ] && cmp -s "$G/barony.x86_64" "$T/new/barony.x86_64"'
                                            ok "the original is kept" '[ "$(cat "$G/barony_vanilla.x86_64")" = original ]'
                                            ok "the program can be started" '[ -x "$G/barony.x86_64" ]'
                                            ok "the TypeScript compiler is where S.A.M looks for it" 'cmp -s "$HOME/.barony/typescript.js" "$T/new/typescript.js"'
mkdir -p "$T/newer"; cp "$T/new/"* "$T/newer/"; fill "S.A.M Framework two" > "$T/newer/barony.x86_64"
N="$T/newer" go;                            ok "an update replaces S.A.M and not the original" '[ $code = 0 ] && cmp -s "$G/barony.x86_64" "$T/newer/barony.x86_64" && [ "$(cat "$G/barony_vanilla.x86_64")" = original ]'
echo "newer original" > "$G/barony.x86_64"
go;                                         ok "after a game update the newer original is kept, and the older one too" '[ $code = 0 ] && [ "$(cat "$G/barony_vanilla.x86_64")" = "newer original" ] && [ "$(cat "$G/barony_vanilla.x86_64.old1")" = original ]'
mkdir -p "$T/bad"; cp "$T/new/"* "$T/bad/"; echo "<html>error</html>" > "$T/bad/barony.x86_64"
N="$T/bad" go;                              ok "a broken download changes nothing" '[ $code = 1 ] && cmp -s "$G/barony.x86_64" "$T/new/barony.x86_64"'
go --uninstall;                             ok "uninstall puts the original back" '[ $code = 0 ] && [ "$(cat "$G/barony.x86_64")" = "newer original" ] && [ ! -e "$G/barony_vanilla.x86_64" ]'
go --uninstall;                             ok "uninstall twice does nothing" '[ $code = 0 ] && [ "$(cat "$G/barony.x86_64")" = "newer original" ]'
P="$T/proton"; mkdir -p "$P"; echo original > "$P/barony.exe"
go --game "$P";                             ok "Proton: the Windows version goes in, with its files beside it" '[ $code = 0 ] && cmp -s "$P/barony.exe" "$T/new/barony.exe" && [ -f "$P/typescript.js" ] && [ "$(cat "$P/barony_vanilla.exe")" = original ]'
mkdir -p "$T/empty"; go --game "$T/empty";  ok "a folder without Barony: says so" '[ $code = 1 ] && [[ "$out" == *"no Barony program"* ]]'
if [ "$(uname)" = Darwin ]; then
	A="$T/mac/Barony.app"; mkdir -p "$A/Contents/MacOS"; cp /bin/echo "$A/Contents/MacOS/Barony"; cp /bin/echo "$T/new/barony-macos"
	printf 'S.A.M Framework' >> "$T/new/barony-macos"; head -c 6000000 /dev/zero >> "$T/new/barony-macos"
	/usr/libexec/PlistBuddy -c 'Add :CFBundleExecutable string Barony' -c 'Add :CFBundleIdentifier string test.barony' "$A/Contents/Info.plist" >/dev/null
	go --game "$T/mac";                     ok "macOS: goes into the app, original kept" '[ -f "$T/mac/barony_vanilla" ] && cmp -s "$T/mac/barony_vanilla" /bin/echo'
fi
echo "$pass passed, $fail failed"; [ $fail = 0 ]
