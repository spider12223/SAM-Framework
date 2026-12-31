#!/usr/bin/env bash
# Installs the S.A.M Framework for Barony on Linux, Steam Deck and macOS:
#
#   curl -fsSL https://github.com/spider12223/SAM-Framework/releases/latest/download/install.sh | bash
#
# It finds your Steam copy of Barony, keeps the original program next to it, and puts S.A.M's in its place. Saves and mods
# are not touched. Run it again to update. To take S.A.M out again, add this at the end of the line:  -s -- --uninstall
#
#   --game DIR    the Barony folder, when it is not found by itself
#   --from DIR    take the files from this folder instead of downloading them
set -eu

URL="https://github.com/spider12223/SAM-Framework/releases/latest/download"
game=""; from=""; undo=""
while [ $# -gt 0 ]; do case "$1" in
	--game) game="$2"; shift 2;; --from) from="$2"; shift 2;; --uninstall) undo=1; shift;;
	*) echo "Unknown option: $1 (there are --game DIR, --from DIR and --uninstall)"; exit 2;;
esac; done

say() { printf '%s\n' "$*"; }
stop() { printf '\nS.A.M was NOT installed: %s\n' "$*" >&2; exit 1; }
is_sam() { [ -f "$1" ] && LC_ALL=C grep -aq "S.A.M Framework" "$1"; }
same() { cmp -s "$1" "$2"; }

# ---- the game
steam_folders() {
	for s in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.steam/root" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam" \
		"$HOME/snap/steam/common/.local/share/Steam" "$HOME/Library/Application Support/Steam"; do
		[ -d "$s/steamapps" ] || continue
		printf '%s\n' "$s"
		# every other drive Steam knows about
		[ -f "$s/steamapps/libraryfolders.vdf" ] && sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$s/steamapps/libraryfolders.vdf"
	done
	return 0
}
if [ -z "$game" ]; then
	while IFS= read -r s; do
		if [ -d "$s/steamapps/common/Barony" ]; then game="$s/steamapps/common/Barony"; break; fi
	done <<EOF
$(steam_folders)
EOF
	[ -n "$game" ] || stop "Barony was not found. Install it in Steam first, or say where it is with --game \"/path/to/Barony\"."
fi
[ -d "$game" ] || stop "there is no folder $game"

# Which version of Barony is in there says which S.A.M it gets.
app=""
if [ -d "$game/Barony.app" ]; then
	app="$game/Barony.app"; name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist" 2>/dev/null || true)"
	program="$app/Contents/MacOS/${name:-Barony}"; original="$game/barony_vanilla"; file="barony-macos"; kind="macOS"; data="$HOME/.barony"
elif [ -f "$game/barony.x86_64" ] || [ -f "$game/barony_vanilla.x86_64" ]; then
	program="$game/barony.x86_64"; original="$game/barony_vanilla.x86_64"; file="barony.x86_64"; kind="Linux"; data="$HOME/.barony"
elif [ -f "$game/barony.exe" ]; then
	program="$game/barony.exe"; original="$game/barony_vanilla.exe"; file="barony.exe"; kind="Windows (through Proton)"; data="$game"
else stop "there is no Barony program in $game"; fi
say "Barony: $game"; say "Version: $kind"

if [ "$(uname)" != "$([ "$kind" = macOS ] && echo Darwin || echo Linux)" ] && [ -z "${SAM_TEST:-}" ]; then stop "this folder holds another system's Barony"; fi
if pgrep -x "$(basename "$program" | cut -c1-15)" >/dev/null 2>&1; then stop "Barony is running. Close it and try again."; fi
[ -w "$(dirname "$program")" ] || stop "you may not write to $(dirname "$program")"

# macOS only starts a program whose signature fits. Changing the program breaks the game's, so the app gets a local one.
sign() { [ -z "$app" ] || { codesign --force --deep --sign - "$app" 2>/dev/null || stop "macOS could not sign the changed app. Verify the game's files in Steam to put the original back."; }; }

# ---- out again
if [ "$undo" ]; then
	is_sam "$program" || { say "S.A.M is not installed here. Nothing to do."; exit 0; }
	[ -f "$original" ] || stop "the original program is gone. Let Steam bring it back: right-click Barony, Properties, Installed Files, Verify."
	mv -f "$original" "$program"; sign
	say ""; say "Done. Barony is the original game again. Your mods and saves are still there."; exit 0
fi

# ---- the files
new="$(mktemp -d)"; trap 'rm -rf "$new"' EXIT
fetch() {
	if [ -n "$from" ]; then cp "$from/$1" "$new/$1" || stop "$1 is not in $from"
	else say "Downloading $1 ..."; curl -fL --retry 3 --progress-bar -o "$new/$1" "$URL/$1" || stop "$1 could not be downloaded. Check your connection and try again."; fi
}
fetch "$file"; fetch typescript.js
# A web page that says "error" is not a program.
is_sam "$new/$file" || stop "the download is not S.A.M. Try again later."
[ "$(wc -c < "$new/$file")" -gt 5000000 ] && [ "$(wc -c < "$new/typescript.js")" -gt 1000000 ] || stop "the download is not complete. Try again."

# ---- the original, once. After an update of the game the program is the original again, and a newer one than the one kept.
if [ -f "$program" ] && ! is_sam "$program"; then
	if [ -f "$original" ] && ! same "$program" "$original"; then
		n=1; while [ -e "$original.old$n" ]; do n=$((n + 1)); done
		mv "$original" "$original.old$n"; say "Barony was updated since. The older original is kept as $(basename "$original").old$n."
	fi
	cp -p "$program" "$original.part"; same "$program" "$original.part" || stop "the original could not be copied (is the disk full?)"
	mv -f "$original.part" "$original"
fi
[ -f "$original" ] || say "Note: there is no copy of the original program. Steam can always bring it back (Verify)."

# ---- in one step each, so that a full disk or a pulled plug leaves a working game
mkdir -p "$data"
cp "$new/$file" "$program.part"; same "$new/$file" "$program.part" || { rm -f "$program.part"; stop "the disk is full"; }
chmod 755 "$program.part"; mv -f "$program.part" "$program"
cp "$new/typescript.js" "$data/typescript.js.part" && mv -f "$data/typescript.js.part" "$data/typescript.js"
sign
say ""; say "Done. Start Barony in Steam. A shield and \"S.A.M Framework\" at the bottom of the main menu mean that it worked."
[ "$kind" = "Windows (through Proton)" ] && say "Mods go into: $game/mods" || say "Mods go into: $data/mods (Workshop mods are found by themselves)"
