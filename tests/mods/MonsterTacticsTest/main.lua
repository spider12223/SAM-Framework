-- Monster Tactics Test: sam_set_monster_tactics and what goes with it, unattended.
--
--   tools/run_mod_test.sh MonsterTacticsTest --orders 100:wait,300:move,600:attack,760:follow,2600:wait,2640:attack
--
-- Everything stands on one straight line of open floor: the player at 0, the others at `at(n)` tiles
-- from the player. The enemy is a paralysed rat with a lot of health, so only the creature under test
-- moves. The orders are given by the test run itself, on those ticks, as a player would.

local pass, fail = 0, 0
local function check(name, good, saw)
	if good then pass = pass + 1 else fail = fail + 1 end
	sam_log((good and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

-- A missing function is a failed check, not a script error, so the test also runs on an older S.A.M.
local function tactics(uid, opts)
	if not sam_set_monster_tactics then return "no such function" end
	return sam_set_monster_tactics(uid, opts)
end

local px, py, dx, dy, room = 0, 0, 1, 0, 0
local clock, waitFor, step, member, rat = nil, 0, 0, nil, nil

local function at(n) return px + dx * n, py + dy * n end
local function put(uid, n) sam_set_position(uid, at(n)) end
local function dist(a, b)
	local ax, ay = sam_get_position(a)
	local bx, by = sam_get_position(b)
	if not ax or not bx then return -1 end
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end
local function between(v, low, high) return v >= low and v <= high end
local function info() return sam_party_get_info(member) or {} end

local function enemy(n, still)
	if rat then sam_remove_entity(rat) end
	local x, y = at(n)
	rat = sam_spawn_monster(x, y, "rat")
	sam_set_monster_stat(rat, "MAXHP", 9000)
	sam_set_monster_stat(rat, "HP", 9000)
	if still ~= false then sam_apply_monster_effect(rat, "PARALYZED", 3000) end
end

local function fight(n)
	put(member, n)
	sam_set_monster_target_uid(member, rat, false, true)
end

local function openLine()
	px, py = sam_get_position(sam_get_player_uid(0))
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local n = 0
		while n < 8 and sam_can_stand(member, px + d[1] * (n + 1), py + d[2] * (n + 1)) do n = n + 1 end
		if n > room then room, dx, dy = n, d[1], d[2] end
	end
end

-- walls behind and beside tile n, open toward the enemy
local walls = {}
local function box(n)
	for _, w in ipairs({ { n - 1, 0 }, { n - 1, 1 }, { n - 1, -1 }, { n, 1 }, { n, -1 } }) do
		local x, y = at(w[1])
		x, y = math.floor(x + dy * w[2]), math.floor(y + dx * w[2])
		walls[#walls + 1] = { x, y }
		sam_set_tile(x, y, 1, 1)
	end
end
local function unbox()
	for _, w in ipairs(walls) do sam_set_tile(w[1], w[2], 1, 0) end
	walls = {}
end

-- how far a creature strays while it should stand: watched every tick, in tiles
local watched, low, high, walked, lastX, lastY
local function watch(uid) watched, low, high, walked, lastX = uid, 99, 0, 0, nil end
local function look()
	if not watched then return end
	local x, y = sam_get_position_precise(watched)
	local rx, ry = sam_get_position_precise(rat)
	if not x or not rx then return end
	local d = math.sqrt((x - rx) ^ 2 + (y - ry) ^ 2) / 16
	low, high = math.min(low, d), math.max(high, d)
	if lastX then walked = walked + math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2) / 16 end
	lastX, lastY = x, y
end

-- a line of 5 open tiles whose end lies in the dark: x, y, direction
local function darkLine()
	for x = 2, 61 do for y = 2, 61 do for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
		local good = (sam_get_light_at(x, y) or 255) < 20
		for n = 0, 5 do good = good and sam_can_stand(member, x + d[1] * n, y + d[2] * n) end
		if good and sam_tiles_connected(px, py, x, y) then return x, y, d[1], d[2] end
	end end end
end

-- each step: the tick it runs on (nil: as soon as the last one's wait is over), and what it does;
-- it returns how many ticks to wait
local steps = {
	{ nil, function()
		member = sam_party_spawn(0, { name = "Ash", class = "warrior" })
		openLine()
		check("there is room for the test", room >= 6, room)
		return 5
	end },
	-- orders: 100 wait, 300 move, 600 attack, 760 follow
	{ 110, function()
		check("the order can be read: wait", info().order == "wait", info().order)
		enemy(6)
		tactics(member, { keep_distance = 4 })
		fight(4)
		return 1
	end },
	{ 290, function()
		local d = dist(member, rat)
		check("told to wait, it does not step back", between(d, 0.5, 2.4), d)
		sam_clear_monster_target(member, true)
		sam_remove_entity(rat)
		rat = nil
		return 1
	end },
	{ 420, function()
		check("the order can be read: move", info().order == "move", info().order)
		enemy(6)
		fight(4)
		return 1
	end },
	{ 590, function()
		local d = dist(member, rat)
		check("told to move, it may step back", d >= 3, d)
		check("nothing was ordered attacked yet", info().ordered_target == 0, info().ordered_target)
		return 1
	end },
	{ 610, function()
		check("the ordered target can be read", info().ordered_target == rat, info().ordered_target)
		sam_remove_entity(rat)
		rat = nil
		return 1
	end },
	{ 640, function()
		check("a target that is gone is no longer told", info().ordered_target == 0, info().ordered_target)
		return 1
	end },
	{ 770, function()
		check("the order can be read: follow", info().order == "follow", info().order)
		enemy(6)
		check("tactics are taken", tactics(member, { keep_distance = 4 }) == true, "")
		fight(4)
		return 150
	end },
	{ nil, function()
		local d = dist(member, rat)
		check("it steps back from a close enemy", between(d, 3.2, 5), d)
		check("nil is taken", tactics(member, nil) == true, "")
		fight(4)
		return 100
	end },
	{ nil, function()
		local d = dist(member, rat)
		check("nil puts it back to normal", d < 1.7, d)
		tactics(member, { keep_distance = 2, approach_to = 4 })
		fight(3)
		return 100
	end },
	{ nil, function()
		local d = dist(member, rat)
		check("it stays put in between", between(d, 2.6, 3.4), d)
		fight(1)
		return 150
	end },
	{ nil, function()
		local d = dist(member, rat)
		check("it walks closer from too far", between(d, 2, 4.4), d)
		enemy(5)
		box(4)
		tactics(member, { keep_distance = 4 })
		fight(4)
		return 250
	end },
	{ nil, function()
		local hp, d = sam_get_monster_stat(rat, "HP"), dist(member, rat)
		check("cornered, it fights", hp < 9000, hp)
		check("cornered, it stays where it stands", d < 1.7, d)
		unbox()
		tactics(member, { retreat_below = 0.5 })
		sam_set_monster_stat(member, "HP", math.floor(sam_get_monster_stat(member, "MAXHP") * 0.4))
		fight(4)
		return 60
	end },
	{ nil, function()
		local d = dist(member, rat)
		check("a follower retreats when hurt", d > 1.4, d)
		sam_set_monster_stat(member, "HP", sam_get_monster_stat(member, "MAXHP"))
		fight(3)
		return 100
	end },
	{ nil, function()
		local d = dist(member, rat)
		check("healthy, it does not", d < 1.7, d)
		-- in the dark it sees an enemy from about 3 tiles only: it must not step back out of its own sight
		tactics(member, { keep_distance = 5 })
		local x, y, ox, oy = darkLine()
		check("there is a dark place for the test", x ~= nil, x)
		if not x then return 1 end
		sam_remove_entity(rat)
		rat = sam_spawn_monster(x, y, "rat")
		sam_set_monster_stat(rat, "MAXHP", 9000)
		sam_set_monster_stat(rat, "HP", 9000)
		sam_apply_monster_effect(rat, "PARALYZED", 3000)
		sam_set_position(member, x + ox * 2, y + oy * 2)
		sam_set_monster_target_uid(member, rat, false, true)
		return 150
	end },
	{ nil, function()
		watch(member)
		return 200
	end },
	{ nil, function()
		check("in the dark it holds still where it can see", high - low < 0.5, string.format("%.2f to %.2f tiles", low, high))
		check("and still keeps away", low > 1.7, low)
		-- a corner open on two sides, the enemy diagonally in front of it
		enemy(6)
		local side = 0
		for _, s in ipairs({ 1, -1 }) do
			local x, y = at(5)
			if sam_can_stand(member, x + dy * s, y + dx * s) and sam_can_stand(member, x - dx + dy * s, y - dy + dx * s) then side = s end
		end
		check("there is room for an open corner", side ~= 0, side)
		local x, y = at(5)
		sam_set_position(rat, x + dy * side, y + dx * side)
		for _, w in ipairs({ { 3, 0 }, { 3, 1 }, { 3, -1 }, { 4, -1 }, { 5, -1 } }) do
			local wx, wy = at(w[1])
			wx, wy = wx + dy * w[2] * side, wy + dx * w[2] * side
			walls[#walls + 1] = { wx, wy }
			sam_set_tile(wx, wy, 1, 1)
		end
		tactics(member, { keep_distance = 4 })
		fight(4)
		return 75
	end },
	{ nil, function()
		watch(member)
		return 200
	end },
	{ nil, function()
		check("in an open corner it stands instead of pacing", walked < 0.3, string.format("walked %.2f tiles", walked))
		watched = nil
		unbox()
		tactics(member, nil)
		put(member, 7)
		enemy(2, false)
		check("an enemy can be given tactics", tactics(rat, { keep_distance = 4 }) == true, "")
		sam_apply_monster_effect(member, "PARALYZED", 3000)
		sam_set_monster_target_uid(rat, sam_get_player_uid(0), false, true)
		return 100
	end },
	{ nil, function()
		local d = dist(rat, sam_get_player_uid(0))
		check("an enemy steps back from the player too", d >= 3, d)
		enemy(2, false)
		sam_set_monster_target_uid(rat, sam_get_player_uid(0), false, true)
		return 10
	end },
	{ nil, function()
		check("attack_now answers true", sam_set_monster_target_uid(rat, member, false, true) == true, "")
		return 40
	end },
	{ nil, function()
		check("attack_now: it stays on that target", sam_get_monster_target_uid(rat) == member, sam_get_monster_target_uid(rat))
		check("without attack_now it still answers true", sam_set_monster_target_uid(rat, sam_get_player_uid(0)) == true, "")
		check("a negative distance is refused", tactics(member, { keep_distance = -1 }) == false, "")
		check("a distance over 20 is refused", tactics(member, { keep_distance = 21 }) == false, "")
		check("retreat_below over 1 is refused", tactics(member, { retreat_below = 2 }) == false, "")
		check("approach below keep is refused", tactics(member, { keep_distance = 4, approach_to = 3 }) == false, "")
		check("an unknown key is refused", tactics(member, { keep = 4 }) == false, "")
		check("a word for a number is refused", tactics(member, { keep_distance = "far" }) == false, "")
		check("uid 0 is refused", tactics(0, { keep_distance = 4 }) == false, "")
		check("a player is refused", tactics(sam_get_player_uid(0), { keep_distance = 4 }) == false, "")
		local gone = rat
		sam_remove_entity(rat)
		rat = gone
		return 5
	end },
	{ nil, function()
		check("a creature that is gone is refused", tactics(rat, { keep_distance = 4 }) == false, "")
		sam_remove_entity(member)   -- paralysed
		member = sam_party_spawn(0, { name = "Birch", class = "warrior" })
		return 5
	end },
	-- orders: 2600 wait, 2640 attack
	{ 2590, function()
		enemy(6)
		tactics(member, { keep_distance = 4 })
		put(member, 5)
		return 1
	end },
	{ 2850, function()
		local d = dist(member, rat)
		check("told to wait, then to attack: it attacks from its distance", info().ordered_target == rat and d >= 3, tostring(info().ordered_target) .. " want " .. rat .. ", " .. d)
		sam_log(string.format("MONSTER TACTICS RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
		return 100000
	end },
}

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and not clock then clock, waitFor, step = 0, 50, 1 end
end

function on_tick()
	if not clock then return end
	clock, waitFor = clock + 1, waitFor - 1
	look()
	local s = steps[step]
	if not s or waitFor > 0 or (s[1] and clock < s[1]) then return end
	step = step + 1
	waitFor = s[2]()
end
