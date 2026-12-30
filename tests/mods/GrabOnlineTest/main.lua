-- Grab Online Test: the joiner and the host each carry a creature and throw it. Does each machine see it in the right
-- hands while they walk, in the air, and in the same place on the floor afterwards?
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 GrabOnlineTest     (-samtestprobe=hands on both)
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function wait(n, ready) for _ = 1, n do coroutine.yield(); if ready and ready() then return true end end return not ready end

local X, Y
local R = 8
local function room()
	local l = sam_get_level_info()
	X, Y = l.width // 2, l.height // 2
	local under = sam_get_tile(sam_get_position(sam_get_player_uid(0)))
	repeat
		local gone = 0
		for _, uid in ipairs(sam_find_entities(X, Y, R + 2, "any")) do
			local kind = sam_get_entity_type(uid)
			if kind ~= "player" and (kind ~= "other" or not sam_get_entity_flag(uid, "PASSABLE")) and sam_remove_entity(uid) then gone = gone + 1 end
		end
		wait(2)
	until gone == 0
	for x = X - R - 1, X + R + 1 do for y = Y - R - 1, Y + R + 1 do
		local edge = math.abs(x - X) > R or math.abs(y - Y) > R
		sam_set_tile(x, y, 0, under.floor); sam_set_tile(x, y, 2, 0)   -- no ceiling: a throw goes high
		sam_set_tile(x, y, 1, edge and under.floor or 0)
	end end
end
local function creature(x, y)
	local uid = sam_spawn_monster(x, y, "goblin")
	sam_set_monster_stat(uid, "MAXHP", 5000); sam_set_monster_stat(uid, "HP", 5000)
	sam_apply_monster_effect(uid, "PARALYZED", 6000)
	sam_set_position(uid, x, y)
	return uid
end

-- What this machine sees of a creature and its carrier: who holds it, how far it is from them, where it is, whether it
-- is in the way. Its height comes from the probe a moment later.
local function sight(player, uid)
	local me = sam_get_player_uid(player)
	local x, y = sam_get_position_precise(uid)
	local d = me and sam_get_distance(me, uid)
	return string.format("%d %.3f %.3f %.3f %d", sam_get_carried_creature(me) or 0, d or -1, (x or -1) / 16, (y or -1) / 16, sam_get_entity_flag(uid, "PASSABLE") and 1 or 0)
end
local told, height, thrown
local function ask(tag, what) told = nil; sam_send_packet(J, tag, what); wait(400, function() return told end); return told or "" end
local function theirs(player, uid)
	local n = {}
	for v in ask("see", player .. " " .. uid):gmatch("%S+") do n[#n + 1] = tonumber(v) end
	return { held = n[1] or -1, far = n[2] or -1, x = n[3] or -1, y = n[4] or -1, passable = n[5] == 1 }
end
local function theirHeight(uid, want)   -- in tiles; the picture follows in real time, a test runs faster
	local h
	for _ = 1, 60 do h = tonumber(ask("height", tostring(uid)):match("^%S+ %S+ %S+ (%S+)") or -99) / 16; if math.abs(h - want) < 0.02 then break end end
	return h
end
local function near(a, b, by) return math.abs(a - b) <= by end

local function carryAndThrow(player, who, y)
	local me, uid = sam_get_player_uid(player), creature(X, y)
	sam_set_position(me, X - 6, y); wait(60); sam_set_facing(player, 0); wait(30)
	check(who .. " picks it up", sam_carry_creature(me, uid), "")
	wait(100)
	local t = theirs(player, uid)
	check("the joiner sees it in " .. who .. "'s hands", t.held == uid and near(t.far, 0.8, 0.05) and t.passable, t.held .. " " .. t.far)
	local h = theirHeight(uid, 0.3)
	check("and off the floor", near(h, 0.3, 0.02), h)
	local worst, here = 0, 0   -- a quarter of a tile is two or three ticks of walking
	sam_hold_input(player, "Move Forward")
	for _ = 1, 8 do
		wait(10); t = theirs(player, uid)
		worst = math.max(worst, math.abs(t.far - 0.8)); here = math.max(here, math.abs(sam_get_distance(me, uid) - 0.8))
	end
	sam_release_input(player, "Move Forward")
	local walked = sam_get_position_precise(me) / 16 - (X - 5.5)
	check(who .. " walks and it stays in the hands on both machines", walked > 0.5 and worst < 0.25 and here < 0.25, string.format("walked %.2f, joiner %.3f, host %.3f", walked, worst, here))
	sam_set_position(me, X - 6, y); wait(60); sam_set_facing(player, 0); wait(60)
	thrown = nil
	check(who .. " throws it", sam_throw_creature(uid, 0, 10), "")
	wait(200, function() return thrown end); wait(150)
	local x, yy = sam_get_position_precise(uid); x, yy = x / 16, yy / 16
	t = theirs(player, uid)
	check("both machines agree where it landed", thrown and near(x, X - 5.5 + 0.8 + 7.4, 0.4) and near(t.x, x, 0.1) and near(t.y, yy, 0.1), string.format("%.2f %.2f | %.2f %.2f", x - X, yy - y, t.x - X, t.y - y))
	h = theirHeight(uid, 0)
	check("on the floor, solid, in nobody's hands", near(h, 0, 0.02) and not t.passable and t.held == 0, h .. " " .. tostring(t.passable) .. " " .. t.held)
	sam_remove_entity(uid)
end

local function run()
	room()
	for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
	carryAndThrow(J, "the joiner", Y - 3)
	carryAndThrow(0, "the host", Y + 3)
	check("the joiner may not do it alone", ask("alone", tostring(creature(X, Y))) == "false", told)
	sam_log(string.format("GRAB ONLINE RESULT: %d passed, %d FAILED", pass, fail))
	sam_send_packet(J, "over", ""); wait(50)
	sam_test_done(pass, fail)
end

local co
function on_event(e)
	if e.name == "world.on_creature_landed" then thrown = e.uid
	elseif e.name == "on_packet" then
		if e.tag == "see" then local p, uid = e.payload:match("(%d+) (%d+)"); sam_send_packet(0, "told", sight(tonumber(p), tonumber(uid)))
		elseif e.tag == "height" then sam_log("HANDS drawn " .. e.payload)
		elseif e.tag == "drawn" then sam_send_packet(0, "told", e.payload)
		elseif e.tag == "alone" then sam_send_packet(0, "told", tostring(sam_carry_creature(sam_get_player_uid(J), tonumber(e.payload))))
		elseif e.tag == "told" then told = e.payload
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif sam_is_host() and e.name == "game.on_game_start" and not co then
		co = coroutine.create(function() wait(100); run() end)
	end
end
function on_tick()
	if not co or coroutine.status(co) == "dead" then return end
	local ok, why = coroutine.resume(co)
	if not ok then check("the test ran to its end", false, why); sam_test_done(pass, fail) end
end
