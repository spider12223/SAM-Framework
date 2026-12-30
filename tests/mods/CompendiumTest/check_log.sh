#!/usr/bin/env bash
# Reads the sam_log.txt a CompendiumTest run kept, and the compendium save the game wrote on the way out,
# and checks the compendium pages of custom races.
#
#   touch /tmp/ct.start
#   bash tools/run_mod_test.sh CompendiumTest --race comptest:full --class rogue --keep-log /tmp/ct.log
#   bash tests/CompendiumTest/check_log.sh /tmp/ct.log /tmp/ct.start
#
# The marker touched before the run lets the save check know the game wrote its compendium save during
# this run (on the way out), when the pages were in the unlocks it saves. BARONY_DIR, as for the runner,
# says where the game is.
#
# Every expectation is worked out from the four race files and the game's own compendium files
# (monsters.json for bodies and resistances, contents_monsters.json for the lists, the monster_models
# poses for parts and positions, models.txt for file names), not copied from a run. Each fails on the
# 3.10.1 exe, which builds no pages and writes none of these lines.
LOG="${1:?usage: check_log.sh <kept sam_log.txt> <file touched before the run>}"
START="${2:?usage: check_log.sh <kept sam_log.txt> <file touched before the run>}"
SAVE="${BARONY_DIR:-/c/Program Files (x86)/Steam/steamapps/common/Barony}/savegames/compendium_progress.json"
[ -f "$LOG" ] || { echo "no such log: $LOG" >&2; exit 64; }
[ -f "$START" ] || { echo "no such marker: $START" >&2; exit 64; }
pass=0; fail=0
want() {   # want <description> <extended regex>
	if grep -Eq -- "$2" "$LOG"; then pass=$((pass+1)); echo "PASS  $1"; else fail=$((fail+1)); echo "FAIL  $1   (no line matches: $2)"; fi
}

# ---- the lists: built twice, so a second build that added instead of replacing shows as two headings ----
# The game's by-kind list has 65 entries ending with EARTH SPRITE; 1 heading and 7 pages make 73.
want "LIST: one heading, then the seven pages in the order the mod lists them, 73 entries" \
     "Compendium default list: 1 custom race heading\(s\), 7 race page\(s\): 'FULL TEST' after '    CUSTOM RACES'; 'PLAIN TEST' after 'FULL TEST'; 'WINGED TEST' after 'PLAIN TEST'; 'SPIDERY TEST' after 'WINGED TEST'; 'CATLIKE TEST' after 'SPIDERY TEST'; 'GREMLINISH TEST' after 'CATLIKE TEST'; 'SALAMANDERISH TEST' after 'GREMLINISH TEST'; 73 entries in all\."
# The game's A-Z list has 58 entries; each page goes in front of the first name that sorts after it.
want "A-Z: each page in its place among the game's 58 names, no heading" \
     "Compendium alphabetical list: 0 custom race heading\(s\), 7 race page\(s\): 'CATLIKE TEST' after 'BUGBEAR'; 'FULL TEST' after 'ERUDYCE'; 'GREMLINISH TEST' after 'GOBLIN'; 'PLAIN TEST' after 'ORPHEUS'; 'SALAMANDERISH TEST' after 'REVENANT SKULL'; 'SPIDERY TEST' after 'SPIDER'; 'WINGED TEST' after 'VAMPIRE'; 65 entries in all\."

# ---- the completion figure, taken before and after the pages ----
want "COMPLETION: the pages do not move the Denizens figure" "Denizens ([0-9]+)% complete before them, \1% after\."

