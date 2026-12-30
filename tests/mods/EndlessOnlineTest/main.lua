-- Endless Online Test: examples/EndlessMode with two players. The joiner uses the ways out and gets the question; the
-- joiner's copy answers "ask" with the floor ITS game has loaded.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 EndlessOnlineTest,EndlessMode --probe hands -- --probe hands
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
-- the joiner's hands: all of a stage's steps go in one packet, and its look says they are done
local steps, asked, seen, parts = {}, false, nil, {}
local function hands(...) for _, s in ipairs({ ... }) do steps[#steps + 1] = s end end
local function send()
	if #steps == 0 then return end
	if steps[#steps] ~= "look" then hands("look") end
	seen, parts, asked = nil, {}, true
	sam_send_packet(J, "hands", table.concat(steps, "\n"))
	steps = {}
end
local mine, answer = nil, {}
local function here() return sam_get_level_info() end
local function all(kind) return sam_find_entities(here().width / 2, here().height / 2, here().width + here().height, kind) end
local function uid(p) return sam_get_player_uid(p) end
local function layout()
	local l, h = here(), 7
	for y = 0, l.height - 1 do for x = 0, l.width - 1 do
		local t = sam_get_tile(x, y)
		h = (h * 31 + t.wall * 1009 + t.floor) % 2147483647
	end end
	return h
end
local function state() return "floor=" .. here().floor .. ";map=" .. here().map .. ";layout=" .. layout() end

local stage, wait, stages, ready = 0, nil, nil, nil
local leaving, side, pressed, plain, clicked = nil, 0, nil, nil, nil
-- brings a way out to the joiner, who presses Use; from another side every two seconds until something happens
local function leave()
	local px, py = sam_get_position(uid(J))
	for _, kind in ipairs({ "ladder", "portal" }) do
		for _, exit in ipairs(all(kind)) do
			if sam_is_visible(exit) or kind == "portal" and leaving > 1000 then
				if not sam_is_visible(exit) then sam_set_visible(exit, true) end
				for _ = 1, 4 do
					side = side % 4 + 1
					local d = ({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } })[side]
					if sam_can_stand(uid(J), px + d[1], py + d[2]) then
						sam_set_position(exit, px + d[1], py + d[2])
						for _, h in ipairs({ { d[1] * 2, d[2] * 2 }, { d[1] + d[2], d[2] + d[1] }, { d[1] - d[2], d[2] - d[1] } }) do   -- the game wants everybody at the exit
							if sam_can_stand(uid(0), px + h[1], py + h[2]) then sam_set_position(uid(0), px + h[1], py + h[2]); break end
						end
						sam_set_facing(J, math.atan(d[2], d[1]))
						sam_press_input(J, "Use", 60)
						return
					end
				end
			end
		end
	end
end
local function go() leaving, pressed = 0, nil end
local function strength(floor)
	local px, py = sam_get_position(uid(0))
	for dx = -3, 3 do for dy = -3, 3 do
		if sam_is_spawnable(math.floor(px) + dx, math.floor(py) + dy) then
			local rat = sam_spawn_monster(math.floor(px) + dx, math.floor(py) + dy, "rat")
			if rat then
				local health = sam_get_monster_stat(rat, "MAXHP")
				sam_kill_monster(rat)
				if not floor then plain = health else check("floor " .. floor .. ": monsters are stronger", health == math.floor(plain * (1 + (floor - 35) * 0.05)), health .. " / " .. plain) end
				return
			end
		end
	end end
end
local function same(floor, map)
	check("floor " .. floor .. ": the host is there", here().floor == floor and here().map == map, here().floor .. " " .. here().map)
	check("floor " .. floor .. ": the joiner stands on the same one", answer.floor == tostring(floor) and answer.map == map and answer.layout == tostring(layout()), tostring(answer.floor) .. " " .. tostring(answer.map))
	strength(floor)
end
local function ask() answer = {}; sam_send_packet(J, "ask", "") end
-- With lost messages the joiner arrives late: ask every second until its game has the floor, 15 seconds at most.
local function arrived(left)
	if answer.floor == tostring(here().floor) and answer.map == here().map then return true end
	if left % 50 == 0 then ask() end
end

stages = {
	{ function() check("two players are in the game", sam_player_count() == 2, sam_player_count()); strength(); sam_travel_to_level(35) end },
	{ go },
	{ function()
		check("the joiner used the last portal", pressed and pressed.player == J and pressed.kind == "victory", pressed and pressed.kind)
		hands("look"); mine = nil; sam_log("HANDS look")
	end, 60 },
	{ function()
		check("the question is on the joiner's screen only", (seen or ""):find("Is that enough", 1, true) and mine and not mine:find("Is that enough", 1, true), mine and #mine)
		hands("over button end/deeper", "left")
	end },
	{ ask, 750, arrived },
	{ function() check("the joiner's answer", clicked == J, clicked); same(36, "mine"); go() end },
	{ ask, 750, arrived },
	{ function() same(37, "mine"); sam_travel_to_map("swamptolabyrinth", { floor = 80 }) end },
	{ go },
	{ ask, 750, arrived },
	{ function() same(81, "labyrinth"); sam_travel_to_map("mine", { floor = 249 }) end },
	{ go },
	{ ask, 750, arrived },
	{ function() same(250, "minetoswamp"); go() end },
	{ ask, 750, arrived },
	{ function()
		same(250, "minetoswamp")
		sam_log(string.format("ENDLESS ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then
			if e.tag == "look" then mine = e.payload
			elseif e.tag == "part" then
				local i, n, text = e.payload:match("^(%d+)/(%d+) (.*)$")
				parts[tonumber(i)] = text
				if #parts == tonumber(n) then seen = table.concat(parts); parts = {} end
			elseif e.tag == "answer" then answer = {}; for k, v in e.payload:gmatch("([^;=]+)=([^;]*)") do answer[k] = v end end
		elseif e.tag == "hands" then for step in e.payload:gmatch("[^\n]+") do sam_log("HANDS " .. step) end
		elseif e.tag == "look" then
			local n = math.max(1, math.ceil(#e.payload / 200))
			for i = 1, n do sam_send_packet(0, "part", i .. "/" .. n .. " " .. e.payload:sub(i * 200 - 199, i * 200)) end
		elseif e.tag == "ask" then sam_send_packet(0, "answer", state())
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
		return
	elseif not sam_is_host() then return end
	if e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 100
	elseif e.name == "game.on_level_entered" and e.player == J and stage > 1 then
		wait, leaving = 150, nil
		sam_set_timer("quiet", 50, function()
			for p = 0, 1 do sam_set_damage_immune(uid(p), true) end
			for _, m in ipairs(all("monster")) do if sam_is_enemy(m, uid(0)) then sam_kill_monster(m) end end
		end)
	elseif e.name == "player.on_before_exit" and leaving then
		pressed = pressed or { player = e.player, kind = e.kind }
		if e.kind == "victory" then leaving, wait = nil, 60 end   -- the others lead on by themselves
	elseif e.name == "ui.on_click" and e.mod == "endless" then clicked = e.player end
end

function on_tick()
	if leaving then
		leaving = leaving + 1
		if leaving % 100 == 1 then leave() end
		if leaving > 2500 then check("a way out of floor " .. here().floor, false); leaving, wait = nil, 1 end
	end
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if asked and seen then asked, wait = false, math.max(wait, 20) end
	if wait > (asked and -500 or 0) and not (ready and ready(wait)) then return end   -- a lost packet comes late, ten seconds at most
	local s = stages[stage]
	stage, wait, ready, asked = stage + 1, s[2], s[3], false
	s[1]()
	send()
end
