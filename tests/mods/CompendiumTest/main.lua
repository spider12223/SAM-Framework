-- CompendiumTest: the compendium pages of custom races.
--
-- A page is built when the compendium opens, which a run with nobody at the keyboard never does, so the
-- test run builds them itself (sam_test.cpp) and writes what each page holds to the log; check_log.sh
-- checks that against numbers worked out from the race files and the game's own compendium files.
-- This script checks the one thing only the running game can say: the player of comptest:full really
-- wears the head and tail the page shows (the game's own skeleton_head.vox, model 229 = models.txt
-- line 230, and SalamanderMTail.vox, model 1563), and ends the run.
--
-- Run: tools/run_mod_test.sh CompendiumTest --race comptest:full --class rogue --keep-log <file>

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then pass = pass + 1; sam_log("PASS  " .. name)
	else fail = fail + 1; sam_log("FAIL  " .. name .. "   (" .. tostring(detail) .. ")") end
end

local wait = nil

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then wait = 30 end
end

function on_tick(e)
	if not wait then return end
	wait = wait - 1
	if wait > 0 then return end
	wait = nil
	local me = sam_get_player_uid(0)
	local head = sam_get_entity_sprite(me)
	local tail = sam_get_limb(me, "extra_1")
	sam_log("PLAYER head " .. tostring(head) .. ", tail " .. tostring(tail and tail.sprite))
	check("the player wears the race's head, skeleton_head.vox (229)", head == 229, head)
	check("the player wears the race's tail, SalamanderMTail.vox (1563)", tail ~= nil and tail.sprite == 1563, tail and tail.sprite)
	sam_log("COMPENDIUMTEST RESULT: " .. pass .. " passed, " .. fail .. " FAILED")
	sam_test_done(pass, fail)
end
