-- NeutralTest: a race's "neutral" list and "can_open_tins".
--
--   tools/run_mod_test.sh NeutralTest --race neutraltest:wanderer --class rogue
--   tools/run_mod_test.sh NeutralTest --race neutraltest:grubber  --class rogue
--
-- THE RELATIONS are read with sam_is_enemy / sam_is_friend, which ask the engine's own checkEnemy
-- and checkFriend, in both directions. The Wanderer is human-bodied, and vanilla makes humans the
-- ALLIES of a human body (monsterally[HUMAN][HUMAN]), so "a human is not my friend" can only hold
-- if the neutral list took effect. It also lists goblins as ally AND neutral (neutral must win) and
-- gnomes as enemy AND neutral (enemy must win).
--
-- NOT ATTACKING ON SIGHT is watched for three seconds with sam_get_monster_target. FIGHTING BACK
-- when hit: a hit calls the engine's monsterAcquireAttackTarget on the attacker, and so does
-- sam_set_monster_target, so the test sets the player as the human's target and checks the AI keeps
-- it (a monster that dropped a non-enemy target would not fight back).
--
-- THE GRUBBER is goblin-bodied, which shops refuse to serve; it lists shopkeepers as neutral, which
-- must mean they trade, so a shopkeeper must not count the Grubber as an enemy.
--
-- TINS need someone to press Use, which an unattended run cannot. The test gives the player one
-- tin, takes away any tin opener, and waits 2 minutes while counting tins: the Wanderer's tin must
-- disappear when eaten, the Grubber's must not. If nobody tries, it says so and does not count it.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local race, me, px, py
local spawned = {}
local function spawnNear(name)
	for r = 2, 6 do
		for dx = -r, r do for dy = -r, r do
			if (math.abs(dx) == r or math.abs(dy) == r) and sam_is_spawnable(px + dx, py + dy) then
				local uid = sam_spawn_monster(px + dx, py + dy, name)
				if uid then spawned[#spawned + 1] = uid; return uid end
			end
		end end
	end
	return nil
end

-- sam_get_inventory reports the numeric item type; resolve the two names once.
local function idOf(name)
	local info = sam_get_item_info(name)
	return (info and info.type) or -1
end
local TIN, OPENER = -1, -1

local function countOf(t)
	local n = 0
	for _, it in ipairs(sam_get_inventory(0) or {}) do
		if it.type == t then n = n + it.count end
	end
	return n
end
local function tinCount() return countOf(TIN) end

local human
local phase, wait = nil, 0
local tinsBefore

local function finish()
	for _, uid in ipairs(spawned) do sam_remove_entity(uid) end
	sam_log(string.format("NEUTRAL RESULT: %d passed, %d FAILED (race %s)", pass, fail, tostring(race)))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function startTins()
	-- One tin, and no opener anywhere in the backpack.
	for _, it in ipairs(sam_get_inventory(0) or {}) do
		if it.type == OPENER then sam_remove_item(it.uid) end
	end
	sam_grant_item(0, "FOOD_TIN", 0, 4, 1)
	phase, wait = "tins", 5
end

local function startChecks()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)
	race = sam_get_race(0)
	sam_log("Race under test: " .. tostring(race))
	TIN, OPENER = idOf("FOOD_TIN"), idOf("TOOL_TINOPENER")

	if race == "neutraltest:wanderer" then
		human = spawnNear("human")
		local goblin = spawnNear("goblin")
		local gnome = spawnNear("gnome")
		check("a human, a goblin and a gnome to ask", human ~= nil and goblin ~= nil and gnome ~= nil,
			tostring(human) .. " " .. tostring(goblin) .. " " .. tostring(gnome))
		if human then
			check("NEUTRAL: I am not the human's enemy", sam_is_enemy(me, human) == false, tostring(sam_is_enemy(me, human)))
			check("NEUTRAL: the human is not my enemy", sam_is_enemy(human, me) == false, tostring(sam_is_enemy(human, me)))
			check("NEUTRAL: and not my friend either (vanilla makes a human my ally)", sam_is_friend(me, human) == false, tostring(sam_is_friend(me, human)))
			check("NEUTRAL: nor I the human's", sam_is_friend(human, me) == false, tostring(sam_is_friend(human, me)))
		end
		if goblin then
			check("ally AND neutral: neutral wins (not a friend)", sam_is_friend(me, goblin) == false, tostring(sam_is_friend(me, goblin)))
			check("ally AND neutral: and not an enemy", sam_is_enemy(goblin, me) == false, tostring(sam_is_enemy(goblin, me)))
		end
		if gnome then
			check("enemy AND neutral: enemy wins", sam_is_enemy(gnome, me) == true, tostring(sam_is_enemy(gnome, me)))
		end
		if goblin then sam_remove_entity(goblin) end
		if gnome then sam_remove_entity(gnome) end
		phase, wait = "watch", 150   -- three seconds beside a neutral human
	elseif race == "neutraltest:grubber" then
		local keeper = spawnNear("shopkeeper")
		check("a shopkeeper to ask", keeper ~= nil, tostring(keeper))
		if keeper then
			check("NEUTRAL SHOPKEEPER: a goblin-bodied race that lists shopkeepers as neutral is not their enemy",
				sam_is_enemy(keeper, me) == false, tostring(sam_is_enemy(keeper, me)))
		end
		startTins()
	else
		check("the test runs as neutraltest:wanderer or neutraltest:grubber (use --race)", false, tostring(race))
		finish()
	end