# ---- the pages: unlocked and read (4 = UNLOCKED_VISITED), the host body and its resistances ----
want "FULL: read, goblin body, the goblin's resistances" "Compendium page sam:comptest:full: unlock 4, body goblin, resist -1 0 1 1 1 0 -2 \|\|"
want "PLAIN: read, human body, no resistances"           "Compendium page sam:comptest:plain: unlock 4, body human, resist 0 0 0 0 0 0 0 \|\|"
want "WINGED: read, insectoid body and resistances"       "Compendium page sam:comptest:winged: unlock 4, body insectoid, resist 0 -2 2 2 1 0 -1 \|\|"
want "SPIDERY: read, spider body and resistances"         "Compendium page sam:comptest:spidery: unlock 4, body spider, resist 0 1 0 2 1 0 1 \|\|"
want "FULL: the description, a line per newline" \
     "sam:comptest:full: .*\|\| blurb: A goblin body wearing a skeleton\. / The second line is long on purpose, so the page has to wrap it to fit the box\. \|\|"
# In December the game itself calls a gnome an elf (themes/merry).
want "FULL: a line for each thing the race changes, in order" \
     "sam:comptest:full: .*\|\| lines: - Goblin body \| - \+2 STR, -1 DEX, \+10 HP \| - Sees 2 tiles further in the dark \| - Sees 1 tile further sneaking without a light \| - Drinks blood instead of eating \| - Opens tins without a tin opener \| - Knows Light \| - Recruits Rat \| - Allies: Spider \| - Enemies: (Gnome|Elf) \| - Neutral: Kobold$"
# A race with "lore" shows it on the page in place of its description, a line per newline; FULL has no lore
# and shows its description (checked above).
want "CATLIKE: its lore in place of its description, a line per newline" \
     "sam:comptest:catlike:.*\|\| blurb: Territorial and aloof by nature, catfolk live in small clans that do not welcome outsiders\. / Human kings and guilds pay them well to clear dangerous dungeons\. \|\|"
want "PLAIN: only its body line" "sam:comptest:plain: .*\|\| lines: - Human body$"

# ---- the models ----
# goblin1 is the goblin pose with nothing on its body (the others wear a breastpiece); its weapon,
# shield, cloak and helm go. Head at z 0 with focal z -1.75, torso at x -0.25 z 2 (goblin1.json says
# 0.25 / 2.0; the file stores head minus part), legs at x 0.25, y +1 / -1, z 4. The tail hangs off the
# torso 1 back: x -1.25, z 2; its root "top" is the one top voxel of SalamanderMTail.vox, so focal
# -1.25, 0, 2 (worked out from the .vox for RootSwayTest). goblin1 scales its own head and legs 0.99 and
# its arms 1.01; a part keeps the pose's scale unless the race gives one (the torso's 1.25).
# The race's arms hold nothing, so they hang (r = yaw, pitch, roll, all 0) about the turning point the game
# gives an empty hand. goblin1's right arm is straight (focal 0, 0, 2) but raised (yaw 5.01, roll 4.71); its
# left arm is bent, holding something, about 0.75, 0, 1.25 = limbs.txt 0, -0.15, 2 + the game's holding nudge
# 0.75, 0, -0.75 (actplayer.cpp). Empty, the game uses limbs.txt alone: 0.75 back and 0.75 down, so 0, 0, 2.
want "FULL MODEL: the race's six parts in the goblin's slots, torso scaled 1.25, arms hanging, the tail behind the torso" \
     "Compendium model sam:comptest:full: 0:skeleton_head\.vox@\(0\.00,0\.00,0\.00\)f\(0\.00,0\.00,-1\.75\)s0\.99r\(0\.00,0\.00,0\.00\) 1:skeleton_torso\.vox@\(-0\.25,0\.00,2\.00\)f\(0\.00,0\.00,0\.00\)s1\.25r\([^)]*\) 2:skeleton_legright\.vox@\(0\.25,1\.00,4\.00\)f\(0\.00,0\.00,2\.00\)s0\.99r\([^)]*\) 3:skeleton_legleft\.vox@\(0\.25,-1\.00,4\.00\)f\(0\.00,0\.00,2\.00\)s0\.99r\([^)]*\) 4:skeleton_armright\.vox@\(-0\.20,2\.50,0\.50\)f\(0\.00,0\.00,2\.00\)s1\.01r\(0\.00,0\.00,0\.00\) 5:skeleton_armleft\.vox@\(-0\.20,-2\.50,0\.50\)f\(0\.00,0\.00,2\.00\)s1\.01r\(0\.00,0\.00,0\.00\) 6:SalamanderMTail\.vox@\(-1\.25,0\.00,2\.00\)f\(-1\.25,0\.00,2\.00\)s1\.00r\([^)]*\)$"
