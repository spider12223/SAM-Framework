-- RulesTest: proves the rules functions change what the ENGINE computes, not just what they
-- report, and that two mods using them stack instead of fighting.
--
-- WHY THESE CHECKS AND NOT SIMPLER ONES.
-- "It returned true" passes just as happily on a table the engine never reads, which is how
-- earlier self-verifying test mods passed on broken code. Every check below is a RELATIONSHIP a
-- wrong answer breaks, and every stat is read back THROUGH THE ENGINE'S OWN FUNCTION:
--
--   sam_get_effective_stat   runs statGetSTR and friends, the functions combat itself calls
--   sam_get_ac               runs AC(), the number the damage formula subtracts
--   sam_get_attack           runs getAttack(), the number the next swing uses
--
-- so a modifier the engine never sees fails here, whatever the setter returned.
--
-- THE CHECKS THAT CARRY THE BATCH.
--   * ORDER. (base + adds) * multipliers. Asserted as an exact integer, and the multiplier's id is
--     chosen to sort FIRST in the table, so an implementation that folded entry by entry lands on
--     base x 2 + adds instead. The cross-mod half repeats it across two mods.
--   * A monster's AC. AC() is handed a stat block and no entity, so a modifier keyed by uid has
--     nothing to match. It used to be stored and silently ignored.
--   * An AC MULTIPLIER on a player wearing armour. The seam used to sit before the gear was
--     added, so "AC x2" doubled CON alone.
--   * CROSS-MOD. With Rules Test B enabled, both mods use the same id and both count, and neither
--     can remove or clear the other's. Without ownership the second mod silently replaced the first.
--   * The XP curve's ARITHMETIC. After the level-up the remainder must be what the CURVE charged,
--     which vanilla's 100 cannot produce.
--   * LIFETIMES, across the stairs. Player modifiers survive a floor, monster tables do not, and a
--     new character inherits nothing from the last one.
--
-- Everything it spawns it removes; everything it modifies it takes back, except the markers it
-- deliberately leaves for the next floor's pass 1 to find.

local pass, fail, skip = 0, 0, 0
local failures = {}

