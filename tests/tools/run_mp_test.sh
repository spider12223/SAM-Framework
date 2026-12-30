#!/usr/bin/env bash
# A real two-player game with nobody at the keyboard: one copy hosts a LAN game, the other joins.
#
#   tests/tools/run_mp_test.sh <host game folder> <joiner game folder> <port> <mod> [host args] [-- joiner args]
#
# The args are run_mod_test.sh's own (--floor 1, --modifiers shift, ...). Exit 0 only when both halves pass.
# Each copy needs its own folder with the mod in it. The logs end up in <folder>/mp_<mod>.log.
# To keep the traffic on this PC (and Windows' firewall prompt away), give the copies the loopback
# SDL2_net.dll from tests/tools/loopback_net/make.py; SAMLP_LOSS=10 then loses 10% of it, as the internet can.
# SAMLP_LATE=LVLC:1 loses only the first send of the floor change, which makes Barony drop a joiner's companion.
H="$1"; J="$2"; PORT="$3"; MOD="$4"; shift 4
HA=(); JA=(); side=h
for a in "$@"; do
	if [ "$a" = "--" ]; then side=j; elif [ $side = h ]; then HA+=("$a"); else JA+=("$a"); fi
done
RUN="$(cd "$(dirname "$0")/../../tools" && pwd)/run_mod_test.sh"
export SDL_WINDOW_NO_ACTIVATION_WHEN_SHOWN=1
for g in "$H" "$J"; do
	grep -E '_volume": ' "$g/config/config.json" | grep -qvE ': 0(\.0)?,' && { echo "not muted: $g"; exit 9; }
	rm -f "$g/log.txt"
done
bash "$RUN" "$MOD" --game "$H" --host "$PORT" --keep-log "$H/mp_$MOD.log" "${HA[@]}" > "$H/mp_out.txt" 2>&1 & hp=$!
for _ in $(seq 120); do grep -q "S.A.M test\] lobby open" "$H/log.txt" 2>/dev/null && break; kill -0 $hp 2>/dev/null || break; sleep 0.5; done
bash "$RUN" "$MOD" --game "$J" --join "127.0.0.1:$PORT" --keep-log "$J/mp_$MOD.log" "${JA[@]}" > "$J/mp_out.txt" 2>&1; jc=$?
wait $hp; hc=$?
echo "=== host [$hc]"; tail -n +2 "$H/mp_out.txt"; echo "=== joiner [$jc]"; tail -n +2 "$J/mp_out.txt"
[ $hc -eq 0 ] && [ $jc -eq 0 ]
