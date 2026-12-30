#!/usr/bin/env bash
# Reads the sam_log.txt a QuickWinsTest run kept and checks the lines the game must have written.
#
#   bash tools/run_mod_test.sh QuickWinsTest --race quickwins:ratkin --class rogue --keep-log /tmp/qw.log
#   bash QuickWinsTest/check_log.sh /tmp/qw.log
#
# Each expectation is written from what the mod's JSON SHOULD produce, not copied from a run, and each
# fails on the shipped 3.6.0 exe (which has none of these lines), so a pass means the new code ran.
LOG="${1:?usage: check_log.sh <kept sam_log.txt>}"
[ -f "$LOG" ] || { echo "no such log: $LOG" >&2; exit 64; }
pass=0; fail=0
want() {   # want <description> <extended regex>
	if grep -Eq -- "$2" "$LOG"; then pass=$((pass+1)); echo "PASS  $1"; else fail=$((fail+1)); echo "FAIL  $1   (no line matches: $2)"; fi
}
not() {    # not <description> <extended regex>
	if grep -Eq -- "$2" "$LOG"; then fail=$((fail+1)); echo "FAIL  $1   (a line matches: $2)"; else pass=$((pass+1)); echo "PASS  $1"; fi
}

# ---- spell icons (the mod folder is QuickWinsTest, the PNG sits at spells/good.png) ----
want "ICON: a good path is found and logged"            "Spell \[quickwins:icon_good\] custom icon -> .*spells/good\.png"
want "ICON: a missing file is named, with the path looked for" "\[quickwins:icon_missing\] icon 'spells/not_there\.png' was not found \(looked for '.*spells/not_there\.png'\)"
want "ICON: a mods/<folder>/ prefix is accepted with a warning" "\[quickwins:icon_prefixed\] icon 'mods/QuickWinsTest/spells/good\.png' was found from the game folder"
want "ICON: a path that climbs out of the mod is refused"   "Spell \[quickwins:icon_escape\] icon path '\.\./good\.png' escapes the mod folder"
not  "ICON: the escaping path is never used as an icon"     "icon_escape\] custom icon"

# ---- school and learn_requirements, as the game took them ----
want "SCHOOL: mysticism is skill 6, difficulty 40, with its stat and skill requirements" \
     "Built spell_t for Mystic Bolt .*\(school mysticism, skill 6, difficulty 40, learn needs CHR 10, PRO_LEADERSHIP 20\)"
want "SCHOOL: thaumaturgy is skill 4" "Built spell_t for Thaum Bolt .*\(school thaumaturgy, skill 4, difficulty 0\)"
want "SCHOOL: an unknown school is reported"  "/school.*sorcerer|sorcerer.*not a school"
want "SCHOOL: and the spell stays sorcery (skill 7)" "Built spell_t for Typo School .*\(school sorcery, skill 7, difficulty 0\)"
want "REQUIREMENTS: an unknown stat name is reported" "learn_requirements/stats/CHA"
want "REQUIREMENTS: an unknown skill name is reported" "learn_requirements/skills/PRO_LEADERSHP"
want "REQUIREMENTS: the good stat is kept and the typos are dropped" "Built spell_t for Typo Req .*learn needs INT 7\)"
want "REQUIREMENTS: a lone stat requirement is read" "Built spell_t for Gated Bolt .*learn needs CHR 99\)"
not  "REQUIREMENTS: a spell with none says none" "Built spell_t for Open Bolt .*learn needs"

# ---- the race's recruits list ----
want "RECRUITS: a shopkeeper is dropped"  "Race 'quickwins:ratkin' lists 'shopkeeper' under recruits, but it can never be made a follower"
want "RECRUITS: a minotaur is dropped"    "Race 'quickwins:ratkin' lists 'minotaur' under recruits, but it can never be made a follower"
want "RECRUITS: an enemy is dropped"      "Race 'quickwins:ratkin' lists 'goblin' under recruits, but it is also listed under enemies"
want "RECRUITS: what is left is rat and spider" "(Ratkin|Skelkin) allegiance:.*hostile to goblin.*can recruit rat spider$"

# ---- a race's icon (the PNG is borrowed from spells/good.png) ----
want "RACE ICON: a good path is found and logged"          "Race \[quickwins:icon_good\] custom icon -> .*spells/good\.png"
want "RACE ICON: a missing file is named, with the path looked for" "\[quickwins:icon_missing\] icon 'races/not_there\.png' was not found \(looked for '.*races/not_there\.png'\)"
want "RACE ICON: a path that climbs out of the mod is refused" "Race \[quickwins:icon_escape\] icon path '\.\./good\.png' escapes the mod folder"
not  "RACE ICON: the escaping path is never used as an icon"   "icon_escape\] custom icon"
not  "RACE ICON: a race with no icon says nothing about one"  "ratkin\] custom icon"

# ---- the weapon tooltip line ----
want "TOOLTIP: a 25% blade says so, with its effect and 5 seconds" "Item 'quickwins:blade_chance' tooltip on-hit line: 25% chance on hit: \[.+\] for 5s"
want "TOOLTIP: an every-hit blade with a custom effect uses the effect's own 3.5 seconds" "Item 'quickwins:blade_always' tooltip on-hit line: On hit: \[Chill\] for 3\.5s"
want "TOOLTIP: a blade whose chance is 0 gets no line" "Item 'quickwins:blade_never' tooltip on-hit line: \(none"
not  "TOOLTIP: a blade with no on_hit_effect is not mentioned" "blade_plain' tooltip on-hit line"

# ---- the script's own verdict ----
want "SCRIPT: the in-game checks all passed" "QUICKWINS RESULT: [0-9]+ passed, 0 FAILED"

echo "QUICKWINS LOG CHECK: $pass passed, $fail FAILED"
[ "$fail" -eq 0 ]
