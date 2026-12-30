-- Shots Test: sam_spawn_projectile's options table, sam_set_projectile, sam_set_glow, and a load test.
--   tools/run_mod_test.sh ShotsTest,ShotsTestJS --floor 2 --timeout 170
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end
local X, Y, R = nil, nil, 7        -- the middle of a square room cleared for the test, and how far its floor goes
local me, now, hits, died, js = nil, 0, {}, {}, nil
local BIG = "1787"                  -- any vanilla model will do

local function room()
	local l = sam_get_level_info()
	X, Y = math.floor(l.width / 2), math.floor(l.height / 2)
	local under = sam_get_tile(sam_get_position(me))
	for _, uid in ipairs(sam_find_entities(X, Y, 40)) do if uid ~= me then sam_remove_entity(uid) end end
	for x = X - R - 1, X + R + 1 do for y = Y - R - 1, Y + R + 1 do
		local edge = math.abs(x - X) > R or math.abs(y - Y) > R
		sam_set_tile(x, y, 0, under.floor); sam_set_tile(x, y, 2, under.ceiling)
		sam_set_tile(x, y, 1, edge and under.floor or 0)
	end end
end
local function rat(x, y, hp)
	local uid = sam_spawn_monster(x, y, "rat")
	if not uid then sam_log("  no rat at " .. x .. "," .. y); return 0 end
	sam_set_monster_stat(uid, "MAXHP", hp or 500); sam_set_monster_stat(uid, "HP", hp or 500)
	sam_apply_monster_effect(uid, "PARALYZED", 2000)
	return uid
