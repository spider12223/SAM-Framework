-- Usable Online Test: the joiner reads the prompt, uses the thing, and the host hears it, on two floors.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 UsableOnlineTest -- --probe screen

local J = 1
sam_register_behavior("bench", function(uid) end)
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local screen, newest, used = {}, {}, {}
local bench, dir, aiming = nil, nil, nil
local stage, wait = 0, nil

local function place(prompt)
	local me = sam_get_player_uid(J)
	local px, py = sam_get_position(me)
	bench = nil
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		if not bench and sam_can_stand(me, px + d[1], py + d[2]) then
			dir = d
			bench = sam_spawn_entity(px + d[1], py + d[2], "usableonline:bench", "273")
			sam_set_facing(J, math.atan(d[2], d[1]))
		end
	end
	check("a thing is made beside the joiner", bench ~= nil and sam_set_usable(bench, prompt) == true, bench)
	used = {}
	aiming = 400
end

local stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		sam_set_damage_immune(sam_get_player_uid(J), true)
		place("Work at the bench")
	end, 150 },
	{ function()
		check("the joiner reads the prompt", screen["prompt"] == "Work at the bench", screen["prompt"])
		check("the joiner's Use reaches the host", #used == 1 and used[1].player == J and used[1].uid == bench and used[1].target == "usable", #used)
		sam_set_usable(bench)
	end, 100 },
	{ function()
		check("taken back, the prompt is gone from the joiner's screen", screen["prompt"] ~= "Work at the bench", screen["prompt"])
		used = {}
		sam_press_input(J, "Use", 10)
	end, 100 },
	{ function()
		check("and their Use does nothing", #used == 0, #used)
		sam_travel_to_level(1)
	end },
	{ function()
		check("next floor: the joiner reads the new prompt", screen["prompt"] == "Pray at the altar", screen["prompt"])
		check("next floor: the joiner's Use reaches the host", #used == 1 and used[1].player == J and used[1].uid == bench, #used)
		sam_log(string.format("USABLE ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "over" and not sam_is_host() then sam_test_done(1, 0)   -- the verdict is the host's
		elseif sam_is_host() and e.from == J and e.tag == "screen" then
			local n, k, v = tostring(e.payload):match("^(%d+):([^=]+)=(.*)$")
			if not k or tonumber(n) < (newest[k] or 0) then return end   -- an older report, late
			newest[k] = tonumber(n)
			screen[k] = v ~= "gone" and v or nil
		end
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 200
	elseif e.name == "game.on_level_entered" and e.player == J and stage > 4 then
		sam_set_damage_immune(sam_get_player_uid(J), true)
		place("Pray at the altar")
		wait = 250
	elseif e.name == "player.on_use_entity" then used[#used + 1] = { player = e.player, uid = e.uid, target = e.target }
	end
end

function on_tick()
	if aiming then
		aiming = aiming - 1
		if screen["aim"] == tostring(bench) then aiming, wait = nil, 100; sam_press_input(J, "Use", 10)
		elseif aiming <= 0 then sam_log("the joiner never aimed at it (" .. tostring(screen["aim"]) .. ")"); aiming = nil
		else return end   -- the checks come after the joiner has seen it: with lost messages that takes longer
	end
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