# The catfolk case: human3 holds both arms bent about 0.75, 0, 0.75 (human limbs.txt 0, +-0.15, 1.5 + the
# holding nudge); a race's own arms hang about 0, 0, 1.5, unturned (the pose raises the right arm, pitch 0.76).
want "CATLIKE MODEL: the race's own arms hang on a human body, about a straight arm's turning point" \
     "Compendium model sam:comptest:catlike: 0:FemaleHead6\.vox@[^ ]* 1:FemaleTorso\.vox@[^ ]* 2:FemaleLegRightBoots\.vox@[^ ]* 3:FemaleLegLeftBoots\.vox@[^ ]* 4:MaleArmRight\.vox@\(-0\.20,2\.50,0\.50\)f\(0\.00,0\.00,1\.50\)s1\.00r\(0\.00,0\.00,0\.00\) 5:MaleArmLeft\.vox@\(-0\.20,-2\.50,0\.50\)f\(0\.00,0\.00,1\.50\)s1\.00r\(0\.00,0\.00,0\.00\)$"
# Entity::setHumanoidLimbOffset turns the gremlin's own torso (1583) about limbs.txt -1.265, 0, 0.75 + 0, 0, 0.5,
# and any other torso about -1.265 + 1.0, 0, 0.75: the pose's -1.265, 0, 1.25 moves by 1.0, 0, -0.5.
want "GREMLINISH MODEL: a torso that is not the gremlin's own turns about the point the game gives it" \
     "Compendium model sam:comptest:gremlinish: 0:GremlinMHead\.vox@[^ ]* 1:skeleton_torso\.vox@\(-0\.25,0\.00,2\.75\)f\(-0\.2[67],0\.00,0\.75\)s1\.05r\(0\.00,0\.00,0\.00\) 2:GremlinMLegRight\.vox@[^ ]* 3:GremlinMLegLeft\.vox@[^ ]* 4:MaleArmBentRightGloves\.vox@[^ ]* 5:MaleArmBentLeftGloves\.vox@[^ ]*$"
# The game pushes the salamander's own feet (models 1554-1559) back 0.5; other legs keep limbs.txt 0, +-0.05, 2.5.
want "SALAMANDERISH MODEL: legs that are not the salamander's own are not pushed back" \
     "Compendium model sam:comptest:salamanderish: 0:SalamanderMHead\.vox@[^ ]* 1:SalamanderTorso\.vox@[^ ]* 2:skeleton_legright\.vox@\(0\.25,1\.00,3\.50\)f\(0\.00,0\.05,2\.50\)s1\.00r\([^)]*\) 3:skeleton_legleft\.vox@\(0\.25,-1\.00,3\.50\)f\(0\.00,-0\.05,2\.50\)s1\.00r\([^)]*\) 4:SalamanderArmRight\.vox@[^ ]* 5:SalamanderArmLeft\.vox@[^ ]* 6:SalamanderMTail\.vox@[^ ]*$"
want "FULL: the page log says 6 parts, all 6 the race's own, 1 extra limb, from pose goblin1" \
     "Compendium page for race \[comptest:full\]: goblin body \(pose goblin1\), 6 parts, 6 of them the race's own, 1 extra limb\(s\)\."
# human3 is the human pose with a bare torso; its bow, quiver strap, cloak and hat go.
want "PLAIN MODEL: the human's own six parts, nothing worn or held" \
     "Compendium model sam:comptest:plain: 0:FemaleHead6\.vox@[^ ]* 1:FemaleTorso\.vox@[^ ]* 2:FemaleLegRightBoots\.vox@[^ ]* 3:FemaleLegLeftBoots\.vox@[^ ]* 4:FemaleArmBentRight\.vox@[^ ]* 5:FemaleArmBentLeft\.vox@[^ ]*$"