end
local function clear() for _, uid in ipairs(sam_find_entities(X, Y, 40, "monster")) do sam_remove_entity(uid) end end
local function shoot(angle, speed, damage, life, opts, x, y) return sam_spawn_projectile(x or X, y or Y, angle, speed, damage, life, BIG, 0, opts) end
local function of(shot) local n = {}; for _, h in ipairs(hits) do if h.projectile == shot then n[#n + 1] = h end end; return n end
local function flying(shot) return sam_get_position(shot) ~= nil end
local function at(shot) local x, y, z = sam_get_position_precise(shot); return x and x / 16 - 0.5, y and y / 16 - 0.5, z end

local s, a, b, c, saw = nil, nil, nil, nil, {}
local stages = {
	{ function() me = sam_get_player_uid(0); room(); sam_set_position(me, X, Y) end, 60 },
	{ function() local x, y = sam_get_position(me); check("the player stands in the middle", x == X and y == Y, x .. "," .. y) end, 5 },

	-- plain
	{ function() s = shoot(0, 8, 0, 200) end, 40 },
	{ function() local h = of(s); check("a plain shot still stops at the wall", #h == 1 and h[1].target == 0 and h[1].flies_on == 0 and not flying(s), #h .. " hits") end, 1 },

	-- bounces
	{ function() s = shoot(math.pi / 4, 8, 0, 400, { bounces = 1 }, X, Y - 3) end, 24 },
	{ function()
		local vx, vy = sam_get_velocity(s)
		check("a bounce turns only the way it hit", vx and math.abs(vx + vy) < 0.1 and vx * vy < 0, tostring(vx) .. "," .. tostring(vy))
		check("...and says it flies on", #of(s) == 1 and of(s)[1].flies_on == 1, #of(s))
	end, 60 },
	{ function() check("the second wall stops it", #of(s) == 2 and of(s)[2].flies_on == 0 and not flying(s), #of(s)) end, 1 },

	-- pierce
	{ function() a, b, c = rat(X + 2, Y), rat(X + 4, Y), rat(X + 6, Y) end, 10 },
	{ function() s = shoot(0, 8, 5, 200, { pierce = 1 }) end, 40 },
	{ function()
		check("pierce 1 goes through one and stops in the second", sam_get_hp(a) == 495 and sam_get_hp(b) == 495 and sam_get_hp(c) == 500, sam_get_hp(a) .. " " .. sam_get_hp(b) .. " " .. sam_get_hp(c))
		check("...with an event for each", #of(s) == 2 and of(s)[1].target == a and of(s)[1].flies_on == 1 and of(s)[2].target == b and of(s)[2].flies_on == 0, #of(s))
		clear()
	end, 10 },

	-- homing
	{ function() a = rat(X + 4, Y + 3) end, 10 },
	{ function() s = shoot(-0.3, 6, 5, 200, { homing = 0.15, homing_range = 12 }); b = shoot(-0.3, 6, 7, 200, { homing = 0 }) end, 60 },
	{ function()
		check("a homing shot finds it", #of(s) == 1 and of(s)[1].target == a and sam_get_hp(a) == 495, sam_get_hp(a))
		check("the same shot without homing misses", #of(b) == 1 and of(b)[1].target == 0, #of(b))
		clear()
	end, 10 },

	-- a pull: an awake rat on its way to the player comes faster than it walks
	{ function() a = sam_spawn_monster(X + 6, Y, "rat"); sam_set_monster_stat(a, "MAXHP", 500); sam_set_monster_stat(a, "HP", 500); sam_set_monster_target_uid(a, me, true, true) end, 40 },
	{ function() saw.x = at(a) end, 5 },
	{ function() saw.walk = saw.x - at(a); saw.x = at(a); sam_apply_force(a, 3, math.pi, 10) end, 5 },
	{ function() local way = saw.x - at(a); check("sam_apply_force pulls a creature that comes towards you", saw.walk > 0.02 and way > saw.walk * 2, saw.walk .. " walking, " .. way .. " pulled"); clear() end, 10 },

	-- returns
	{ function() a = rat(X + 3, Y) end, 10 },
	{ function() s = shoot(0, 6, 5, 400, { returns = true, pierce = 9 }) end, 80 },
	{ function()
		check("a returning shot hits on the way out and back", sam_get_hp(a) == 490, sam_get_hp(a))
		check("...and is caught", not flying(s), tostring(flying(s)))
		clear()
	end, 10 },

	-- orbit
	{ function() a = rat(X + 2, Y); s = shoot(1, 4, 1, 300, { orbit = 2, pierce = 99 }) end, 100 },
	{ function()
		local x, y = at(s); local px, py = at(me)
		local d = x and math.sqrt((x - px) ^ 2 + (y - py) ^ 2) or -1
		check("an orbiting shot keeps its distance", math.abs(d - 2) < 0.1, d)
		check("...and hits what it sweeps over", sam_get_hp(a) < 500, sam_get_hp(a))
		b = math.atan(y - py, x - px)
		sam_set_projectile(s, { orbit = 3 })
	end, 1 },
	{ function()
		local x, y = at(s); local px, py = at(me)
		local d, turned = math.sqrt((x - px) ^ 2 + (y - py) ^ 2), (math.atan(y - py, x - px) - b) % (2 * math.pi)
		check("a wider circle", math.abs(d - 3) < 0.1, d)
		check("...from the same place on it", turned < 0.4, turned)
		sam_remove_entity(s); clear()
	end, 10 },

	-- through walls
	{ function()
		WALL = sam_get_tile(X + 2, Y).wall
		sam_set_tile(X + 2, Y, 1, 1)
		a = rat(X + 4, Y)
		s = shoot(0, 6, 5, 200, {}); b = shoot(0, 6, 5, 200, { through_walls = true })
	end, 40 },
	{ function()
		check("a wall stops a shot", #of(s) == 1 and of(s)[1].target == 0, #of(s))
		check("...but not one that goes through walls", #of(b) == 1 and of(b)[1].target == a and sam_get_hp(a) == 495, sam_get_hp(a))
		clear(); s = shoot(0, 30, 5, 1000, { through_walls = true })
	end, 150 },
	{ function()
		check("...which ends at the edge of the map", #of(s) == 1 and not flying(s), #of(s))
		sam_set_tile(X + 2, Y, 1, WALL)
	end, 5 },

	-- a monster on your side for a while
	{ function()
		a = rat(X + 3, Y)
		check("an effect with a strength", sam_apply_monster_effect(a, "COMMAND", 60, 1) and sam_get_monster_effect_strength(a, "COMMAND") == 1, sam_get_monster_effect_strength(a, "COMMAND"))
		check("...it is on my side", not sam_is_enemy(me, a), "")
	end, 80 },
	{ function() check("...until it runs out", sam_is_enemy(me, a), ""); clear() end, 10 },

	-- fall
	{ function() a = rat(X + 3, Y); s = sam_spawn_projectile(X + 3, Y, 0, 0.01, 9, 300, BIG, 0, { height = -40, fall = 2 }) end, 10 },
	{ function() check("a shot up high passes over them", sam_get_hp(a) == 500 and flying(s), sam_get_hp(a)) end, 30 },
	{ function() check("it comes down on them", sam_get_hp(a) == 491 and #of(s) == 1, sam_get_hp(a) .. " " .. #of(s)); clear() end, 10 },
	{ function() s = sam_spawn_projectile(X + 3, Y, 0, 0.01, 9, 300, BIG, 0, { height = -40, fall = 2 }) end, 40 },
	{ function() check("or lands on the floor", #of(s) == 1 and of(s)[1].target == 0 and not flying(s), #of(s)) end, 1 },

	-- friends
	{ function() a = rat(X + 3, Y); check("the rat joins me", sam_make_follower(0, a), a) end, 10 },
	{ function() s = shoot(0, 8, 5, 200, {}); b = shoot(0, 8, 5, 200, { friends = true }) end, 40 },
	{ function()
		check("a shot with options passes a friend by", #of(s) == 1 and of(s)[1].target == 0, #of(s))
		check("...unless told not to", #of(b) == 1 and of(b)[1].target == a and sam_get_hp(a) == 495, sam_get_hp(a))
		clear()
	end, 10 },

	-- a kill
	{ function() a = rat(X + 3, Y, 3); s = shoot(0, 8, 5, 200, {}) end, 40 },
	{ function() check("the kill is mine", died[a] == me, died[a]) end, 1 },

	-- change one in flight
	{ function() s = shoot(0, 2, 5, 400, {}) end, 10 },
	{ function() check("a shot can be turned", sam_set_projectile(s, { angle = math.pi / 2, speed = 4, bounces = 1 }), "") end, 2 },
	{ function() local vx, vy = sam_get_velocity(s); check("...and it did", vx and math.abs(vx) < 0.01 and math.abs(vy - 4) < 0.01, tostring(vx) .. "," .. tostring(vy)) end, 60 },
	{ function() check("...with its new bounce", #of(s) >= 1 and of(s)[1].flies_on == 1, #of(s)); if flying(s) then sam_remove_entity(s) end end, 5 },
	{ function()
		check("a bad table is refused", shoot(0, 8, 1, 50, { bounces = "two" }) == nil, "")
		check("a player is not a shot", sam_set_projectile(me, { speed = 1 }) == false, "")
		s = shoot(0, 1, 0, 400, {})
		check("a glow", sam_set_glow(s, { light = "magic_red", sparks = 3 }) == true, "")
		check("no such light", sam_set_glow(s, { light = "nope" }) == false, "")
		check("a glow on nothing", sam_set_glow(99999999, { light = "magic_red" }) == false, "")
	end, 30 },
	{ function() check("the glow goes away", sam_set_glow(s, nil) == true, ""); sam_remove_entity(s) end, 10 },
	{ function() js = nil; sam_fire_hook("shotstest:please", { x = X, y = Y, me = me }) end, 100 },
	{ function() check("the same from JavaScript", js == "", js); js = nil; sam_fire_hook("shotstest:hits", {}) end, 5 },
	{ function() check("...where it bounced once and stopped", js == "1,0", js) end, 1 },
}

-- how many shots at once: each load flies for five seconds, half of it counted
local loads, load, mark, second = { 0, 100, 200, 400, 800 }, 0, nil, nil
local live = {}
local function nextLoad()
	for _, u in ipairs(live) do sam_remove_entity(u) end
	live, load, mark, second = {}, load + 1, nil, nil
	if not loads[load] then
		sam_log("SHOTSTEST passed " .. pass .. ", failed " .. fail)
		sam_test_done(pass, fail); return false
	end
	for i = 1, loads[load] do
		local u = shoot(i * 0.7, 3 + i % 5, 0, 1000, { bounces = 1000, pierce = 1000, homing = i % 2 == 0 and 0.05 or 0 })
		if u then live[#live + 1] = u; sam_set_glow(u, { light = i % 4 == 0 and "magic_red" or nil, sparks = 4 }) end
	end
	return true
end

local stage, wait = 0, 20
function on_tick()
	now = now + 1
	if wait > 0 then wait = wait - 1; return end
	stage = stage + 1
	if stages[stage] then stages[stage][1](); wait = stages[stage][2]; return end
	if load == 0 then nextLoad(); wait = 50; return end
	if load > #loads then return end
	local t = sam_get_real_time()
	if second ~= t then
		if second and not mark then mark = { t = t, tick = now, fps = {} }
		elseif mark and t - mark.t >= 4 then
			local rate = (now - mark.tick) / (t - mark.t)
			local fps = 0; for _, f in ipairs(mark.fps) do fps = fps + f end
			sam_log(string.format("LOAD %d shots: %.1f ticks a second, %.0f frames a second", loads[load], rate, fps / #mark.fps))
			-- alone on a quiet PC it is over 50, which is normal speed; the full run has five more games going
			if loads[load] == 400 then check("400 shots do not slow the game down", rate > 25, rate) end
			if nextLoad() then wait = 50 end
			return
		end
		second = t
		if mark then mark.fps[#mark.fps + 1] = sam_get_fps() end
	end
end
function on_event(e)
	if e.name == "on_projectile_hit" then hits[#hits + 1] = { projectile = e.projectile, target = e.target, flies_on = e.flies_on } end
	if e.name == "shotstest:answer" then js = e.ok end
	if e.name == "on_monster_died" then died[e.monster_uid] = e.killer_uid end
end
