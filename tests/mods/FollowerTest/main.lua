-- FollowerTest: sam_make_follower turns a spawned monster into a real follower of a player.
--
--   tools/run_mod_test.sh FollowerTest,FollowerTestJS
--
-- This came from a modder who wanted a custom spell that summons two ALLIED rats like the vanilla
-- Scroll of Summon. sam_spawn_monster makes an ordinary wild monster, and no S.A.M function made it
-- a follower. Every check below fails on a build without sam_make_follower, and most would also
-- fail on a build whose function returned true and did nothing:
--
--   * BEFORE and AFTER on the same rat: wild means sam_is_enemy both ways and the ally colour
--     flag off; after the call it means sam_is_friend both ways, sam_is_enemy neither way, flag on.
--   * THE CALL DOES SOMETHING THAT LASTS: a recruited rat is watched for four seconds next to the
--     player. It must never pick the player as its target and the player must never lose health,
--     while a CONTROL rat (left wild) does one of those two things in the same window.
--   * THE FOLLOWER CAP, which is the only way a script can see the engine's follower list: the
--     engine's formula min(8, max(4, 2 * (Leadership / 20))) followers are accepted and the next is
--     refused and left a wild enemy. Removing one follower frees its slot (so the list drops a
--     removed follower), then the refused rat is accepted and the list is full again.
--   * REFUSALS leave nothing behind: a minotaur (boss), a shopkeeper, a tinkering bot, a mimic, a
--     monster that already follows, a leader with no player behind it, uid 0, a uid that is not
--     there and a player's own uid as the monster all return false. They are done while the list is
--     nearly empty, so a refusal cannot be mistaken for "full", and the fill that follows would
--     hit the cap a slot early if any of them had been added to the list anyway.
--   * THE SAME SCENARIO runs twice, through Lua and through the JavaScript sam_make_follower
--     (FollowerTestJS answers a hook), against a fresh empty follower list each time.
--
-- Rats are paralysed unless a check is about what they DO: a loose wild rat would attack the
-- followers and change the count under test.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local me, px, py, cap
local spawned = {}
local usedTiles = {}
local state = {}
local timerCount = 0

-- Timers survive the stairs; a callback from an old run must not touch a new one.
local function later(ticks, fn)
	local run = state
	timerCount = timerCount + 1
	sam_set_timer("followertest_" .. timerCount, ticks, function() if state == run then fn() end end)
end

