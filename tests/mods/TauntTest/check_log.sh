#!/usr/bin/env bash
# Reads the sam_log.txt a TauntTest run kept, and the game's own log.txt from that run, and checks what a
# human and a shopkeeper call a player of a custom race (Whiskerkin, a human body) when they turn on it.
#
#   touch /tmp/tt.start
#   bash tools/run_mod_test.sh TauntTest --race taunttest:whiskerkin --class rogue --keep-log /tmp/tt.log
#   bash tests/TauntTest/check_log.sh /tmp/tt.log /tmp/tt.start
#
# The marker touched before the run proves the game's log.txt is this run's. BARONY_DIR, as for the runner,
# says where the game is.
#
# The taunts are the game's language lines 516 "%s %s! I shall have thy head!", 517 "%s %s! En Guarde!",
# 518 "Thou art mine, %s %s!" and 519 "Prepare thyself, %s %s!" for a human (one at random), and 3243
# "Begone from my shop, %s %s!" for a shopkeeper. The first %s is a one-word insult (4217-4250), the second
# what the player is called. On the 3.12.1 exe, which calls a Whiskerkin "human" and logs no "Taunt name" line,
# the NAME, HUMAN, SHOPKEEPER and NO TAUNT checks fail (2 of 6 pass: the log date and the scene).
LOG="${1:?usage: check_log.sh <kept sam_log.txt> <file touched before the run>}"
START="${2:?usage: check_log.sh <kept sam_log.txt> <file touched before the run>}"
GAMELOG="${BARONY_DIR:-/c/Program Files (x86)/Steam/steamapps/common/Barony}/log.txt"
[ -f "$LOG" ] || { echo "no such log: $LOG" >&2; exit 64; }
[ -f "$START" ] || { echo "no such marker: $START" >&2; exit 64; }
pass=0; fail=0
want() {   # want <description> <extended regex> <file>
	if grep -Eq -- "$2" "$3"; then pass=$((pass+1)); echo "PASS  $1"; else fail=$((fail+1)); echo "FAIL  $1   (no line matches: $2)"; fi
}
reject() { # reject <description> <extended regex> <file>
	if grep -Eq -- "$2" "$3"; then fail=$((fail+1)); echo "FAIL  $1   ($(grep -E -m1 -- "$2" "$3"))"; else pass=$((pass+1)); echo "PASS  $1"; fi
}

if [ "$GAMELOG" -nt "$START" ]; then pass=$((pass+1)); echo "PASS  the game's log.txt was written by this run"
else fail=$((fail+1)); echo "FAIL  the game's log.txt is older than the marker, so it is not this run's"; fi

# ---- the script set the scene: both monsters spawned and turned on the player ----
want "SCENE: the human and the shopkeeper both turned on the player" "TAUNT RESULT: 4 passed, 0 FAILED" "$LOG"

# ---- what the engine calls the player (sam_test.cpp asks getMonsterLocalizedName with the player's stats) ----
# Only the race's own body, with its abilities on, not polymorphed or shapeshifted, gets the race's name; every
# other case keeps the game's word (lines 91 human, 93 goblin).
want "NAME: the race's name only in its own body, abilities on, in its own form" \
     "Taunt name for player 1: own body 'Whiskerkin', abilities off 'human', polymorphed 'human', shapeshifted 'human', as a goblin 'goblin', as the vanilla human race 'human'\." "$LOG"

# ---- the taunts themselves, as the game showed them ----
want "HUMAN: the taunt names the Whiskerkin" \
     "\] ([A-Z][a-z]+ Whiskerkin! (I shall have thy head|En Guarde)!|(Thou art mine|Prepare thyself), [a-z]+ Whiskerkin!)" "$GAMELOG"
# In December the game's own text for 3243 is "You're on my naughty list, %s %s!" (themes/merry).
want "SHOPKEEPER: the taunt names the Whiskerkin" "\] (Begone from my shop|You're on my naughty list), [a-z]+ Whiskerkin!" "$GAMELOG"
reject "NO TAUNT calls the player human" \
       "\] ([A-Z][a-z]+ human! (I shall have thy head|En Guarde)!|(Thou art mine|Prepare thyself|Begone from my shop|You're on my naughty list), [a-z]+ human!)" "$GAMELOG"

echo "TAUNT CHECK: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
