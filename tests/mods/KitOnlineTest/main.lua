-- Kit Online Test: KitTest's features on the JOINER, a kitonline:shadow (its race comes from the class's default_race).
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 KitOnlineTest -- --class kitonline:shadow --probe kit
--   tests/KitOnlineTest/check_log.sh <joiner folder>/mp_KitOnlineTest.log
-- The host sets everything; the joiner's own machine answers "ask", and its probe line says what it drew and felt.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local answer, picked, foe, me, mx, my, px, py = nil, nil, nil, nil, nil, nil, nil, nil
local plain, plainGap, fastGap, press, killers, now = 0, 0, 0, nil, {}, 0
local function ask() answer = nil; sam_send_packet(J, "ask", tostring(me)) end
local function has(name) for _, it in ipairs(sam_get_inventory(J) or {}) do if it.name == name then return it end end end
local function exp() return sam_get_stat(J, "EXP") + 100 * sam_get_stat(J, "LVL") end
local function dummy(hp)
	local uid = sam_spawn_monster(mx, my, "goblin")
	sam_apply_monster_effect(uid, "PARALYZED", 100000)
	sam_set_monster_stat(uid, "MAXHP", hp); sam_set_monster_stat(uid, "HP", hp)
	return uid
end
-- The usual time between two swings, not their number: a lost message stops the joiner for seconds, which is one long gap.
local function attackFor(ticks, speed, done) press = { left = ticks, done = done, gaps = {} }; sam_set_attack_speed(J, speed); ask() end
local function rested() return not press end
-- Calls sent with a floor change can be lost with it; S.A.M asks for them again after 5 seconds. So: ask until it is right.
local NEXT, asked = "1.0,1.0,1.0,Tooth", 0
local function settled()
	if answer and answer ~= NEXT then sam_log("  not yet: " .. answer .. " at " .. asked); ask() end
	asked = asked + 1
	return answer == NEXT
end

local stage, wait, ready, xp0 = 0, nil, nil, nil   -- a stage: what it does, how long to wait at most, what it waits for
local stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		me = sam_get_player_uid(J)
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		check("the joiner's class brought its race", sam_get_race(J) == "kitonline:golem", sam_get_race(J))
		check("speed", sam_set_attack_speed(J, 2) and sam_get_attack_speed(J) == 2)
		check("weight", sam_set_worn_weight(J, 0) and sam_get_worn_weight(J) == 0)
		check("size", sam_set_body_scale(me, 1.5) and sam_get_body_scale(me) == 1.5)
		check("a menu entry on the joiner's screen", sam_set_item_action("GEM_ROCK", "Consume", J) == true)
		px, py = sam_get_position(me); px, py = math.floor(px), math.floor(py)
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			if not mx and sam_is_spawnable(px + d[1], py + d[2]) then mx, my = px + d[1], py + d[2] end
		end
		foe = sam_spawn_monster(mx, my, "kitonline:servant")
		sam_apply_monster_effect(foe, "PARALYZED", 100000)
		local f = has("kitonline:fang")
		check("the joiner's fang is renamed", f and sam_customize_item(f.uid, { name = "Tooth", tooltip = "+1 bite" }) == true, f and f.uid)
	end, 60 },
	{ function() ask() end, 1500, function() return answer and picked end },
	{ function()
		check("the joiner's game knows all of it", answer == "2.0,0.0,1.5,Tooth", answer)
		check("the joiner's menu pick reached the host", picked and picked.player == J and picked.item_name == "gem_rock" and picked.action == "Consume", picked and picked.player)
		local it = picked and sam_get_item(picked.item_uid)
		local r = has("gem_rock")
		check("and names the joiner's rock", it and it.type == sam_item_id("GEM_ROCK") and r and r.uid == picked.item_uid, it and it.type)
		sam_remove_entity(foe)
		foe = dummy(20)
		xp0 = exp()
		sam_deal_damage(foe, 5000, J)
	end, 20 },
	{ function()
		check("a script's kill for the joiner is the joiner's, with XP", exp() > xp0 and killers[foe] == me, xp0 .. " -> " .. exp() .. ", killer " .. tostring(killers[foe]) .. " me " .. tostring(me))
		foe = dummy(30000)
		sam_set_facing(J, math.atan(my - py, mx - px))
		attackFor(400, 1, function(n, gap) plain, plainGap = n, gap end)
	end, 2100, rested },
	{ function() attackFor(400, 2, function(_, gap) fastGap = gap end) end, 2100, rested },
	{ function()
		check("the joiner swings", plain >= 4, plain)
		check("and more often at twice the speed", fastGap > 0 and fastGap * 1.3 < plainGap, plainGap .. " -> " .. fastGap .. " ticks between two")
		sam_set_worn_weight(J, 1); sam_set_attack_speed(J, 1)
		sam_travel_to_level(1)
	end },
	{ function() me = sam_get_player_uid(J); ask() end, 1500, settled },
	{ function()
		check("next floor: the size is gone, the name is not", answer == NEXT, tostring(answer) .. " after " .. asked .. " ticks")
		sam_log(string.format("KIT ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then
			local f
			for _, it in ipairs(sam_get_inventory(J)) do if it.name == "kitonline:fang" and sam_get_item_name(it.uid) == "Tooth" then f = "Tooth" end end
			sam_send_packet(0, "answer", string.format("%.1f,%.1f,%.1f,%s", sam_get_attack_speed(J), sam_get_worn_weight(J), sam_get_body_scale(math.tointeger(tonumber(e.payload))), tostring(f)))
		elseif e.tag == "over" and not sam_is_host() then sam_test_done(1, 0)   -- the verdict is the host's
		elseif sam_is_host() and e.tag == "answer" then answer = tostring(e.payload) end
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 50
	elseif e.name == "game.on_level_entered" and e.player == J and stage > 5 then wait = 150
	elseif e.name == "player.on_attack_start" and e.player == J and press and answer then
		if press.last then press.gaps[#press.gaps + 1] = now - press.last end
		press.last = now
	elseif e.name == "player.on_item_action" then picked = e
	elseif e.name == "on_monster_died" then killers[e.monster_uid] = e.killer_uid end
end

function on_tick()
	now = now + 1
	if stage == 0 or not wait or not stages[stage] then return end
	if press and answer then   -- the answer comes after the new speed got there
		press.left = press.left - 1
		if press.left % 8 == 0 then sam_press_input(J, "Attack", 3) end
		if press.left <= 0 and #press.gaps >= 5 or press.left <= -1600 then
			local p = press; press = nil; table.sort(p.gaps)
			p.done(#p.gaps, p.gaps[(#p.gaps + 1) // 2] or 0)
		end
	end
	wait = wait - 1
	if wait > 0 and not (ready and ready()) then return end
	local s = stages[stage]
	stage, wait, ready = stage + 1, s[2], s[3]
	s[1]()
end
