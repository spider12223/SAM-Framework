-- Town Online Test: does the joiner see it, can the joiner use it, and do both machines stand on the same floor after it?
--
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 TownOnlineTest -- --probe screen
--
-- The joiner's copy of this script answers "ask" with what ITS game has loaded (floor, map, a number for every wall and
-- floor tile, the map's rules); -samtestprobe=screen reports what is on its screen.

local J = 1
local TOWN = "minetown"
local SLOT = "images/ui/HUD/hotbar/HUD_Quickbar_Slot_Box_02.png"
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local screen, newest, answer, asks = {}, {}, {}, {}
local exit, refuse, first, again = nil, true, nil, nil
local stage, wait, aiming, ready = 0, nil, nil, nil

local function layout()
	local l, h = sam_get_level_info(), 7
	for y = 0, l.height - 1 do for x = 0, l.width - 1 do
		local t = sam_get_tile(x, y)
		h = (h * 31 + t.wall * 1009 + t.floor) % 2147483647
	end end
	return h
end
local function state()
	local l, f = sam_get_level_info(), sam_get_map_flags()
	return "floor=" .. l.floor .. ";map=" .. l.map .. ";layout=" .. layout() .. ";dig=" .. tostring(f.no_digging) .. ";hunger=" .. tostring(f.no_hunger)
end
local function same(where)
	local l = sam_get_level_info()
	check(where .. ": the joiner is on the same floor and map", answer.floor == tostring(l.floor) and answer.map == l.map, tostring(answer.floor) .. " " .. tostring(answer.map))
	check(where .. ": with the same walls and floors", answer.layout == tostring(layout()), tostring(answer.layout) .. " / " .. layout())
end
local function ask() answer = {}; sam_send_packet(J, "ask", "") end
-- With lost messages the joiner arrives late, and what S.A.M sent with the floor change comes again after 5 seconds:
-- ask every second until the joiner's game has the floor (and the rule), 15 seconds at most.
local function arrived(rule)
	return function(left)
		if answer.floor == tostring(sam_get_level_info().floor) and answer.map == sam_get_level_info().map
			and (not rule or answer[rule] == "true") then return true end
		if left % 50 == 0 then ask() end
	end
end

-- 0xFF33CC keeps red above blue above green, however dark the picture; the game's own slot has green above blue.
local function pink(rgb)
	local r, g, b = tostring(rgb):match("^(%x%x)(%x%x)(%x%x)$")
	if r then return tonumber(r, 16) > tonumber(b, 16) and tonumber(b, 16) > tonumber(g, 16) end
end

local stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		check("before: no exit label on it", screen["label"] == nil, screen["label"])
		sam_set_ui_color(SLOT, 0xFF33CCFF, J)
		sam_set_map_flag("no_digging")
		local px, py = sam_get_position(sam_get_player_uid(J))
		for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
			if not exit and sam_can_stand(sam_get_player_uid(J), px + d[1], py + d[2]) then
				exit = sam_spawn_exit(math.floor(px) + d[1], math.floor(py) + d[2], { map = TOWN, floor = 1, label = "Go to town" })
				sam_set_facing(J, math.atan(d[2], d[1]))
			end
		end
		check("an exit is made beside the joiner", exit ~= nil, exit)
	end, 120 },
	{ function()
		check("the joiner's action bar turned pink", pink(screen["slot"]) == true, screen["slot"])
		sam_set_ui_color(SLOT, nil, J)
		ask()
		aiming = 300
	end, 100 },
	{ function()
		check("and back", pink(screen["slot"]) == false, screen["slot"])
		check("the joiner's game has the new map rule, and only that one", answer.dig == "true" and answer.hunger == "false", tostring(answer.dig) .. " " .. tostring(answer.hunger))
		check("the joiner reads the exit's label", screen["label"] == "Go to town", screen["label"])
		check("the joiner's Use asked the mod", #asks > 0 and asks[1].player == J and asks[1].exit == exit and asks[1].to_map == TOWN and asks[1].to_floor == 1, #asks)
		check("refused, nobody left", sam_get_floor() == 0, sam_get_floor())
		refuse = false
		sam_press_input(J, "Use", 70)
	end },
	{ ask, 750, arrived() },
	{ function()
		check("the joiner's Use took the party to town", sam_get_level_info().map == TOWN, sam_get_level_info().map)
		same("town")
		check("town: the old floor's rule stayed behind", answer.dig == "false", answer.dig)
		sam_travel_to_level(1)   -- the town is floor 1 as well: the trip a joiner used to ignore
	end },
	{ ask, 750, arrived() },
	{ function()
		same("floor 1")
		first = { layout = layout(), seed = sam_get_map_seed() }
		sam_travel_to_level(2)
	end },
	{ ask, 750, arrived() },
	{ function()
		same("floor 2")
		again = true
		sam_travel_to_level(1, { seed = first.seed })
	end },
	{ ask, 750, arrived("hunger") },
	{ function()
		same("floor 1 again")
		check("it is the floor they left", layout() == first.layout and sam_get_map_seed() == first.seed, layout() .. " / " .. first.layout)
		check("a rule set the moment they came back reached the joiner", answer.hunger == "true", answer.hunger)
		sam_travel_to_level(0)
	end },
	{ ask, 750, arrived() },
	{ function()
		same("floor 0")
		sam_log(string.format("TOWN ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then sam_send_packet(0, "answer", state())
		elseif e.tag == "over" and not sam_is_host() then sam_test_done(1, 0)   -- the verdict is the host's
		elseif sam_is_host() and e.from == J and e.tag == "answer" then
			for k, v in tostring(e.payload):gmatch("([^;=]+)=([^;]*)") do answer[k] = v end
			sam_log("the joiner has: " .. tostring(e.payload))
		elseif sam_is_host() and e.from == J and e.tag == "screen" then
			local n, k, v = tostring(e.payload):match("^(%d+):([^=]+)=(.*)$")
			if not k or tonumber(n) < (newest[k] or 0) then return end   -- an older report, late
			newest[k] = tonumber(n)
			screen[k] = v ~= "gone" and v or nil
		end
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 200
	elseif e.name == "game.on_level_entered" and e.player == 0 then
		wait = 150
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		if again and e.floor == 1 then sam_set_map_flag("no_hunger") end
	elseif e.name == "player.on_before_exit" then
		asks[#asks + 1] = { player = e.player, exit = e.exit_uid, to_map = e.to_map, to_floor = e.to_floor }
		if refuse then return false end
	end
end

function on_tick()
	if aiming then
		aiming = aiming - 1
		if screen["aim"] == tostring(exit) then aiming = nil; sam_press_input(J, "Use", 70)
		elseif aiming > 0 then return
		else sam_log("the joiner never aimed at the exit (" .. tostring(screen["aim"]) .. ")"); aiming = nil end
	end
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 and not (ready and ready(wait)) then return end
	local s = stages[stage]
	stage, wait, ready = stage + 1, s[2], s[3]
	s[1]()
end
