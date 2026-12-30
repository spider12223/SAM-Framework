#!/usr/bin/env bash
# Reads the sam_log.txt a PartyFixTest run kept (run with --probe allygive) and checks the script's own
# result and the ally give probe's line from sam_test.cpp.
#
#   bash tools/run_mod_test.sh PartyFixTest --probe allygive --timeout 240 --keep-log /tmp/pf.log
#   bash tests/PartyFixTest/check_log.sh /tmp/pf.log
#
# The probe plays a player's half of a give to an ally from another machine on player 0. The item must be
# off the player at once: on the exe that queued the destroy, the whole stack is "still there".
LOG="${1:?usage: check_log.sh <kept sam_log.txt>}"
[ -f "$LOG" ] || { echo "no such log: $LOG" >&2; exit 64; }
pass=0; fail=0
want() {   # want <description> <extended regex>
	if grep -Eq -- "$2" "$LOG"; then pass=$((pass+1)); echo "PASS  $1"; else fail=$((fail+1)); echo "FAIL  $1   (no line matches: $2)"; fi
}

want "SCRIPT: every check in main.lua passed" "PARTYFIX RESULT: [0-9]+ passed, 0 FAILED"
want "GIVE: a whole stack leaves the player at once, part of one leaves its count at once" \
     "Ally give probe: whole stack gone at once, part of a stack 3 of 5 left at once\."

echo "PARTYFIX CHECK: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
