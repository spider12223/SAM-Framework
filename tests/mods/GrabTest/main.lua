-- Grab Test: a creature is picked up, carried, put down and thrown, by a player and by another creature.
--   barony.exe -samtest=GrabTest -samtestfloor=1 -samtestprobe=hands     (the probe says where it is drawn)
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function wait(n, ready) for _ = 1, n do coroutine.yield(); if ready and ready() then return true end end return not ready end

local X, Y, me
local R = 8
local function room()
	local l = sam_get_level_info()
	X, Y = l.width // 2, l.height // 2
	local under = sam_get_tile(sam_get_position(me))
	for _, uid in ipairs(sam_find_entities(X, Y, 60, "monster")) do sam_remove_entity(uid) end
	repeat   -- the doors and gates of the floor that was here; one call finds only so many
		local gone = 0
		for _, uid in ipairs(sam_find_entities(X, Y, R + 2, "any")) do
			local kind = sam_get_entity_type(uid)
			if kind ~= "player" and (kind ~= "other" or not sam_get_entity_flag(uid, "PASSABLE")) and sam_remove_entity(uid) then gone = gone + 1 end
		end
		wait(2)
	until gone == 0
	for x = X - R - 1, X + R + 1 do for y = Y - R - 1, Y + R + 1 do
		local edge = math.abs(x - X) > R or math.abs(y - Y) > R
		sam_set_tile(x, y, 0, under.floor); sam_set_tile(x, y, 2, under.floor)   -- a ceiling: a throw stays below it
		sam_set_tile(x, y, 1, edge and under.floor or 0)
	end end
end
local function clear() for _, uid in ipairs(sam_find_entities(X, Y, 60, "monster")) do sam_remove_entity(uid) end wait(5) end
local function creature(x, y, kind, still)
	local uid = sam_spawn_monster(x, y, kind)
	sam_set_monster_stat(uid, "MAXHP", 5000); sam_set_monster_stat(uid, "HP", 5000)
	if still then sam_apply_monster_effect(uid, "PARALYZED", 6000) end
	sam_set_position(uid, x, y)
	return uid
end
local function near(a, b, by) return math.abs(a - b) <= by end
local function stand(x, y, yaw) sam_set_position(me, x, y); wait(3); sam_set_facing(0, yaw); wait(3) end
local function at(uid) local x, y = sam_get_position_precise(uid); return x / 16, y / 16 end
-- how far along the player's view a creature is, and how far beside it, in tiles
local function before(uid)
	local x, y = at(uid); local px, py = at(me); local yaw = sam_get_facing(0)
	local dx, dy = x - px, y - py
	return dx * math.cos(yaw) + dy * math.sin(yaw), math.abs(dy * math.cos(yaw) - dx * math.sin(yaw))
end
local function solid(uid) local x, y = sam_get_position(uid); return sam_get_tile(x, y).solid end