local function check(name, ok, saw)
	if ok then
		pass = pass + 1
		sam_log("PASS  " .. name .. "   (" .. tostring(saw) .. ")")
	else
		fail = fail + 1
		failures[#failures + 1] = name
		sam_log("FAIL  " .. name .. "   (" .. tostring(saw) .. ")")
	end
end

local function note(why)
	skip = skip + 1
	sam_log("SKIP  " .. why)
end

local function isnum(v) return type(v) == "number" end

local function near(a, b, tol)
	if not isnum(a) or not isnum(b) then return false end
	return math.abs(a - b) <= (tol or 0.0001)
end

-- The engine truncates toward zero when it casts a modified stat back to an integer.
local function trunc(x) if x >= 0 then return math.floor(x) else return math.ceil(x) end end

--------------------------------------------------------------------------------
-- Readers.

local SIX = { "STR", "DEX", "CON", "INT", "PER", "CHR" }

local function eff(uid, stat) return sam_get_effective_stat(uid, stat) end

local function snapshot(uid)
	local t = {}
	for _, s in ipairs(SIX) do t[s] = sam_get_effective_stat(uid, s) end
	t.AC = sam_get_ac(uid)
	t.ATTACK = sam_get_attack(uid)
	return t
end

local function same(a, b)
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	return true
end

local function diff(a, b)
	local out = {}
	for k, v in pairs(a) do
		if b[k] ~= v then out[#out + 1] = k .. " " .. tostring(v) .. "->" .. tostring(b[k]) end
	end
	return (#out == 0) and "identical" or table.concat(out, ", ")
end

local function allNumbers(t)
	for _, v in pairs(t) do if not isnum(v) then return false end end
	return true
end

local function mdur(uid, e) return sam_get_monster_effect_duration(uid, e) end
local function mstr(uid, e) return sam_get_monster_effect_strength(uid, e) end

--------------------------------------------------------------------------------
-- Where to put test creatures.

local function tilesAround(px, py, rmin, rmax, wanted)
	local found = {}
	for r = rmin, rmax do
		for dx = -r, r do
			for dy = -r, r do
				if math.abs(dx) == r or math.abs(dy) == r then
					if sam_is_spawnable(px + dx, py + dy) then
						found[#found + 1] = { x = px + dx, y = py + dy }
						if #found >= wanted then return found end
					end
				end
			end
		end
	end
	return found
end

--------------------------------------------------------------------------------
-- Talking to Rules Test B. The hook is delivered to B under B's own namespace, and B answers in
-- per-player data before sam_fire_hook returns.

local CMD = "rulestest:cmd"

local function toB(player, t)
	t.player = player
	sam_set_player_data(player, "rulestestb_ack", "")
	sam_fire_hook(CMD, t)
	return sam_get_player_data(player, "rulestestb_ack")
end

--------------------------------------------------------------------------------
-- State. Everything a later pass reads is declared up here: a `local function` further down is a
-- NEW local created after the code above it was compiled, so a call to it from above resolves to a
-- nil global and silently never runs. That is exactly what happened to Batch3Test.

local state = {}
local carry = nil          -- markers the previous floor left for this one
local gate = { mode = "off", target = nil, effect = nil, seen = nil, other = 0, nestResult = nil }
local lvl = { fired = 0, level = nil, watching = false }
local speedRun = nil       -- the monster speed window
local walk = nil           -- the player speed window (pass 3)

local phase2, phaseXp, startMonsterSpeed, finishMonsterSpeed, finishRun, startWalk

-- Timers survive the stairs, and `state` is replaced on every floor. A pass scheduled on one floor
-- that fired on the next would test the new floor's rats with the old floor's expectations -- or
-- print a result and leave markers in the middle of the new run. So each timer remembers which
-- run scheduled it and does nothing if that run is over.
local function later(id, ticks, fn)
	local run = state
	sam_set_timer(id, ticks, function() if state == run then fn() end end)
end

--------------------------------------------------------------------------------
-- What the previous floor, or the previous run, left behind.

local function carryChecks(player, me, rat)
	if carry == nil then return end
	local sameRun = sam_get_player_data(player, "rulestest_run") == "same"
	sam_set_player_data(player, "rulestest_run", "")

	if sameRun then
		sam_log("---- what the previous floor left behind ----")
		local m = sam_get_stat_modifier(player, "STR", "rulestest_carry")
		check("LIFETIME a player's modifier survived the stairs",
			m ~= nil and m.add == 1, m and tostring(m.add) or "nil")
		-- The new body. A player's entity is rebuilt on every floor, so a modifier keyed by the old
		-- uid would read back fine above and reach nothing.
		local before = eff(me, "STR")
		local n = sam_remove_stat_modifier(player, "rulestest_carry")
		check("CONSEQUENCE and it reached the player's NEW body",
			n == 1 and isnum(before) and before - eff(me, "STR") == 1,
			tostring(n) .. " removed, STR " .. tostring(before) .. " -> " .. tostring(eff(me, "STR")))
		check("LIFETIME a player's immunity survived the stairs",
			sam_is_immune(me, "SLOW") == true, tostring(sam_is_immune(me, "SLOW")))
		check("LIFETIME a monster's modifier died with the floor",
			sam_remove_monster_stat_modifier(carry.oldRat, "rulestest_carry") == 0, "uid " .. tostring(carry.oldRat))
		check("LIFETIME a species immunity survived the floor",
			rat ~= nil and sam_is_immune(rat, "PARALYZED") == true, "a new rat")
		-- Three were left: the player's SLOW, the species' PARALYZED, and one creature's CONFUSED.
		-- The creature's is keyed by a uid the new floor may hand to something else, so it must be
		-- gone. It used to be documented as dying with the floor and never actually cleared.
		local n2 = sam_clear_immunities()
		check("REGRESSION the per-creature immunity died with the floor too (2 left, not 3)",
			n2 == 2, tostring(n2) .. " cleared")
	else
		sam_log("---- what the previous RUN left behind (this is a new character) ----")
		check("REGRESSION a new character does not inherit the last one's modifier",
			sam_get_stat_modifier(player, "STR", "rulestest_carry") == nil, "rulestest_carry")
		check("REGRESSION a new character does not inherit the last one's immunity",
			sam_is_immune(me, "SLOW") == false, tostring(sam_is_immune(me, "SLOW")))
		check("LIFETIME monster tables are gone as well",
			sam_remove_monster_stat_modifier(carry.oldRat, "rulestest_carry") == 0, "uid " .. tostring(carry.oldRat))
		-- A species immunity is a RULE, the kind a mod declares once when it loads. Clearing it per
		-- run would silently undo that mod from the second run on.
		check("LIFETIME a species immunity is a rule, and survives a new run",
			rat ~= nil and sam_is_immune(rat, "PARALYZED") == true, "a new rat")
		local n2 = sam_clear_immunities()
		check("LIFETIME ... and is the only immunity left", n2 == 1, tostring(n2) .. " cleared")
	end
	carry = nil
end

--------------------------------------------------------------------------------
-- Two mods, one word. Needs Rules Test B.

local function crossMod(player, me, base, rat)
	if toB(player, { op = "ping" }) ~= "pong" then
		note("Rules Test B is not enabled, so the sixteen cross-mod checks did not happen. They"
			.. " are the ones that prove two mods stack instead of overwriting each other.")
		skip = skip + 15
		return
	end
	sam_log("---- two mods, one id ----")

	-- ORDER across mods. This mod's entries sort before Rules Test B's in the table, so an
	-- implementation that folded mod by mod would multiply first and land on base x 2 + 3. The
	-- multiplier stays on THIS side: sam_fire_hook carries numbers as integers, so a 0.5 sent to
	-- the other mod would arrive as 0.
	sam_add_stat_modifier(player, "STR", "order_mult", 0, 2)
	toB(player, { op = "add", stat = "STR", id = "order_add", add = 3 })
	check("CROSS-MOD ORDER another mod's add lands before my multiplier: (base + 3) x 2",
		eff(me, "STR") == (base.STR + 3) * 2,
		tostring(eff(me, "STR")) .. ", wanted (" .. tostring(base.STR) .. " + 3) x 2")
	sam_remove_stat_modifier(player, "order_mult")
	toB(player, { op = "remove", id = "order_add" })

	sam_add_stat_modifier(player, "STR", "shared", 2)
	toB(player, { op = "add", stat = "STR", id = "shared", add = 3 })
	check("CROSS-MOD two mods using the same id BOTH count",
		eff(me, "STR") == base.STR + 5, tostring(base.STR) .. " -> " .. tostring(eff(me, "STR")) .. ", wanted +5")
	local mine = sam_get_stat_modifier(player, "STR", "shared")
	check("CROSS-MOD my readback is my own entry, not the other mod's",
		mine ~= nil and mine.add == 2, mine and tostring(mine.add) or "nil")
	check("CROSS-MOD the other mod reads back its own",
		toB(player, { op = "get", stat = "STR", id = "shared" }) == "3", "wanted 3")
	check("CROSS-MOD the other mod's remove takes back only its own",
		toB(player, { op = "remove", id = "shared" }) == "1" and eff(me, "STR") == base.STR + 2,
		tostring(eff(me, "STR")))

	toB(player, { op = "add", stat = "STR", id = "theirs", add = 3 })
	local mineCleared = sam_clear_stat_modifiers(player)
	check("CROSS-MOD my teardown took back mine and only mine",
		mineCleared == 1 and eff(me, "STR") == base.STR + 3,
		tostring(mineCleared) .. " cleared, STR " .. tostring(eff(me, "STR")))
	check("CROSS-MOD the other mod's teardown is its own to do",
		toB(player, { op = "clear" }) == "1" and eff(me, "STR") == base.STR, tostring(eff(me, "STR")))

	sam_set_immunity(player, "SLOW")
	toB(player, { op = "immune", effect = "SLOW", on = 1 })
	sam_set_immunity(player, "SLOW", false)
	check("CROSS-MOD my letting go does not cancel the other mod's immunity",
		sam_is_immune(me, "SLOW") == true, tostring(sam_is_immune(me, "SLOW")))
	check("CONSEQUENCE and the effect is still refused",
		sam_apply_effect(player, "SLOW", 60) == false and sam_get_effect_duration(player, "SLOW") == 0,
		tostring(sam_get_effect_duration(player, "SLOW")))
	check("CROSS-MOD my sam_clear_immunities leaves the other mod's alone",
		sam_clear_immunities() == 0 and sam_is_immune(me, "SLOW") == true, tostring(sam_is_immune(me, "SLOW")))
	check("CROSS-MOD the other mod's clear ends it",
		toB(player, { op = "clear_imm" }) == "1" and sam_is_immune(me, "SLOW") == false,
		tostring(sam_is_immune(me, "SLOW")))

	-- A species rule, held by both mods at once.
	sam_set_species_immunity("rat", "BLIND")
	toB(player, { op = "species", species = "rat", effect = "BLIND", on = 1 })
	sam_set_species_immunity("rat", "BLIND", false)
	check("CROSS-MOD a species rule the other mod also holds survives my letting go",
		rat ~= nil and sam_is_immune(rat, "BLIND") == true, tostring(rat and sam_is_immune(rat, "BLIND")))
	check("CROSS-MOD and ends when the other mod lets go too",
		toB(player, { op = "species", species = "rat", effect = "BLIND", on = 0 }) == "true"
			and rat ~= nil and sam_is_immune(rat, "BLIND") == false, tostring(rat and sam_is_immune(rat, "BLIND")))

	-- The XP curve. One threshold per level, but each mod's entries are its own: the newest is in
	-- force, and a mod's clear lets the other's show through instead of wiping it.
	local L = sam_get_stat(player, "LVL") + 50
	toB(player, { op = "xp_set", level = L, threshold = 300 })
	sam_set_xp_curve(L, 200)
	check("CROSS-MOD for one level the newest curve entry is in force",
		sam_get_xp_threshold(L) == 200, tostring(sam_get_xp_threshold(L)))
	check("CROSS-MOD my curve clear takes back mine, and the other mod's shows through",
		sam_clear_xp_curve() == 1 and sam_get_xp_threshold(L) == 300, tostring(sam_get_xp_threshold(L)))
	check("CROSS-MOD the other mod's curve clear is its own",
		toB(player, { op = "xp_clear" }) == "1" and sam_get_xp_threshold(L) == 100, tostring(sam_get_xp_threshold(L)))
end

--------------------------------------------------------------------------------
-- The XP curve's table. The level-up it causes is pass 2.

local function xpTable(player)
	sam_log("---- the XP curve ----")
	local L0 = sam_get_stat(player, "LVL")
	local function thr(l) return sam_get_xp_threshold(l) end
	check("VANILLA with no curve every level costs 100",
		thr(L0) == 100 and thr(L0 + 7) == 100, tostring(thr(L0)) .. " / " .. tostring(thr(L0 + 7)))
	check("sam_set_xp_curve(-1, 50) sets the flat threshold", sam_set_xp_curve(-1, 50) == true, "-1 -> 50")
	check("FLAT every level now costs 50", thr(L0) == 50 and thr(L0 + 7) == 50,
		tostring(thr(L0)) .. " / " .. tostring(thr(L0 + 7)))
	check("sam_set_xp_curve names one level", sam_set_xp_curve(L0, 200) == true, tostring(L0) .. " -> 200")
	check("OVERRIDE the named level costs 200, and the next one still the flat 50",
		thr(L0) == 200 and thr(L0 + 1) == 50, tostring(thr(L0)) .. " / " .. tostring(thr(L0 + 1)))
	check("BOUNDARY a threshold of 0 is refused (it would level the player up on every tick, forever)",
		sam_set_xp_curve(L0, 0) == false, "0")
	check("BOUNDARY a negative threshold is refused", sam_set_xp_curve(L0, -10) == false, "-10")
	check("BOUNDARY a level past 1000 is refused", sam_set_xp_curve(1001, 50) == false, "1001")
	check("BOUNDARY a level below -1 is refused", sam_set_xp_curve(-2, 50) == false, "-2")
	check("the refusals changed nothing", thr(L0) == 200 and thr(L0 + 1) == 50,
		tostring(thr(L0)) .. " / " .. tostring(thr(L0 + 1)))
	check("sam_clear_xp_curve reports the two levels it held", sam_clear_xp_curve() == 2, "2")
	check("ROUND TRIP back to a flat 100", thr(L0) == 100 and thr(L0 + 1) == 100, tostring(thr(L0)))

	-- (int)luaL_checkinteger used to wrap: 5e9 EXP arrived as 705 million.
	local e0 = sam_get_stat(player, "EXP")
	check("BOUNDARY an XP amount past 32 bits raises instead of wrapping",
		pcall(sam_grant_xp, player, 5000000000) == false and sam_get_stat(player, "EXP") == e0,
		tostring(sam_get_stat(player, "EXP")))
	check("BOUNDARY a threshold past 32 bits raises instead of wrapping",
		pcall(sam_set_xp_curve, -1, 5000000000) == false and thr(L0) == 100, tostring(thr(L0)))
end

--------------------------------------------------------------------------------
local function phase1(player)
	sam_log("======== rules checks: the Lua half, pass 1 ========")

	local me = sam_get_player_uid(player)
	if me == nil then sam_log("FAIL  no player uid; the rest cannot run") return end
	local px, py = sam_get_position(me)
	if px == nil then sam_log("FAIL  no player position; the rest cannot run") return end
	state.player, state.me = player, me

	-- A walking test cut short by the stairs would otherwise leave its speed boost behind.
	sam_remove_stat_modifier(player, "rulestest_walk")
	sam_set_player_data(0, "rulestest_js_ran", "")
	sam_set_player_data(0, "rulestest_js_mode", "off")

	-- Creatures first: the carry checks need a rat to ask about the species rule. Three tiles out
	-- at least, and held still below, so neither can reach the player and be killed before pass 2
	-- measures it -- a dead rat aborted all of pass 2 on perfectly correct code.
	local spots = tilesAround(px, py, 3, 6, 2)
	if #spots < 2 then spots = tilesAround(px, py, 1, 6, 2) end
	if #spots < 2 then sam_log("FAIL  could not find two clear tiles near the player; the rest cannot run") return end
	local ratA = sam_spawn_monster(spots[1].x, spots[1].y, "rat")
	local ratB = sam_spawn_monster(spots[2].x, spots[2].y, "rat")
	check("two rats were spawned to test on", ratA ~= nil and ratB ~= nil,
		tostring(ratA) .. " / " .. tostring(ratB))
	if ratA == nil or ratB == nil then return end
	state.ratA, state.ratB = ratA, ratB

	carryChecks(player, me, ratA)

	-- A clean slate. Anything a run cut short left in this mod's tables would throw off every
	-- count below. These are all this mod's own, so nothing another mod made is touched.
	sam_clear_stat_modifiers()
	sam_clear_immunities()
	sam_clear_xp_curve()

	-- SPEED x0 on a monster zeroes the one factor all its movement multiplies by. Taken off at the
	-- top of pass 2, before anything on these rats is measured, and put back after.
	sam_add_monster_stat_modifier(ratA, "SPEED", "hold", 0, 0)
	sam_add_monster_stat_modifier(ratB, "SPEED", "hold", 0, 0)

	----------------------------------------------------------------------------
	sam_log("---- stat modifiers on the player ----")
	local base = snapshot(me)
	local raw = {}
	for _, s in ipairs(SIX) do raw[s] = sam_get_stat(player, s) end
	check("the engine readers answer numbers for all eight", allNumbers(base),
		"STR " .. tostring(base.STR) .. ", AC " .. tostring(base.AC) .. ", attack " .. tostring(base.ATTACK))

	check("sam_add_stat_modifier accepts a well-formed modifier",
		sam_add_stat_modifier(player, "STR", "rt_a", 3) == true, "STR +3")
	check("CONSEQUENCE the engine's STR rose by exactly 3",
		eff(me, "STR") == base.STR + 3, tostring(base.STR) .. " -> " .. tostring(eff(me, "STR")))
	sam_add_stat_modifier(player, "STR", "rt_b", 2)
	check("STACKING a second id adds on top of the first",
		eff(me, "STR") == base.STR + 5, tostring(eff(me, "STR")))
	sam_add_stat_modifier(player, "STR", "rt_a", 4)
	check("REPLACE re-adding an id replaces it rather than stacking (+6, not +9)",
		eff(me, "STR") == base.STR + 6, tostring(eff(me, "STR")))

	local rb = sam_get_stat_modifier(player, "STR", "rt_a")
	check("READBACK sam_get_stat_modifier reports the replaced value",
		rb ~= nil and rb.add == 4 and rb.multiply == 1,
		rb and (tostring(rb.add) .. " x" .. tostring(rb.multiply)) or "nil")
	check("READBACK an id never added reads nil", sam_get_stat_modifier(player, "STR", "rt_never") == nil, "nil")
	check("READBACK an id added to STR is not on DEX", sam_get_stat_modifier(player, "DEX", "rt_a") == nil, "nil")

	-- (base + 6) * 2 and base * 2 + 6 always differ by exactly 6, so this cannot pass by luck. The
	-- id "rt_0mul" sorts BEFORE rt_a and rt_b, so an implementation that folded the table entry by
	-- entry would multiply first and land on base * 2 + 6.
	sam_add_stat_modifier(player, "STR", "rt_0mul", 0, 2)
	check("ORDER the adds are summed first and the multiplier applies to the total",
		eff(me, "STR") == (base.STR + 6) * 2,
		tostring(eff(me, "STR")) .. ", wanted (" .. tostring(base.STR) .. " + 6) x 2")

	local others = true
	for _, s in ipairs({ "DEX", "CON", "INT", "PER", "CHR" }) do
		if eff(me, s) ~= base[s] then others = false end
	end
	check("ISOLATION a STR modifier leaves the other five alone", others, "DEX CON INT PER CHR")
	check("NON-DESTRUCTIVE the raw character sheet is untouched",
		sam_get_stat(player, "STR") == raw.STR, tostring(sam_get_stat(player, "STR")) .. " vs " .. tostring(raw.STR))

	-- STR feeds the player's melee attack as a multiplier on the weapon. A rapier reads DEX instead,
	-- and an attack of 0 has nothing to multiply. Whether to skip is decided from THOSE facts, before
	-- looking at the result: deciding it from an unchanged attack would report a getAttack that
	-- ignored the modifier as "this weapon does not scale".
	local atkNow = sam_get_attack(me)
	local weapon = string.upper(tostring(sam_get_equipped_item(player, "WEAPON") or ""))
	if weapon:find("RAPIER", 1, true) then
		note("a rapier scales with DEX, not STR, so STR reaching the attack was not shown")
	elseif not isnum(base.ATTACK) or base.ATTACK <= 0 then
		note("the player's attack is 0, so there was nothing for STR to multiply")
	else
		check("CONSEQUENCE the raised STR reached the melee attack the next swing uses",
			isnum(atkNow) and atkNow > base.ATTACK, tostring(base.ATTACK) .. " -> " .. tostring(atkNow))
	end

	check("sam_remove_stat_modifier takes back one id from one stat",
		sam_remove_stat_modifier(player, "rt_a") == 1, "rt_a")
	check("CONSEQUENCE and only that one: (base + 2) x 2 remains",
		eff(me, "STR") == (base.STR + 2) * 2, tostring(eff(me, "STR")))
	check("an id already taken back answers 0", sam_remove_stat_modifier(player, "rt_a") == 0, "0")
	sam_add_stat_modifier(player, "DEX", "rt_multi", 1)
	sam_add_stat_modifier(player, "CON", "rt_multi", 1)
	check("ROUND TRIP one id on two stats comes off both and is counted as two",
		sam_remove_stat_modifier(player, "rt_multi") == 2 and eff(me, "DEX") == base.DEX and eff(me, "CON") == base.CON,
		tostring(eff(me, "DEX")) .. " / " .. tostring(eff(me, "CON")))
	local cleared = sam_clear_stat_modifiers(player)
	check("sam_clear_stat_modifiers reports the two still held", cleared == 2, tostring(cleared))
	local afterClear = snapshot(me)
	check("RESTORE after the clear all eight are exactly where they started",
		same(base, afterClear), diff(base, afterClear))

	check("a lowercase stat name is accepted", sam_add_stat_modifier(player, "str", "rt_case", 1) == true
		and eff(me, "STR") == base.STR + 1, tostring(eff(me, "STR")))
	sam_remove_stat_modifier(player, "rt_case")

	----------------------------------------------------------------------------
	-- AC and attack, read through the functions the damage formula calls.
	sam_add_stat_modifier(player, "AC", "rt_ac", 5)
	check("CONSEQUENCE an AC modifier moves the number the damage formula subtracts",
		sam_get_ac(me) == base.AC + 5, tostring(base.AC) .. " -> " .. tostring(sam_get_ac(me)))
	sam_add_stat_modifier(player, "CON", "rt_con", 2)
	check("CONSEQUENCE CON feeds AC, so a CON modifier reaches it as well",
		sam_get_ac(me) == base.AC + 7, tostring(sam_get_ac(me)))
	sam_remove_stat_modifier(player, "rt_con")
	sam_remove_stat_modifier(player, "rt_ac")
	check("ROUND TRIP AC is back where it started", sam_get_ac(me) == base.AC, tostring(sam_get_ac(me)))

	-- The multiplier has to scale the WHOLE armour class. It used to be applied before the gear was
	-- added, so it scaled CON alone. A player with no armour cannot tell the two apart.
	sam_add_stat_modifier(player, "AC", "rt_acx", 0, 2)
	local acx = sam_get_ac(me)
	sam_remove_stat_modifier(player, "rt_acx")
	if base.AC ~= base.CON then
		check("REGRESSION an AC multiplier scales the whole armour class, gear included",
			acx == trunc(base.AC * 2), tostring(base.AC) .. " x2 -> " .. tostring(acx))
	else
		check("an AC multiplier doubles the armour class", acx == trunc(base.AC * 2), tostring(acx))
		note("the player's AC is all CON (no armour worn), so the gear half of the multiplier was not shown")
	end

	sam_add_stat_modifier(player, "ATTACK", "rt_atk", 4)
	check("CONSEQUENCE an ATTACK modifier moves sam_get_attack by exactly its amount",
		sam_get_attack(me) == base.ATTACK + 4, tostring(base.ATTACK) .. " -> " .. tostring(sam_get_attack(me)))
	-- Sorts before rt_atk, for the same reason as rt_0mul above: base x 0.5 + 4 is not the answer.
	sam_add_stat_modifier(player, "ATTACK", "rt_0half", 0, 0.5)
	check("MULTIPLY a half multiplier halves the total, adds included",
		sam_get_attack(me) == trunc((base.ATTACK + 4) * 0.5), tostring(sam_get_attack(me)))
	sam_clear_stat_modifiers(player)

	-- SPEED is stored and read back here. Its consequence needs someone walking: pass 3.
	check("sam_add_stat_modifier accepts SPEED",
		sam_add_stat_modifier(player, "SPEED", "rt_speed", 0, 1.5) == true, "x1.5")
	local sp = sam_get_stat_modifier(player, "SPEED", "rt_speed")
	check("READBACK SPEED reads back as a multiplier", sp ~= nil and near(sp.multiply, 1.5) and sp.add == 0,
		sp and tostring(sp.multiply) or "nil")
	sam_remove_stat_modifier(player, "rt_speed")

	----------------------------------------------------------------------------
	-- Refusals. Each one leaves nothing behind, checked at the end.
	check("BOUNDARY a stat outside the nine is refused", sam_add_stat_modifier(player, "LUCK", "rt_x", 1) == false, "LUCK")
	check("BOUNDARY LVL is refused: it is stored, not computed", sam_add_stat_modifier(player, "LVL", "rt_x", 1) == false, "LVL")
	check("BOUNDARY an empty id is refused", sam_add_stat_modifier(player, "STR", "", 1) == false, "''")
	check("BOUNDARY a negative multiplier is refused", sam_add_stat_modifier(player, "STR", "rt_x", 0, -1) == false, "x-1")
	check("BOUNDARY a NaN is refused before it can reach damage", sam_add_stat_modifier(player, "STR", "rt_x", 0 / 0) == false, "nan")
	check("BOUNDARY an infinite multiplier is refused", sam_add_stat_modifier(player, "STR", "rt_x", 0, math.huge) == false, "inf")
	check("BOUNDARY a player slot that does not exist is refused", sam_add_stat_modifier(99, "STR", "rt_x", 1) == false, "99")
	-- A player's speed factor is around 10 to 20 and a monster's movement factor 0 to 1, so the
	-- same +1 would be +6% on one and +100% on the other. SPEED takes a multiplier and nothing else.
	check("BOUNDARY SPEED refuses an add: it takes a multiplier only",
		sam_add_stat_modifier(player, "SPEED", "rt_x", 1) == false, "SPEED +1")
	check("BOUNDARY an add far past any stat the game has is refused",
		sam_add_stat_modifier(player, "STR", "rt_x", 20000) == false, "+20000")
	check("BOUNDARY a multiplier past 100 is refused", sam_add_stat_modifier(player, "STR", "rt_x", 0, 200) == false, "x200")
	-- Lua used to cast with (int) and wrap: 4294967296 became player slot 0.
	check("BOUNDARY a player index past 32 bits raises instead of wrapping to slot 0",
		pcall(sam_add_stat_modifier, 4294967296, "STR", "rt_x", 1) == false, "4294967296")
	local afterRefusals = snapshot(me)
	check("the refusals left nothing behind",
		same(base, afterRefusals) and sam_get_stat_modifier(player, "STR", "rt_x") == nil, diff(base, afterRefusals))

	crossMod(player, me, base, ratA)
	xpTable(player)

	sam_log("---- pass 1 done; pass 2 in two seconds, once the rats have ticked ----")
	later("rulestest_p2", 100, function() phase2() end)
end

--------------------------------------------------------------------------------
-- Pass 2. A monster finishes initialising on its FIRST actMonster tick, not at spawn, so anything
-- measured on a rat waits for this.

local function monsterMods(player, me, ratA, ratB)
	sam_log("---- stat modifiers on a monster ----")
	-- The hold comes off first: it is this mod's own entry, and every count below would include it.
	sam_remove_monster_stat_modifier(ratA, "hold")
	sam_remove_monster_stat_modifier(ratB, "hold")
	local a0, b0 = snapshot(ratA), snapshot(ratB)
	check("the engine readers answer numbers for a monster", allNumbers(a0), "rat A")
	local rawA = sam_get_monster_stat(ratA, "STR")
	local meSTR = eff(me, "STR")

	check("sam_add_monster_stat_modifier accepts a living monster",
		sam_add_monster_stat_modifier(ratA, "STR", "m_str", 5) == true, "STR +5")
	check("CONSEQUENCE the rat's engine STR rose by exactly 5",
		eff(ratA, "STR") == a0.STR + 5, tostring(a0.STR) .. " -> " .. tostring(eff(ratA, "STR")))
	-- A monster adds STR straight onto its attack, so the same 5 has to arrive there too. This is
	-- the modifier reaching real combat math, not just the stat reader.
	check("ARITHMETIC a monster adds STR straight onto its attack: +5 there as well",
		sam_get_attack(ratA) == a0.ATTACK + 5, tostring(a0.ATTACK) .. " -> " .. tostring(sam_get_attack(ratA)))
	local b1 = snapshot(ratB)
	check("ISOLATION the other rat is untouched", same(b0, b1), diff(b0, b1))
	check("NON-DESTRUCTIVE the rat's raw STR is untouched",
		sam_get_monster_stat(ratA, "STR") == rawA, tostring(sam_get_monster_stat(ratA, "STR")))

	-- The one that used to be stored and ignored. AC() is handed a stat block and no entity.
	sam_add_monster_stat_modifier(ratA, "CON", "m_con", 3)
	check("REGRESSION CON reaches a monster's AC, although AC() is handed no entity",
		sam_get_ac(ratA) == a0.AC + 3, tostring(a0.AC) .. " -> " .. tostring(sam_get_ac(ratA)))
	check("sam_add_monster_stat_modifier accepts AC", sam_add_monster_stat_modifier(ratA, "AC", "m_ac", 7) == true, "AC +7")
	check("REGRESSION a monster's AC modifier is applied (it used to be stored and ignored)",
		sam_get_ac(ratA) == a0.AC + 10, tostring(sam_get_ac(ratA)) .. ", wanted " .. tostring(a0.AC + 10))
	check("ISOLATION ... and only to that monster", sam_get_ac(ratB) == b0.AC, tostring(sam_get_ac(ratB)))

	sam_add_monster_stat_modifier(ratA, "ATTACK", "m_atk", 4)
	check("CONSEQUENCE an ATTACK modifier lands after STR has been folded in (+9 in all)",
		sam_get_attack(ratA) == a0.ATTACK + 9, tostring(sam_get_attack(ratA)))
	check("sam_remove_monster_stat_modifier takes back one id",
		sam_remove_monster_stat_modifier(ratA, "m_str") == 1
			and eff(ratA, "STR") == a0.STR and sam_get_attack(ratA) == a0.ATTACK + 4,
		tostring(eff(ratA, "STR")) .. " / " .. tostring(sam_get_attack(ratA)))

	-- Refusals. A writer that stores a uid naming nothing says yes and changes nothing.
	check("BOUNDARY a player's uid is refused: players have their own function",
		sam_add_monster_stat_modifier(me, "STR", "m_x", 1) == false and eff(me, "STR") == meSTR, "player uid")
	check("BOUNDARY a uid that names nothing is refused rather than stored",
		sam_add_monster_stat_modifier(9999999, "STR", "m_x", 1) == false, "9999999")
	check("BOUNDARY uid 0 is refused", sam_add_monster_stat_modifier(0, "STR", "m_x", 1) == false, "0")
	check("BOUNDARY an unknown stat is refused for a monster too",
		sam_add_monster_stat_modifier(ratA, "LUCK", "m_x", 1) == false, "LUCK")

	local n = sam_clear_stat_modifiers()
	local a2 = snapshot(ratA)
	check("sam_clear_stat_modifiers() with no player takes back the monster entries too",
		n == 3 and same(a0, a2), tostring(n) .. " cleared; " .. diff(a0, a2))
end

local function effectChecks(player, me, ratA, ratB)
	sam_log("---- the effect gate ----")
	for _, r in ipairs({ ratA, ratB }) do
		for _, e in ipairs({ "CONFUSED", "BLIND", "PARALYZED" }) do sam_remove_monster_effect(r, e) end
	end
	sam_remove_effect(player, "SLOW")
	sam_remove_effect(player, "FAST")

	-- Measured, not assumed: what an apply does with nothing in its way.
	-- The payload is read from the FIRST event after arming, whatever it names. The handler's own
	-- filter matches on uid and effect, so a payload it recorded could never have failed a uid or a
	-- name check: a wrong one would only have shown up as "never fired".
	gate.mode, gate.target, gate.effect, gate.seen = "observe", ratB, "CONFUSED", nil
	gate.armed, gate.first = true, nil
	check("BASELINE with no rule in the way the effect lands",
		sam_apply_monster_effect(ratB, "CONFUSED", 500) == true, "CONFUSED")
	check("BASELINE for exactly the ticks asked", mdur(ratB, "CONFUSED") == 500, tostring(mdur(ratB, "CONFUSED")))
	check("BASELINE at strength 1", mstr(ratB, "CONFUSED") == 1, tostring(mstr(ratB, "CONFUSED")))

	local s = gate.first
	check("on_before_effect_applied fired for a scripted apply", s ~= nil, s and "fired" or "never")
	if s ~= nil then
		check("PAYLOAD uid names the creature", s.uid == ratB, tostring(s.uid) .. " vs " .. tostring(ratB))
		check("PAYLOAD player is -1 for a monster", s.player == -1, tostring(s.player))
		check("PAYLOAD effect_name names the effect", s.name == "CONFUSED", tostring(s.name))
		check("PAYLOAD effect carries the numeric id as well", isnum(s.effect) and s.effect > 0, tostring(s.effect))
		check("PAYLOAD strength and duration are what was asked",
			s.strength == 1 and s.duration == 500, tostring(s.strength) .. " / " .. tostring(s.duration))
		check("PAYLOAD was_active is 0 for an effect that was off", s.was_active == 0, tostring(s.was_active))
		check("PAYLOAD immune is 0 when no table says otherwise", s.immune == 0, tostring(s.immune))
	else
		skip = skip + 7
	end
	gate.seen = nil
	sam_apply_monster_effect(ratB, "CONFUSED", 100)
	check("PAYLOAD was_active is 1 for an effect applied on top of itself",
		gate.seen ~= nil and gate.seen.was_active == 1, gate.seen and tostring(gate.seen.was_active) or "never")
	sam_remove_monster_effect(ratB, "CONFUSED")

	gate.target, gate.effect, gate.seen = me, "FAST", nil
	gate.armed, gate.first = true, nil
	sam_apply_effect(player, "FAST", 50)
	local f = gate.first
	check("PAYLOAD for a player, uid is their body, player their slot, and the name FAST",
		f ~= nil and f.uid == me and f.player == player and f.name == "FAST",
		f and (tostring(f.uid) .. " / " .. tostring(f.player) .. " / " .. tostring(f.name)) or "never")
	sam_remove_effect(player, "FAST")

	gate.target, gate.effect = ratB, "CONFUSED"
	gate.mode = "veto"
	check("VETO returning false from the handler refuses the effect",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == false and mdur(ratB, "CONFUSED") == 0,
		tostring(mdur(ratB, "CONFUSED")))
	gate.mode = "observe"
	check("NO LATCH the veto did not leak into the next apply",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == true and mdur(ratB, "CONFUSED") > 0,
		tostring(mdur(ratB, "CONFUSED")))
	-- A gate over removals would trap a creature in whatever it carried. The handler is still set
	-- to veto here, and must not even be asked.
	gate.mode, gate.seen = "veto", nil
	sam_remove_monster_effect(ratB, "CONFUSED")
	check("REMOVAL is never gated, so a veto cannot trap a creature in an effect",
		mdur(ratB, "CONFUSED") == 0 and gate.seen == nil,
		tostring(mdur(ratB, "CONFUSED")) .. (gate.seen and ", handler was asked" or ""))

	gate.mode = "duration"
	check("REWRITE the duration the handler wrote is the one the engine stored",
		sam_apply_monster_effect(ratB, "CONFUSED", 500) == true and mdur(ratB, "CONFUSED") == 123,
		tostring(mdur(ratB, "CONFUSED")) .. ", asked 500, handler wrote 123")
	sam_remove_monster_effect(ratB, "CONFUSED")
	gate.mode = "strength"
	check("REWRITE the strength the handler wrote is the one the engine stored",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == true and mstr(ratB, "CONFUSED") == 3,
		tostring(mstr(ratB, "CONFUSED")) .. ", handler wrote 3")
	sam_remove_monster_effect(ratB, "CONFUSED")
	gate.mode = "zero"
	check("REWRITE strength 0 means do not apply after all",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == false and mdur(ratB, "CONFUSED") == 0,
		tostring(mdur(ratB, "CONFUSED")))
	-- The engine only counts DOWN a timer above zero, so a 0 used to leave the effect on forever.
	gate.mode = "dur_zero"
	check("REWRITE a duration of 0 refuses the effect (it used to make it permanent)",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == false and mdur(ratB, "CONFUSED") == 0,
		tostring(mdur(ratB, "CONFUSED")))
	gate.mode = "dur_perm"
	check("REWRITE a negative duration makes it permanent, stored as -1",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == true and mdur(ratB, "CONFUSED") == -1,
		tostring(mdur(ratB, "CONFUSED")))
	sam_remove_monster_effect(ratB, "CONFUSED")
	check("a permanent effect still comes off when removed", mdur(ratB, "CONFUSED") == 0, tostring(mdur(ratB, "CONFUSED")))
	gate.mode = "immune_on"
	check("IMMUNE a handler can declare immunity for one application",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == false and mdur(ratB, "CONFUSED") == 0,
		tostring(mdur(ratB, "CONFUSED")))

	-- A handler that applies an effect of its own re-enters setEffect from inside the gate.
	gate.mode, gate.nestResult, gate.other = "nest", nil, 0
	local outer = sam_apply_monster_effect(ratB, "CONFUSED", 150)
	check("RE-ENTRY a handler may apply an effect of its own from inside the gate",
		gate.nestResult == true and mdur(ratB, "PARALYZED") > 0,
		tostring(gate.nestResult) .. ", paralyzed " .. tostring(mdur(ratB, "PARALYZED")))
	-- EXACTLY 150, and nothing dispatched for the nested effect. Without the gate's re-entrancy
	-- guard the inner dispatch shares the event store and writes the outer's values back, so the
	-- effect still lands -- the two checks below are what a missing guard actually breaks.
	check("RE-ENTRY and the outer effect lands with its own duration, untouched",
		outer == true and mdur(ratB, "CONFUSED") == 150, tostring(mdur(ratB, "CONFUSED")) .. ", wanted 150")
	check("RE-ENTRY the nested effect is not dispatched while the gate is already open",
		gate.other == 0, tostring(gate.other) .. " nested event(s)")
	sam_remove_monster_effect(ratB, "CONFUSED")
	sam_remove_monster_effect(ratB, "PARALYZED")
	gate.mode = "off"

	----------------------------------------------------------------------------
	sam_log("---- the immunity tables ----")
	check("sam_set_immunity accepts a real effect", sam_set_immunity(player, "SLOW") == true, "SLOW")
	check("sam_is_immune reports it", sam_is_immune(me, "SLOW") == true, "SLOW")
	check("CONSEQUENCE the immune player refuses the effect",
		sam_apply_effect(player, "SLOW", 100) == false and sam_get_effect_duration(player, "SLOW") == 0,
		tostring(sam_get_effect_duration(player, "SLOW")))
	check("PER EFFECT a different effect still lands",
		sam_apply_effect(player, "FAST", 50) == true and sam_get_effect_duration(player, "FAST") > 0,
		tostring(sam_get_effect_duration(player, "FAST")))
	sam_remove_effect(player, "FAST")
	sam_set_immunity(player, "SLOW", false)
	check("ROUND TRIP switching it off lets the effect through again",
		sam_is_immune(me, "SLOW") == false and sam_apply_effect(player, "SLOW", 50) == true,
		tostring(sam_get_effect_duration(player, "SLOW")))
	sam_remove_effect(player, "SLOW")

	check("sam_set_monster_immunity accepts a living monster",
		sam_set_monster_immunity(ratA, "CONFUSED") == true, "rat A")
	check("CONSEQUENCE that creature refuses the effect",
		sam_apply_monster_effect(ratA, "CONFUSED", 100) == false and mdur(ratA, "CONFUSED") == 0,
		tostring(mdur(ratA, "CONFUSED")))
	check("ISOLATION the other rat does not",
		sam_apply_monster_effect(ratB, "CONFUSED", 100) == true and mdur(ratB, "CONFUSED") > 0,
		tostring(mdur(ratB, "CONFUSED")))
	sam_remove_monster_effect(ratB, "CONFUSED")
	check("sam_is_immune answers for each creature separately",
		sam_is_immune(ratA, "CONFUSED") == true and sam_is_immune(ratB, "CONFUSED") == false, "A yes, B no")

	-- The handler sees the table's answer and may overrule it. The only way to make a mod's
	-- immunity conditional on anything.
	gate.mode, gate.target, gate.effect, gate.seen = "immune_off", ratA, "CONFUSED", nil
	local through = sam_apply_monster_effect(ratA, "CONFUSED", 100)
	check("OVERRIDE the handler sees the table's immunity pre-filled",
		gate.seen ~= nil and gate.seen.immune == 1, gate.seen and tostring(gate.seen.immune) or "never")
	check("OVERRIDE and writing immune = 0 lets it through",
		through == true and mdur(ratA, "CONFUSED") > 0, tostring(mdur(ratA, "CONFUSED")))
	sam_remove_monster_effect(ratA, "CONFUSED")
	gate.mode = "off"

	check("sam_set_species_immunity accepts a real creature",
		sam_set_species_immunity("rat", "BLIND") == true, "rat, BLIND")
	check("CONSEQUENCE every rat refuses it",
		sam_apply_monster_effect(ratA, "BLIND", 60) == false and sam_apply_monster_effect(ratB, "BLIND", 60) == false,
		tostring(mdur(ratA, "BLIND")) .. " / " .. tostring(mdur(ratB, "BLIND")))
	check("sam_is_immune reports the species rule on any rat", sam_is_immune(ratB, "BLIND") == true, "rat B")
	check("ISOLATION the species rule does not reach the player", sam_is_immune(me, "BLIND") == false, "player")

	check("BOUNDARY an unknown species is refused", sam_set_species_immunity("wyvern", "BLIND") == false, "wyvern")
	check("BOUNDARY an unknown effect is refused", sam_set_immunity(player, "SPARKLY") == false, "SPARKLY")
	check("BOUNDARY a monster immunity on a player's uid is refused",
		sam_set_monster_immunity(me, "CONFUSED") == false, "player uid")
	check("BOUNDARY a monster immunity on a uid that names nothing is refused",
		sam_set_monster_immunity(9999999, "CONFUSED") == false, "9999999")
	check("BOUNDARY switching one OFF for a creature that is gone is quietly fine",
		sam_set_monster_immunity(9999999, "CONFUSED", false) == true, "9999999, off")

	local n = sam_clear_immunities()
	check("sam_clear_immunities reports the two it held", n == 2, tostring(n) .. " (rat A CONFUSED, rats BLIND)")
	check("CONSEQUENCE with the tables empty the effect lands on a rat again",
		sam_apply_monster_effect(ratB, "BLIND", 50) == true, tostring(mdur(ratB, "BLIND")))
	sam_remove_monster_effect(ratB, "BLIND")
end

local function jsReadback(player, ratB)
	if sam_get_player_data(0, "rulestest_js_ran") ~= "yes" then
		note("the JS half did not run, so its ten parity checks did not happen")
		skip = skip + 9
		return
	end
	sam_log("---- the JS half, cross-checked ----")
	local function flag(k, name)
		check(name, sam_get_player_data(0, k) == "yes", tostring(sam_get_player_data(0, k)))
	end
	flag("rulestest_js_mod", "PARITY js added, read back and removed a modifier through the engine")
	flag("rulestest_js_readback", "PARITY js sam_get_stat_modifier answers an object, and null for a missing id")
	flag("rulestest_js_coerce", "PARITY js refused a non-numeric amount rather than coercing it to 0")
	flag("rulestest_js_ints", "PARITY js refused a boolean, a fraction and a number past 32 bits")
	flag("rulestest_js_imm", "PARITY js round-tripped an immunity")
	flag("rulestest_js_xp", "PARITY js set, read, refused and cleared the XP curve")
	flag("rulestest_js_refuse", "PARITY js refused a player's uid in both monster writers")
	flag("rulestest_js_monster", "PARITY js moved a monster's AC through the stat-block-only path")

	-- The gate, from the JavaScript side: its veto and its rewrite have to land as well.
	sam_set_player_data(0, "rulestest_js_uid", tostring(ratB))
	sam_set_player_data(0, "rulestest_js_mode", "veto")
	check("PARITY a JavaScript handler's veto is honoured",
		sam_apply_monster_effect(ratB, "CONFUSED", 200) == false and mdur(ratB, "CONFUSED") == 0,
		tostring(mdur(ratB, "CONFUSED")))
	sam_set_player_data(0, "rulestest_js_mode", "dur")
	check("PARITY a JavaScript handler's rewrite is honoured",
		sam_apply_monster_effect(ratB, "CONFUSED", 500) == true and mdur(ratB, "CONFUSED") == 77,
		tostring(mdur(ratB, "CONFUSED")) .. ", js wrote 77")
	sam_set_player_data(0, "rulestest_js_mode", "off")
	sam_remove_monster_effect(ratB, "CONFUSED")
end

phase2 = function()
	sam_log("======== rules checks: the Lua half, pass 2 ========")
	local player, me, ratA, ratB = state.player, state.me, state.ratA, state.ratB
	-- Counted, and the result still printed: a pass that just stopped used to leave no RESULT
	-- line at all, and a missing line reads as "still running" rather than as a failure.
	if ratA == nil or sam_get_hp(ratA) == nil or sam_get_hp(ratB) == nil then
		check("pass 2 still has both test rats", false, "one was killed or removed during the wait")
		finishRun()
		return
	end

	jsReadback(player, ratB)
	monsterMods(player, me, ratA, ratB)
	effectChecks(player, me, ratA, ratB)
	-- Back on hold while the XP and speed checks run, for the same reason as in pass 1.
	sam_add_monster_stat_modifier(ratA, "SPEED", "hold", 0, 0)
	sam_add_monster_stat_modifier(ratB, "SPEED", "hold", 0, 0)

	----------------------------------------------------------------------------
	-- The XP curve's consequence. The curve names the player's CURRENT level with a price vanilla
	-- would never charge, so the remainder after the level-up can only come from the curve.
	sam_log("---- the XP curve, for real ----")
	local L0, X0 = sam_get_stat(player, "LVL"), sam_get_stat(player, "EXP")
	if not isnum(L0) or L0 >= 255 then
		note("the player cannot level up any further, so the level-up checks did not happen")
		startMonsterSpeed()
		return
	end
	local T = X0 + 30
	if T == 100 then T = 101 end     -- never the vanilla price, or the check proves nothing
	state.xp = { L0 = L0, X0 = X0, T = T }
	sam_set_xp_curve(L0, T)
	lvl.fired, lvl.level, lvl.watching = 0, nil, true
	local after = sam_grant_xp(player, 37)
	check("sam_grant_xp adds the amount and reports the new total",
		after == X0 + 37 and sam_get_stat(player, "EXP") == X0 + 37, tostring(X0) .. " -> " .. tostring(after))
	check("and levels nobody up inside the call: that happens on the next tick",
		sam_get_stat(player, "LVL") == L0, tostring(sam_get_stat(player, "LVL")))
	later("rulestest_xp", 10, function() phaseXp() end)
end

phaseXp = function()
	local player, xp = state.player, state.xp
	lvl.watching = false
	check("CONSEQUENCE crossing the curve's threshold levelled the player exactly once",
		sam_get_stat(player, "LVL") == xp.L0 + 1, tostring(xp.L0) .. " -> " .. tostring(sam_get_stat(player, "LVL")))
	check("ARITHMETIC the engine charged the CURVE's price, not vanilla's 100",
		sam_get_stat(player, "EXP") == xp.X0 + 37 - xp.T,
		tostring(sam_get_stat(player, "EXP")) .. " left, wanted " .. tostring(xp.X0 + 37 - xp.T))
	check("player.on_level_up fired once, naming the new level",
		lvl.fired == 1 and lvl.level == xp.L0 + 1, tostring(lvl.fired) .. " time(s), level " .. tostring(lvl.level))
	check("BOUNDARY sam_grant_xp refuses a player slot that does not exist", sam_grant_xp(99, 5) == nil, "99")
	local e = sam_get_stat(player, "EXP")
	check("sam_grant_xp takes a negative amount too", sam_grant_xp(player, -3) == e - 3, tostring(e) .. " -> " .. tostring(e - 3))
	sam_grant_xp(player, 3)

	-- sam_level_up used to add a flat 100 a level, so under a curve it granted the wrong number of
	-- levels. It has to add what the curve charges. Undone in the same call, before the next tick
	-- can spend it, so the player is not levelled twice.
	local L1, e1 = sam_get_stat(player, "LVL"), sam_get_stat(player, "EXP")
	local T2 = e1 + 20
	if T2 == 100 then T2 = 101 end
	sam_set_xp_curve(L1, T2)
	sam_level_up(player, 1)
	local e2 = sam_get_stat(player, "EXP")
	sam_grant_xp(player, -T2)
	check("REGRESSION sam_level_up adds what the CURVE charges for the level, not a flat 100",
		e2 == e1 + T2, tostring(e1) .. " -> " .. tostring(e2) .. ", wanted +" .. tostring(T2))
	check("... and the undo left the player where they were", sam_get_stat(player, "EXP") == e1
		and sam_get_stat(player, "LVL") == L1, tostring(sam_get_stat(player, "EXP")))

	check("sam_clear_xp_curve drops the two levels it set", sam_clear_xp_curve() == 2, "2")
	startMonsterSpeed()
end

--------------------------------------------------------------------------------
-- A monster's SPEED. Two rats chase the player from a few tiles off, one of them x2.5, and the
-- fastest each one moves is compared. Measured on the velocity the engine writes, so a modifier
-- that never reached movement shows up as a ratio near 1.

local SPEED_MULT = 2.5

startMonsterSpeed = function()
	local me = state.me
	local px, py = sam_get_position(me)
	local spots = (px ~= nil) and tilesAround(px, py, 4, 6, 2) or {}
	if #spots < 2 then
		note("no room four to six tiles from the player for the speed rats, so the monster SPEED check did not happen")
		finishRun()
		return
	end
	local fast = sam_spawn_monster(spots[1].x, spots[1].y, "rat")
	local slow = sam_spawn_monster(spots[2].x, spots[2].y, "rat")
	if fast == nil or slow == nil then
		if fast then sam_remove_entity(fast) end
		if slow then sam_remove_entity(slow) end
		note("the speed rats could not be spawned, so the monster SPEED check did not happen")
		finishRun()
		return
	end
	check("a monster SPEED modifier is accepted",
		sam_add_monster_stat_modifier(fast, "SPEED", "m_speed", 0, SPEED_MULT) == true, "x" .. SPEED_MULT)
	speedRun = { fast = fast, slow = slow, ticks = 0, peakF = 0, peakS = 0, active = true }
	later("rulestest_speed", 100, function() finishMonsterSpeed() end)
end

finishMonsterSpeed = function()
	local sr = speedRun
	if sr == nil then finishRun() return end
	sr.active = false
	sam_log(string.format("....  top speed over %d ticks: fast rat %.3f, plain rat %.3f", sr.ticks, sr.peakF, sr.peakS))
	if sr.peakS < 0.05 or sr.peakF < 0.05 then
		note("a speed rat never got moving, so the monster SPEED check did not happen")
	else
		local ratio = sr.peakF / sr.peakS
		-- Wide on purpose: two rats can differ a little in DEX, which also feeds their speed. A
		-- modifier that never reached movement sits near 1 and fails; one that did sits near 2.5.
		check("CONSEQUENCE a monster SPEED x2.5 modifier makes it run about 2.5 times as fast",
			ratio >= 1.7 and ratio <= 3.6, string.format("%.2f times", ratio))
	end
	state.speedRats = { sr.fast, sr.slow }
	finishRun()
end

--------------------------------------------------------------------------------
finishRun = function()
	local player, me = state.player, state.me

	-- Markers for the next floor's pass 1. A monster entry needs a LIVING monster to be accepted,
	-- so they go on a rat before it is removed; the entry outlives the rat until the floor ends.
	-- Any rat still alive will do: the one that charged the player may not be.
	local marker = nil
	local candidates = { state.ratA, state.ratB }
	if state.speedRats then for _, r in ipairs(state.speedRats) do candidates[#candidates + 1] = r end end
	for _, r in ipairs(candidates) do
		if r ~= nil and sam_get_hp(r) ~= nil then marker = r; break end
	end
	sam_clear_stat_modifiers()
	sam_clear_immunities()
	local okCarry = marker ~= nil
		and sam_add_stat_modifier(player, "STR", "rulestest_carry", 1) == true
		and sam_set_immunity(player, "SLOW") == true
		and sam_set_species_immunity("rat", "PARALYZED") == true
		and sam_add_monster_stat_modifier(marker, "STR", "rulestest_carry", 1) == true
		and sam_set_monster_immunity(marker, "CONFUSED") == true
	-- Counted rather than logged: without the markers the next floor's lifetime checks never run,
	-- and an uncounted line would let this result read as clean.
	check("the markers for the next floor were left", okCarry, marker and ("on rat " .. tostring(marker)) or "no living rat")
	if okCarry then
		carry = { oldRat = marker }
		sam_set_player_data(player, "rulestest_run", "same")
	end

	sam_log("================================================")
	sam_log(string.format("RULES RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_log("================================================")
	if okCarry then
		sam_log("Markers left for the next floor: take the stairs and pass 1 checks what survived."
			.. " Until then you have +1 STR and cannot be slowed, and rats cannot be paralysed.")
	end

	for _, r in ipairs({ state.ratA, state.ratB }) do if r then sam_remove_entity(r) end end
	if state.speedRats then for _, r in ipairs(state.speedRats) do sam_remove_entity(r) end end

	startWalk()
end

--------------------------------------------------------------------------------
-- Pass 3: the player's SPEED. The player is walked up and down the longest free line there is: three
-- seconds at normal speed, then three at x1.5, comparing the fastest they moved in each.

local WALK_TICKS = 150
local WALK_MULT = 1.5

startWalk = function()
	walk = { ticks = 0, peakA = 0, peakB = 0, player = state.player, me = state.me, yaw = 0 }
	local px, py = sam_get_position(state.me)
	local best = -1
	for _, d in ipairs({ { 1, 0, 0 }, { 0, 1, math.pi / 2 }, { -1, 0, math.pi }, { 0, -1, -math.pi / 2 } }) do
		local free = 0
		while free < 12 and sam_is_spawnable(px + d[1] * (free + 1), py + d[2] * (free + 1)) do free = free + 1 end
		if free > best then best, walk.yaw = free, d[3] end
	end
	sam_set_facing(walk.player, walk.yaw)
	sam_hold_input(walk.player, "Move Forward")
	sam_log("PASS 3: walking for six seconds, " .. best .. " free tiles ahead. The first three measure the normal speed,"
		.. " the last three a x" .. WALK_MULT .. " SPEED modifier.")
end

local function finishWalk()
	local w = walk
	walk = nil
	sam_remove_stat_modifier(w.player, "rulestest_walk")
	sam_release_input(w.player)
	sam_log("======== rules: pass 3, walking speed ========")
	sam_log(string.format("....  top speed: %.3f normal, %.3f with the modifier", w.peakA, w.peakB))
	check("the player walked in both halves", w.peakA >= 0.05 and w.peakB >= 0.05, string.format("%.3f, %.3f", w.peakA, w.peakB))
	local ratio = w.peakB / math.max(w.peakA, 0.001)
	check("CONSEQUENCE a player SPEED x1.5 modifier makes you walk about 1.5 times as fast", ratio >= 1.3 and ratio <= 1.7,
		string.format("%.2f times", ratio))
	local p, f = tostring(sam_get_player_data(0, "rulestest_js_result")):match("^(%d+)/(%d+)$")
	check("the JavaScript half finished", p ~= nil, tostring(p) .. " passed, " .. tostring(f) .. " failed")
	sam_log("================================================")
	sam_test_done(pass + (tonumber(p) or 0), fail + (tonumber(f) or 0))
end

--------------------------------------------------------------------------------
function on_tick(e)
	local sr = speedRun
	if sr ~= nil and sr.active then
		sr.ticks = sr.ticks + 1
		-- Re-issued after the rats' first tick, which is when a monster finishes initialising and
		-- may reset what it was told before that.
		if sr.ticks == 3 or sr.ticks == 20 then
			sam_set_monster_target(sr.fast, state.player)
			sam_set_monster_target(sr.slow, state.player)
		end
		local fx, fy = sam_get_velocity(sr.fast)
		if isnum(fx) then sr.peakF = math.max(sr.peakF, math.sqrt(fx * fx + fy * fy)) end
		local sx, sy = sam_get_velocity(sr.slow)
		if isnum(sx) then sr.peakS = math.max(sr.peakS, math.sqrt(sx * sx + sy * sy)) end
	end

	local w = walk
	if w ~= nil then
		if sam_get_player_uid(w.player) ~= w.me then
			-- The stairs. The body the window was measuring is gone.
			walk = nil
			sam_remove_stat_modifier(w.player, "rulestest_walk")
			sam_release_input(w.player)
			return
		end
		w.ticks = w.ticks + 1
		if w.ticks % 40 == 0 then   -- about turn, before a wall stops them
			w.yaw = w.yaw + math.pi
			sam_set_facing(w.player, w.yaw)
		end
		local vx, vy = sam_get_velocity(w.me)
		local v = isnum(vx) and math.sqrt(vx * vx + vy * vy) or 0
		if w.ticks <= WALK_TICKS then
			w.peakA = math.max(w.peakA, v)
			if w.ticks == WALK_TICKS then
				sam_add_stat_modifier(w.player, "SPEED", "rulestest_walk", 0, WALK_MULT)
			end
		else
			-- The first few ticks after the switch are still accelerating from the old speed.
			if w.ticks > WALK_TICKS + 15 then w.peakB = math.max(w.peakB, v) end
			if w.ticks >= WALK_TICKS * 2 then finishWalk() end
		end
	end
end

function on_event(e)
	if e.name == "on_before_effect_applied" then
		-- Unfiltered: the first event after the test arms this, whatever creature or effect it names.
		if gate.armed then
			gate.armed = false
			gate.first = { uid = e.uid, player = e.player, name = string.upper(tostring(e.effect_name or "")),
				effect = e.effect, strength = e.strength, duration = e.duration_ticks,
				was_active = e.was_active, immune = e.immune }
		end
		if gate.mode == "off" or gate.target == nil or e.uid ~= gate.target then return nil end
		local name = string.upper(tostring(e.effect_name or ""))
		if name ~= gate.effect then
			gate.other = gate.other + 1
			return nil
		end
		gate.seen = { uid = e.uid, player = e.player, name = name, strength = e.strength,
			duration = e.duration_ticks, was_active = e.was_active, immune = e.immune }
		local m = gate.mode
		if m == "veto" then return false end
		if m == "duration" then e.duration_ticks = 123 end
		if m == "strength" then e.strength = 3 end
		if m == "zero" then e.strength = 0 end
		if m == "dur_zero" then e.duration_ticks = 0 end
		if m == "dur_perm" then e.duration_ticks = -5 end
		if m == "immune_on" then e.immune = 1 end
		if m == "immune_off" then e.immune = 0 end
		if m == "nest" then gate.nestResult = sam_apply_monster_effect(gate.target, "PARALYZED", 60) end
		return nil
	end

	if e.name == "player.on_level_up" then
		if lvl.watching and e.player == state.player then
			lvl.fired = lvl.fired + 1
			lvl.level = e.level
		end
		return
	end

	if e.name == "game.on_level_entered" and e.floor ~= nil then
		-- Fired once per connected player, and remembered in per-player data rather than a Lua
		-- variable: that store is wiped on every new run, so floor 1 of the NEXT character runs
		-- again instead of being mistaken for the floor that already ran.
		local key = "rulestest_ran_" .. tostring(e.floor)
		if sam_get_player_data(0, key) == "1" then return end
		sam_set_player_data(0, key, "1")
		pass, fail, skip, failures = 0, 0, 0, {}
		state = {}
		gate.mode, gate.target, gate.seen, gate.armed = "off", nil, nil, false
		lvl.watching = false
		speedRun = nil
		if walk ~= nil then sam_release_input(walk.player) end
		walk = nil
		phase1(e.player or 0)
	end
end
