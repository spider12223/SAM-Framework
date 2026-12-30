-- Two players in examples/WaveArena: tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 WaveOnlineTest,WaveArena --probe hands --
local J, pass, fail, clock, answer = 1, 0, 0, 0, nil
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function state()
	local l, h = sam_get_level_info(), 7
	for y = 0, l.height - 1 do for x = 0, l.width - 1 do
		local t = sam_get_tile(x, y)
		h = (h * 31 + t.wall * 1009 + t.floor) % 2147483647
	end end
	return l.map .. " sky " .. l.skybox .. " wall " .. tostring(sam_tile_id("wavearena:temple_wall")) .. " all " .. h
end
function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then sam_send_packet(0, "state", state())
		elseif e.tag == "over" and not sam_is_host() then sam_test_done(1, 0)      -- the verdict is the host's
		elseif e.tag == "state" and sam_is_host() then answer = e.payload end
	end
end
local step, monsters = 0, 0
local function done() sam_send_packet(J, "over", ""); sam_set_timer("done", 25, function() sam_test_done(pass, fail) end); step = -100000 end
function on_tick()
	clock = clock + 1
	if not sam_is_host() or clock % 50 ~= 0 or sam_player_count() < 2 then return end
	step = step + 1
	if step == 4 then
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		sam_log("HANDS over button arenas/arena_temple"); sam_log("HANDS left")
	elseif step > 4 and sam_get_level_info().map == "arena_temple" then
		if answer == state() then
			check("the joiner has the same arena, with the same tiles and sky", true, answer)
			for p = 0, 1 do if sam_get_player_uid(p) then sam_set_damage_immune(sam_get_player_uid(p), true) end end
			step = -1000
		elseif step > 40 then check("the joiner has the same arena, with the same tiles and sky", false, tostring(answer) .. " / " .. state()); done()
		else sam_send_packet(J, "ask", "") end
	elseif step > 40 then check("the party went to the arena", false, sam_get_level_info().map); done()
	elseif step < -900 and step > -5000 then
		monsters = 0
		for _, uid in ipairs(sam_find_entities(12, 12, 40, "monster")) do if sam_is_enemy(uid, sam_get_player_uid(0)) then monsters = monsters + 1 end end
		if monsters > 0 or step == -901 then
			check("the first wave comes, bigger for two", monsters == 5, monsters)
			done()
		end
	end
end