end

local startIn = nil
function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then startIn = 50 end
end

function on_tick(e)
	if startIn then
		startIn = startIn - 1
		if startIn == 0 then startIn = nil; startChecks() end
		return
	end
	if not phase then return end
	wait = wait - 1
	if phase == "watch" then
		if wait > 0 then
			if sam_get_monster_target(human) == 0 then
				check("NOT ON SIGHT: a neutral human stood beside me for three seconds without targeting me", false, "targeted at tick " .. (150 - wait))
				phase, wait = "retaliate_set", 1
			end
			return
		end
		check("NOT ON SIGHT: a neutral human stood beside me for three seconds without targeting me", true, "target " .. tostring(sam_get_monster_target(human)))
		phase, wait = "retaliate_set", 1
		return
	end
	if phase == "retaliate_set" then
		sam_set_monster_target(human, 0)   -- what a hit does to the one who was hit
		phase, wait = "retaliate", 50
		return
	end
	if phase == "retaliate" then
		if wait > 0 then return end
		check("FIGHTS BACK: a neutral human given me as its target (as a hit does) still has it a second later",
			sam_get_monster_target(human) == 0, "target " .. tostring(sam_get_monster_target(human)))
		sam_remove_entity(human)
		startTins()
		return
	end
	if phase == "tins" then
		if wait == 0 then
			tinsBefore = tinCount()
			check("TINS: one tin in the backpack and no opener", tinsBefore >= 1 and countOf(OPENER) == 0,
				tinsBefore .. " tin(s), " .. countOf(OPENER) .. " opener(s)")
			sam_log("Eat the tin now (Use it from the inventory or the hotbar). Waiting 2 minutes.")
			phase, wait = "tinwait", 6000
		end
		return
	end
	if phase == "tinwait" then
		local now = tinCount()
		if now < tinsBefore then
			if race == "neutraltest:wanderer" then
				check("TINS: the Wanderer (can_open_tins) ate a tin with no opener", true, tinsBefore .. " -> " .. now)
			else
				check("TINS: the Grubber (no can_open_tins) must NOT eat a tin with no opener", false, tinsBefore .. " -> " .. now)
			end
			phase = nil; finish(); return
		end
		if wait <= 0 then
			if race == "neutraltest:grubber" then
				sam_log("TINS: the Grubber's tin is still there after 2 minutes (" .. now .. "); if someone tried to eat it, the refusal worked.")
			else
				sam_log("SKIP  TINS: nobody tried to eat the tin.")
			end
			phase = nil; finish()
		end
	end
end
