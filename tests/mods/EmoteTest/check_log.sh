#!/usr/bin/env bash
# Reads the sam_log.txt an EmoteTest run kept and checks a race's emote_sounds, for whichever of the three
# test races the run played (the log's "Playing as race" line says which).
#
#   bash tools/run_mod_test.sh EmoteTest --race emotetest:purrkin --class rogue --keep-log /tmp/et.log
#   bash tests/EmoteTest/check_log.sh /tmp/et.log
#
# purrkin: human body, ["purr", "hiss"] (picked at random, so its own-form sample may name either).
# rattlekin: skeleton body, ["purr"]. hushed: goblin body, ["nosuchsound"], which no mod registers: the
# engine must answer "silent" (no noise), never the goblin's own grunt, and say once in the log why.
# Every check fails on an exe without emote_sounds (3.12.2 and before), which logs no "Emote sound" line.
LOG="${1:?usage: check_log.sh <kept sam_log.txt>}"
[ -f "$LOG" ] || { echo "no such log: $LOG" >&2; exit 64; }
pass=0; fail=0
want() {   # want <description> <extended regex>
	if grep -Eq -- "$2" "$LOG"; then pass=$((pass+1)); echo "PASS  $1"; else fail=$((fail+1)); echo "FAIL  $1   (no line matches: $2)"; fi
}
RACE=$(grep -oE "Playing as race emotetest:[a-z]+" "$LOG" | head -1 | sed 's/.*://')
REST="abilities off none, polymorphed none, shapeshifted none, in another body none\."
case "$RACE" in
	purrkin)
		want "PLAYED: a Use on nothing purred or hissed, a second at once did not, one after the wait did" \
		     "EMOTE RESULT: 3 passed, 0 FAILED \(race emotetest:purrkin"
		want "RULE: the race's sound only in its own form; the body's noise otherwise" \
		     "Emote sound for player 1: own form 'emotetest:(purr|hiss)', $REST"
		;;
	rattlekin)
		want "PLAYED: on the skeleton body the race's sound plays, and waits five seconds, not one" \
		     "EMOTE RESULT: 3 passed, 0 FAILED \(race emotetest:rattlekin"
		want "RULE: the race's sound in its own form on the skeleton body; the body's noise otherwise" \
		     "Emote sound for player 1: own form 'emotetest:purr', $REST"
		;;
	hushed)
		want "PLAYED: none of the mod's sounds" "EMOTE RESULT: 1 passed, 0 FAILED \(race emotetest:hushed"
		want "SILENT: an unregistered sound is no noise at all, not the goblin's grunt" \
		     "Emote sound for player 1: own form silent, $REST"
		want "WARNED: the log names the sound no mod registers" \
		     "Race 'emotetest:hushed' lists \"emotetest:nosuchsound\" under emote_sounds, but no loaded mod registers that sound"
		;;
	*)
		fail=$((fail+1)); echo "FAIL  the log is from a run as one of the test's races (found: '$RACE')";;
esac
echo "EMOTE CHECK ($RACE): $pass passed, $fail failed"
[ "$fail" -eq 0 ]