-- sam_is_spawnable ignores creatures, so every monster gets a tile of its own.
local function spawnNear(name)
	for r = 2, 8 do
		for dx = -r, r do for dy = -r, r do
			if math.abs(dx) == r or math.abs(dy) == r then
				local x, y = px + dx, py + dy
				local key = x .. "," .. y
				if not usedTiles[key] and sam_is_spawnable(x, y) then
					local uid = sam_spawn_monster(x, y, name)
					if uid then usedTiles[key] = true; spawned[#spawned + 1] = uid; return uid end
				end
			end
		end end
	end
	return nil
end

local function wildRat(paralysed)
	local u = spawnNear("rat")
	if u and paralysed then sam_apply_monster_effect(u, "PARALYZED", 3000) end
	return u
end

local function clearAll()
	for _, u in ipairs(spawned) do sam_remove_entity(u) end
	spawned = {}
	usedTiles = {}
end

local function wild(u)
	return sam_is_enemy(u, me) == true and sam_is_enemy(me, u) == true
		and sam_is_friend(u, me) == false and sam_get_entity_flag(u, "USERFLAG2") == false
end
local function ally(u)
	return sam_is_friend(u, me) == true and sam_is_friend(me, u) == true
		and sam_is_enemy(u, me) == false and sam_is_enemy(me, u) == false
		and sam_get_entity_flag(u, "USERFLAG2") == true
end
local function describe(u)
	return string.format("enemy %s/%s friend %s/%s flag %s", tostring(sam_is_enemy(u, me)), tostring(sam_is_enemy(me, u)),
		tostring(sam_is_friend(u, me)), tostring(sam_is_friend(me, u)), tostring(sam_get_entity_flag(u, "USERFLAG2")))
end

-- The JavaScript twin: ask the companion mod, read its answer from the same tick.
local jsAnswer
local function make(who, leader, uid)
	if who == "lua" then return sam_make_follower(leader, uid) end
	jsAnswer = nil
	sam_fire_hook("followertest:ask_js", { leader = leader, uid = uid })
	if jsAnswer == nil or jsAnswer.ok == -1 then return nil end   -- nobody answered / no such function
	return jsAnswer.ok == 1
end

local function finish()
	clearAll()
	sam_log(string.format("FOLLOWER RESULT: %d passed, %d FAILED (cap %s, player uid %s)", pass, fail, tostring(cap), tostring(me)))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

-- Poll every rat's target and the player's health for `ticks`. stopEarly ends it the moment either shows.
local function watch(rats, ticks, stopEarly, onDone)
	local hp0 = sam_get_stat(0, "HP")
	local result = { targeted = false, hurt = false, hp0 = hp0 }
	local left = ticks
	local function poll()
		for _, u in ipairs(rats) do
			if sam_get_monster_target(u) == 0 then result.targeted = true end
		end
		local hp = sam_get_stat(0, "HP")
		if hp ~= nil and hp0 ~= nil and hp < hp0 then result.hurt = true end
		result.hp = hp
		left = left - 10
		if left <= 0 or (stopEarly and (result.targeted or result.hurt)) then onDone(result) else later(10, poll) end
	end
	later(10, poll)
end

-- One run of the scenario through `who` ("lua" or "js"). Starts and ends with no followers.
local function scenario(who, done)
	local tag = "[" .. who .. "] "
	local first = wildRat(true)
	if not first then check(tag .. "there is room to place a rat", false, "no spawnable tile"); done(); return end

	-- BEFORE / AFTER on the same rat.
	check(tag .. "before: a spawned rat is a wild enemy (not a friend, ally flag off)", wild(first), describe(first))
	local r = make(who, 0, first)
	check(tag .. "sam_make_follower(0, rat) returns true", r == true, tostring(r))
	check(tag .. "after: the rat is the player's friend both ways, an enemy neither way, ally flag on", ally(first), describe(first))
	local again = make(who, 0, first)
	check(tag .. "a monster that already follows is refused (not taken over twice)", again == false, tostring(again))
	check(tag .. "and it is still an ally", ally(first), describe(first))

	-- REFUSALS, with one follower in the list and room for more.
	local mustSpawn = { minotaur = true, shopkeeper = true }
	for _, name in ipairs({ "minotaur", "shopkeeper", "sentrybot", "mimic" }) do
		local u = spawnNear(name)
		if not u then
			if mustSpawn[name] then check(tag .. "a " .. name .. " could be spawned for the refusal check", false, "sam_spawn_monster returned nil")
			else sam_log("SKIP  " .. tag .. "a " .. name .. " could not be spawned here") end
		else
			sam_apply_monster_effect(u, "PARALYZED", 3000)
			local rr = make(who, 0, u)
			check(tag .. "a " .. name .. " is refused", rr == false, tostring(rr))
			check(tag .. "and the " .. name .. "'s ally flag stays off", sam_get_entity_flag(u, "USERFLAG2") == false,
				tostring(sam_get_entity_flag(u, "USERFLAG2")))
		end
	end
	local probe = wildRat(true)
	local bad = {
		{ "a player index with nobody behind it (1)", 1, probe },
		{ "a leader of -1", -1, probe },
		{ "a leader uid that is a monster, not a player", first, probe },
		{ "monster uid 0", 0, 0 },
		{ "a monster uid that is not in the world", 0, 2000000000 },
		{ "the player's own uid as the monster", 0, me },
	}
	for _, b in ipairs(bad) do
		local rr = make(who, b[2], b[3])
		check(tag .. "refused: " .. b[1], rr == false, tostring(rr))
	end
	check(tag .. "and the probe rat is still wild after all of that", probe and wild(probe), probe and describe(probe) or "no probe")

	-- THE CAP. `first` is follower 1; the leader is given as the player's uid for follower 2.
	local followers = { first }
	local allAccepted, lastSaw = true, nil
	for i = 2, cap do
		local u = wildRat(true)
		if not u then allAccepted = false; lastSaw = "no tile for rat " .. i; break end
		local leader = 0
		if i == 2 and me >= 4 then leader = me end
		local rr = make(who, leader, u)
		if rr ~= true then allAccepted = false; lastSaw = "rat " .. i .. " answered " .. tostring(rr) end
		followers[#followers + 1] = u
	end
	check(tag .. "followers 2 to " .. cap .. " are accepted (the cap is " .. cap .. ")", allAccepted, lastSaw or (cap .. " followers"))
	local over = wildRat(true)
	local ro = make(who, 0, over)
	check(tag .. "follower " .. (cap + 1) .. " is refused: the player is at the cap", ro == false, tostring(ro))
	check(tag .. "and the refused rat is left a wild enemy", over and wild(over), over and describe(over) or "no rat")

	-- Removing a follower frees its slot. The removal is queued for the next frame.
	check(tag .. "sam_remove_entity on a follower is accepted", sam_remove_entity(followers[1]) == true, "")
	later(12, function()
		local rb = make(who, 0, over)
		check(tag .. "once a follower is gone the refused rat is accepted", rb == true, tostring(rb))
		check(tag .. "and it is an ally", over and ally(over), over and describe(over) or "no rat")
		local over2 = wildRat(true)
		local r2 = make(who, 0, over2)
		check(tag .. "and the list is full again (the next one is refused)", r2 == false, tostring(r2))
		clearAll()
		later(15, done)
	end)
end

local function noAttackPhase(done)
	local a, b = wildRat(false), wildRat(false)
	if not (a and b) then check("two rats for the does-not-attack check", false, "no tiles"); done(); return end
	local ra, rb = make("lua", 0, a), make("lua", 0, b)
	check("two unparalysed rats are recruited", ra == true and rb == true, tostring(ra) .. "/" .. tostring(rb))
	watch({ a, b }, 200, false, function(res)
		check("recruited rats never pick the player as a target in four seconds", res.targeted == false, tostring(res.targeted))
		check("and the player never loses health in that time", res.hurt == false, tostring(res.hp0) .. " -> " .. tostring(res.hp))
		check("and they are still allies afterwards", ally(a) and ally(b), describe(a))
		clearAll()
		later(15, done)
	end)
end

local function controlPhase(done)
	local c = wildRat(false)
	if not c then check("a control rat could be placed", false, "no tile"); done(); return end
	watch({ c }, 250, true, function(res)
		check("CONTROL: a wild rat goes for the player within five seconds (targets them or bites)", res.targeted or res.hurt,
			"targeted " .. tostring(res.targeted) .. ", hurt " .. tostring(res.hurt))
		clearAll()
		later(15, done)
	end)
end

local function run()
	if type(sam_make_follower) ~= "function" then
		check("sam_make_follower exists in this build", false, type(sam_make_follower))
		finish()
		return
	end
	me = sam_get_player_uid(0)
	if not me then check("a player body exists", false, "nil"); finish(); return end
	px, py = sam_get_position(me)
	local lead = sam_get_skill(me, "leadership") or 0
	cap = math.min(8, math.max(4, 2 * (lead // 20)))
	sam_log("FollowerTest: player uid " .. me .. ", Leadership " .. lead .. ", expected cap " .. cap)
	if me < 4 then sam_log("SKIP  the leader-by-uid path: the player's uid is below 4, which reads as an index") end

	-- The JavaScript companion has to be loaded, or the second scenario is meaningless.
	local before = make("js", 0, 2000000000)
	check("the JavaScript companion answers (FollowerTestJS is loaded)", before == false, tostring(before))

	controlPhase(function()
		noAttackPhase(function()
			scenario("lua", function()
				scenario("js", function()
					finish()
				end)
			end)
		end)
	end)
end

function on_event(e)
	if e.name == "followertest:js_answer" then jsAnswer = e end
	if e.name == "game.on_game_start" and e.player == 0 then
		state = {}
		later(50, run)
	end
end
