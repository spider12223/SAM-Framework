-- Names that do not exist must be named in the log, and nothing else. check_log.sh reads it.
-- sam_in_a_comment(1) is not a call.
--[[ neither is sam_in_a_block_comment(1),
     nor "player.on_spel_cast" ]]
local text = "sam_in_a_string(1)"
function sam_my_own() return 1 end

local function never_run()
	sam_grant_itm(0, "TORCH", 0, 0, 1)
	sam_completely_made_up_thing_nobody_has(1)
	sam_get_leader(1)
	if sam_from_the_future then sam_from_the_future(1) end   -- tested first, so the mod knows
end

function on_event(e)
	if e.name == "player.on_spel_cast" then never_run() end
	if e.name == "party.on_member_spawned" then never_run() end  -- another mod's own event
	if e.name == "game.on_game_start" then
		sam_log("PASS  the mod still runs, and its own function works (" .. sam_my_own() .. ")")
		sam_log("PROBLEMS RESULT: 1 passed, 0 FAILED")
		sam_test_done(1, 0)
	end
end