local drawn, landed = nil, {}
-- How high the body, its lowest and its highest limb are drawn, in tiles. The picture follows in real time and a test
-- runs faster than that, so it gets a while to arrive.
local function picture(uid, want)
	local n
	for _ = 1, 60 do
		drawn = nil; sam_log("HANDS drawn " .. uid); wait(100, function() return drawn end)
		n = {}
		for v in (drawn or ""):gmatch("%S+") do n[#n + 1] = tonumber(v) end
		if near((n[4] or -99) / 16, want, 0.02) then break end
	end
	return (n[4] or -99) / 16, (n[5] or -99) / 16, (n[6] or -99) / 16
end
local function flight(uid, yaw, speed, up)
	landed = {}
	local ok = sam_throw_creature(uid, yaw, speed, up)
	wait(150, function() return #landed > 0 end); wait(40)
	return ok, landed[1] or {}
end

local function run()
	me = sam_get_player_uid(0)
	room(); stand(X, Y, 0)

	-- what cannot be carried
	local goblin, rat = creature(X + 2, Y, "goblin", true), creature(X, Y + 3, "rat", true)
	check("empty hands", sam_get_carried_creature(me) == nil, sam_get_carried_creature(me))
	check("not a player", not sam_carry_creature(goblin, me), "")
	check("not itself", not sam_carry_creature(goblin, goblin), "")
	check("not nobody", not sam_carry_creature(me, 0) and not sam_carry_creature(0, goblin) and not sam_carry_creature(me, 99999999), "")
	check("not nine tiles away", not sam_carry_creature(me, goblin, 9), "")
	check("nothing to put down", not sam_put_down_creature(goblin), "")
	check("no throw at 99 tiles a second", not sam_throw_creature(goblin, 0, 99), "")
	check("no player is thrown", not sam_throw_creature(me, 0, 5), "")

	-- held
	check("picked up", sam_carry_creature(me, goblin), "")
	check("in the hands", sam_get_carried_creature(me) == goblin, sam_get_carried_creature(me))
	wait(40)
	local ahead, beside = before(goblin)
	check("held in front", near(ahead, 0.8, 0.05) and beside < 0.05, ahead .. " " .. beside)
	local body, low, high = picture(goblin, 0.3)
	check("drawn off the floor, limbs too", near(body, 0.3, 0.02) and near(low, 0.3, 0.1) and near(high, 0.3, 0.1), body .. " " .. low .. " " .. high)
	stand(X - 3, Y + 2, 2.0)
	ahead, beside = before(goblin)
	check("goes where the carrier goes", near(ahead, 0.8, 0.05) and beside < 0.05, ahead .. " " .. beside)
	check("faces the same way", near(sam_get_entity_facing(goblin), 2.0, 0.05), sam_get_entity_facing(goblin))
	check("one at a time", not sam_carry_creature(me, rat), "")
	check("not out of somebody's hands", not sam_carry_creature(rat, goblin), "")
	check("a carried one carries nobody", not sam_carry_creature(goblin, rat), "")
	check("held closer and higher", sam_carry_creature(me, goblin, 0.5, 0.6) and (wait(40) or true), "")
	ahead = before(goblin); body = picture(goblin, 0.6)
	check("moved there", near(ahead, 0.5, 0.05) and near(body, 0.6, 0.02), ahead .. " " .. body)
	stand(X + R, Y, 0)
	check("not inside the wall", not solid(goblin) and before(goblin) < 0.5, before(goblin))

	-- it does nothing, and the carrier's swings go through it
	clear(); stand(X, Y, 0)
	local angry = creature(X + 1, Y, "goblin")
	sam_set_monster_target_uid(angry, me, true, true)
	sam_carry_creature(me, angry)
	sam_set_damage_immune(me, false)
	local hp, foeHp = sam_get_hp(me), sam_get_hp(angry)
	sam_hold_input(0, "Attack"); wait(60); sam_release_input(0, "Attack"); wait(190)
	check("a carried enemy does not hit", sam_get_hp(me) >= hp, hp .. " " .. sam_get_hp(me))
	check("the carrier does not hit it", sam_get_hp(angry) == foeHp, sam_get_hp(angry))
	check("nor is it in the way", sam_get_entity_flag(angry, "PASSABLE") == true, "")
	sam_set_damage_immune(me, true)

	-- put down
	landed = {}
	check("put down", sam_put_down_creature(angry), "")
	wait(60)
	check("hands empty again", sam_get_carried_creature(me) == nil, sam_get_carried_creature(me))
	check("solid again", sam_get_entity_flag(angry, "PASSABLE") == false, "")
	check("putting down is no throw", #landed == 0, #landed)
	body = picture(angry, 0)
	check("drawn on the floor", near(body, 0, 0.02), body)
	local x0, y0 = at(angry); stand(X, Y - 5, 0)
	sam_remove_monster_effect(angry, "ASLEEP")   -- the game lets some fall asleep on their first tick
	sam_monster_face(angry, X + 6, Y); sam_monster_charge(angry, 60); wait(100)
	local x, y = at(angry); local px, py = at(me)
	check("moves by itself again", math.abs(x - x0) + math.abs(y - y0) > 1, x - x0 .. " " .. y - y0)

	-- thrown
	clear(); stand(X - 5, Y, 0)
	goblin = creature(X, Y - 3, "goblin", true)
	sam_carry_creature(me, goblin)
	local ok, e = flight(goblin, 0, 8)
	x, y = at(goblin); px, py = at(me)
	check("thrown", ok and #landed == 1, #landed)
	check("hits nothing on the way", e.hit_uid == 0 and e.hit_wall == 0 and e.by_uid == me and e.uid == goblin, tostring(e.hit_uid) .. " " .. tostring(e.hit_wall))
	check("comes down about three tiles away", near(x - px, 3.2, 0.4) and near(y - py, 0, 0.1), x - px .. " " .. y - py)
	check("the event says where and how fast", e.floor_x == math.floor(x) and e.floor_y == math.floor(y) and near(e.speed, 8, 0.01), e.floor_x .. " " .. e.floor_y .. " " .. e.speed)
	check("solid once it is down", sam_get_entity_flag(goblin, "PASSABLE") == false and near(select(1, picture(goblin, 0)), 0, 0.02), "")

	local target = creature(X - 2, Y, "goblin", true)
	hp = sam_get_hp(target)
	sam_carry_creature(me, goblin)
	ok, e = flight(goblin, 0, 12, 2)
	check("hits a creature", e.hit_uid == target and e.hit_wall == 0 and #landed == 1, tostring(e.hit_uid) .. " " .. tostring(e.hit_wall))
	check("the throw itself hurts nobody", sam_get_hp(target) == hp and sam_get_hp(goblin) == 5000, sam_get_hp(target))
	x = at(goblin); check("and drops before it", x < X - 2 + 0.5 and x > X - 5, x)

	clear(); goblin = creature(X, Y, "goblin", true); stand(X + 3, Y, 0)
	sam_carry_creature(me, goblin); ok, e = flight(goblin, 0, 25, 1)
	check("hits a wall", e.hit_wall == 1 and e.hit_uid == 0 and #landed == 1, tostring(e.hit_uid) .. " " .. tostring(e.hit_wall))
	check("stands inside the room", not solid(goblin) and sam_get_position(goblin) == X + R, sam_get_position(goblin))
	sam_set_position(goblin, X, Y + 4)
	ok, e = flight(goblin, -math.pi / 2, 10, 6)
	x, y = at(goblin)
	check("thrown from the floor by nobody", ok and e.by_uid == 0 and near(y, Y + 4.5 - 3.4, 0.4), tostring(e.by_uid) .. " " .. y - Y)
	ok, e = flight(goblin, 0, 0, 30)
	body = select(1, at(goblin))
	check("straight up comes straight down", ok and #landed == 1 and near(body, x, 0.1), body - x)

	-- into lava: the event says so, the creature stands beside it
	clear(); goblin = creature(X, Y, "goblin", true); stand(X - 4, Y, 0)
	for lx = X - 1, X + 1 do for ly = Y - 1, Y + 1 do sam_set_tile(lx, ly, 0, 64) end end
	sam_carry_creature(me, goblin); ok, e = flight(goblin, 0, 8)
	local t = sam_get_tile(e.floor_x or 0, e.floor_y or 0)
	check("comes down over lava", t and t.lava, tostring(e.floor_x) .. " " .. tostring(e.floor_y))
	t = sam_get_tile(sam_get_position(goblin))
	check("stands on firm ground", t and not t.lava and not t.solid, "")
	room()

	-- a creature as the carrier
	clear(); stand(X - 6, Y - 6, 0)
	local troll = creature(X, Y, "troll", true); goblin = creature(X + 3, Y, "goblin", true)
	check("a troll picks a goblin up", sam_carry_creature(troll, goblin, 1.2, 0.5) and sam_get_carried_creature(troll) == goblin, "")
	wait(20)
	local d = sam_get_distance(troll, goblin)
	check("the troll holds it", near(d, 1.2, 0.05), d)
	ok, e = flight(goblin, sam_get_entity_facing(troll), 10)
	check("the troll throws it", ok and e.by_uid == troll and sam_get_distance(troll, goblin) > 3, sam_get_distance(troll, goblin))
	sam_carry_creature(troll, goblin); wait(20)
	sam_kill_monster(troll); wait(60)
	check("a dead carrier lets go", sam_get_carried_creature(troll) == nil and sam_get_entity_flag(goblin, "PASSABLE") == false, "")
	sam_carry_creature(me, goblin); wait(10); sam_kill_monster(goblin); wait(60)
	check("a dead creature leaves the hands", sam_get_carried_creature(me) == nil, sam_get_carried_creature(me))
	goblin = creature(X, Y, "goblin", true)
	check("which are free for the next one", sam_carry_creature(me, goblin), "")

	sam_log(string.format("GRAB RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local co
function on_event(e)
	if e.name == "on_packet" and e.tag == "drawn" then drawn = e.payload
	elseif e.name == "world.on_creature_landed" then
		landed[#landed + 1] = { uid = e.uid, by_uid = e.by_uid, hit_uid = e.hit_uid, hit_wall = e.hit_wall, floor_x = e.floor_x, floor_y = e.floor_y, speed = e.speed }
	elseif e.name == "game.on_game_start" and not co then
		co = coroutine.create(function() wait(100); sam_set_damage_immune(sam_get_player_uid(0), true); run() end)
	end
end
function on_tick()
	if not co or coroutine.status(co) == "dead" then return end
	local ok, why = coroutine.resume(co)
	if not ok then check("the test ran to its end", false, why); sam_test_done(pass, fail) end
end