# insectoid0: its longbow and quiver strap go, its two wings (parts of its body) stay. The game sets a torso
# that is not the insectoid's own 1 higher (setHumanoidLimbOffset, "wearing armor"; z points down): z 2 becomes 1.
want "WINGED MODEL: the goblin head and a lower torso on, the bow and quiver off, the wings kept" \
     "Compendium model sam:comptest:winged: 0:GoblinHead\.vox@\(0\.00,0\.00,0\.00\)f\(1\.00,0\.00,-1\.75\)[^ ]* 1:skeleton_torso\.vox@\(-0\.25,0\.00,1\.00\)f\(0\.00,0\.00,1\.00\)s1\.01r\([^)]*\) 2:MaleLegRightIronBoots\.vox@[^ ]* 3:MaleLegLeftIronBoots\.vox@[^ ]* 4:insectoidArmRightBent_F\.vox@[^ ]* 5:insectoidArmLeftBent_F\.vox@[^ ]* 6:insectoidWingLeft_F\.vox@[^ ]* 7:insectoidWingRight_F\.vox@[^ ]*$"
# spider0 is 20 parts with no humanoid limb. The game draws a spider player as one model with no limbs
# and no extra limbs (actplayer.cpp: the limb loop is under isHumanoid), so the page keeps the pose as it
# is: the head line is not applied and the stick is not added.
want "SPIDERY MODEL: the spider's 20 parts untouched, nothing added" \
     "Compendium model sam:comptest:spidery: 0:null\.vox@\(0\.00,0\.00,0\.00\)[^ ]* 1:spider_body\.vox@.* 19:spider_shin\.vox@[^ ]*$"
want "SPIDERY: 20 parts, none the race's own, no extra limb" \
     "Compendium page for race \[comptest:spidery\]: spider body \(pose spider0\), 20 parts, 0 of them the race's own, 0 extra limb\(s\)\."
want "SPIDERY: the log says its stick is never drawn on a spider body" \
     "Race \[comptest:spidery\] declares extra_limbs, but a rat/spider player is drawn as one model"
# With the arachnophobia filter on, the game's spider page shows its crab (monsters.json "crab":
# spider_crab.json, 20 parts), and so must a spider-bodied race's; the goblin-bodied page is unchanged.
want "FILTER: a spider-bodied page uses the crab pose with the arachnophobia filter on" \
     "Compendium page for race \[comptest:spidery\]: spider body \(pose spider_crab\), 20 parts, 0 of them the race's own, 0 extra limb\(s\)\."
want "FILTER: and the line before it says the filter was on" \
     "Compendium pages, built as with the arachnophobia filter on:"

# ---- the script's own verdict (the head and tail the player wears in game) ----
want "SCRIPT: the in-game checks all passed" "COMPENDIUMTEST RESULT: [0-9]+ passed, 0 FAILED"

# ---- the compendium save the game wrote on the way out: written during this run, none of the pages in it ----
if [ ! -f "$SAVE" ]; then
	fail=$((fail+1)); echo "FAIL  SAVE: no compendium save at $SAVE"
else
	if [ "$SAVE" -nt "$START" ]; then pass=$((pass+1)); echo "PASS  SAVE: written during this run"; else fail=$((fail+1)); echo "FAIL  SAVE: $SAVE was not written during this run"; fi
	if grep -q '"monsters":{' "$SAVE"; then pass=$((pass+1)); echo "PASS  SAVE: it holds the monster unlocks"; else fail=$((fail+1)); echo "FAIL  SAVE: no monster unlocks in $SAVE"; fi
	if grep -q 'sam:' "$SAVE"; then fail=$((fail+1)); echo "FAIL  SAVE: a race page reached the save ($SAVE)"; else pass=$((pass+1)); echo "PASS  SAVE: no race page in it"; fi
fi

echo "COMPENDIUMTEST LOG CHECK: $pass passed, $fail FAILED"
[ "$fail" -eq 0 ]
