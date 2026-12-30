#!/usr/bin/env bash
# The one Release build, from PowerShell, with the linker's map next to the exe: prints errors, or the exe line and the Steam check.
# The game is built first and alone: the editor would write its own map over the game's.
R="$(cd "$(dirname "$0")/../../.." && pwd)"; W="$(cygpath -w "$R")"; L="$R/Barony/build-steam/build.log"
powershell.exe -NoProfile -Command "\$env:_LINK_ = '/MAP:$W\\Barony\\build-steam\\Release\\barony.map'; Set-Location '$W'; cmake -S Barony -B Barony/build-steam 2>&1 | Out-Null; cmake --build Barony/build-steam --config Release --target barony 2>&1 | Out-File -Encoding utf8 '$(cygpath -w "$L")'; if (\$LASTEXITCODE) { exit \$LASTEXITCODE }; Remove-Item Env:_LINK_; cmake --build Barony/build-steam --config Release 2>&1 | Out-File -Append -Encoding utf8 '$(cygpath -w "$L")'; exit \$LASTEXITCODE"; c=$?
grep -E "error C|error LNK|warning C4(700|701|703)" "$L" | sort -u | cut -c1-260 | head -20
echo "build exit $c, steam $(grep -c -a steam_api64.dll "$R/Barony/build-steam/Release/barony.exe")"; exit $c
