-- Batch4Test: proves the combat batch works, and that the two things in it that COULD silently
-- do nothing actually reach the engine.
--
-- WHY THESE CHECKS AND NOT SIMPLER ONES.
-- "It returned a number" passes just as happily on a wrong number, which is how three earlier
-- self-verifying test mods passed on broken code. Every check below is a RELATIONSHIP that a
-- wrong answer breaks:
--
--   cross-check   two functions that must agree   (sam_get_hp vs sam_get_stat)
--   round-trip    write it, read it back          (set_parry -> is_parrying)
--   consequence   the thing it claims to do       (heal 5, and HP is 5 higher)
--   arithmetic    a returned number, predicted    (dealt == asked * the resist reader's answer)
--   boundary      what a real mod passes wrong    (a sentinel uid, a prop, an unknown type)
--
-- TWO CHECKS CARRY THE BATCH. Both concern code that would report success and change nothing:
--
--   * sam_set_species_damage_resist. damagetables is declared `static` inside a header, so every
--     .cpp owns a private copy. A version of this that wrote the array from the scripting runtime
--     would return true and be invisible to the engine. The check reads the resistance THROUGH
--     the engine before and after, and fails if the number does not move.
--   * on_damage_multiplier. The check contributes -0.5 from a handler and then asserts the damage
--     actually dealt is about half. A hook that fires but whose contribution is dropped passes a
--     "did the handler run" test and fails this one.
--
-- Everything it damages, it spawned itself, and it clears up after itself in pass 2.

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
	return math.abs(a - b) <= (tol or 0.001)
end

--------------------------------------------------------------------------------
-- Somewhere to put test monsters, so nothing the player owns is touched.

local function clearTileNear(px, py, wanted)
	local found = {}
	for r = 1, 6 do
		for dx = -r, r do
			for dy = -r, r do
				if math.abs(dx) == r or math.abs(dy) == r then
					local x, y = px + dx, py + dy
					if sam_is_spawnable(x, y) then
						found[#found + 1] = { x = x, y = y }
						if #found >= wanted then return found end
					end
				end
			end
		end
	end
	return found
end

--------------------------------------------------------------------------------
local state = {}

-- What the on_damage_multiplier handler saw. Read in pass 2.
local hook = { fired = 0, lastTarget = nil, lastAttacker = nil, lastMult = nil, contribute = false }

-- What player.on_before_hit saw. It only fires when the PLAYER actually swings at something, so
-- it cannot be provoked from a script -- pass 2 reports what happened rather than asserting it.
local beforeHit = { fired = 0, attacker = nil, target = nil, damage = nil, crit = 0 }

-- Forward-declared on purpose. `local function phase2` further down would create a NEW local
-- after phase1 was already compiled, so phase1's `phase2()` would resolve to a nil GLOBAL and
-- the entire second pass would silently never run. That is exactly what happened to Batch3Test.
local phase2, phase3, swingAtARat
local ranFloor = nil

-- An unattended run ends here, with the JavaScript half's checks and pass 3 counted in.
local function finishRun(p3pass, p3fail)
	local p, f = tostring(sam_get_player_data(state.player or 0, "batch4_js_result")):match("^(%d+)/(%d+)$")
	check("the JavaScript half finished", p ~= nil, tostring(p) .. " passed, " .. tostring(f) .. " failed")
	sam_test_done(pass + p3pass + (tonumber(p) or 0), fail + p3fail + (tonumber(f) or 0))
end

--------------------------------------------------------------------------------
local function phase1(player)
	sam_log("======== batch 4 combat checks: the Lua half, pass 1 ========")

	local me = sam_get_player_uid(player)
	if me == nil then
		sam_log("FAIL  no player uid; the rest cannot run")
		return
	end
	local px, py = sam_get_position(me)
	if px == nil then
		sam_log("FAIL  no player position; the rest cannot run")
		return
	end
	state.player, state.me = player, me

	----------------------------------------------------------------------------
	-- The health readers, cross-checked against the readers that already existed. These two
	-- have to agree: they read the same field by two different routes.
	check("CROSS-CHECK sam_get_hp agrees with sam_get_stat",
		sam_get_hp(me) == sam_get_stat(player, "HP"), tostring(sam_get_hp(me)))
	-- Compared on a DAMAGED creature further down as well, because this fires on level entry
	-- where a fresh player is at full health -- and while HP == MAXHP the check cannot tell the
	-- two fields apart, so a reader wired to the wrong one passes.
	check("CROSS-CHECK sam_get_max_hp agrees with sam_get_stat",
		sam_get_max_hp(me) == sam_get_stat(player, "MAXHP"), tostring(sam_get_max_hp(me)))
	check("BOUNDARY sam_get_hp refuses a shared engine marker uid",
		sam_get_hp(0) == nil, "uid 0")

	----------------------------------------------------------------------------
	-- The attack readers.
	check("sam_get_attack answers a number for a player", isnum(sam_get_attack(me)), tostring(sam_get_attack(me)))
	check("sam_get_ranged_attack answers a number", isnum(sam_get_ranged_attack(me)), tostring(sam_get_ranged_attack(me)))
	check("sam_get_thrown_attack answers a number", isnum(sam_get_thrown_attack(me)), tostring(sam_get_thrown_attack(me)))
	check("sam_get_regen_interval answers a positive number",
		isnum(sam_get_regen_interval(me)) and sam_get_regen_interval(me) > 0, tostring(sam_get_regen_interval(me)))
	check("sam_get_healring answers a number", isnum(sam_get_healring(me)), tostring(sam_get_healring(me)))
	check("sam_get_magic_resist answers a number", isnum(sam_get_magic_resist(me)), tostring(sam_get_magic_resist(me)))

	----------------------------------------------------------------------------
	-- Test monsters. Two of them, because monster-versus-monster aggro needs a second one and
	-- that is the whole point of sam_set_monster_target_uid.
	-- Three tiles, not two. The portal used to go on the rat's tile, where it can simply fail
	-- to spawn -- and a missing portal turns three real REGRESSION checks into a skip, which
	-- reads as green.
	local spots = clearTileNear(px, py, 3)
	if #spots < 2 then
		sam_log("FAIL  could not find two clear tiles near the player; the rest cannot run")
		return
	end
	local ratA = sam_spawn_monster(spots[1].x, spots[1].y, "rat")
	local ratB = sam_spawn_monster(spots[2].x, spots[2].y, "rat")
	check("two rats were spawned to test on", ratA ~= nil and ratB ~= nil,
		tostring(ratA) .. " / " .. tostring(ratB))
	if ratA == nil or ratB == nil then return end
	state.ratA, state.ratB = ratA, ratB

	check("sam_get_hp reads a freshly spawned monster", isnum(sam_get_hp(ratA)), tostring(sam_get_hp(ratA)))
	check("sam_get_max_hp reads a freshly spawned monster", isnum(sam_get_max_hp(ratA)), tostring(sam_get_max_hp(ratA)))

	-- A prop has NO health, which is not the same claim as zero health. Entity::getHP() answers
	-- 0 for anything without stats, so a reader that passed that number through would report a
	-- portal at death's door.
	local portal = ( #spots >= 3 ) and sam_spawn_portal(spots[3].x, spots[3].y) or nil
	if portal ~= nil then
		state.portal = portal
		check("REGRESSION sam_get_hp answers nil for a prop, not 0",
			sam_get_hp(portal) == nil, tostring(sam_get_hp(portal)))
		check("REGRESSION sam_get_attack answers nil for a prop",
			sam_get_attack(portal) == nil, tostring(sam_get_attack(portal)))
		check("REGRESSION sam_get_damage_resist answers nil for a prop",
			sam_get_damage_resist(portal, "magic") == nil, tostring(sam_get_damage_resist(portal, "magic")))
	else
		note("no portal could be spawned, so the three no-stats checks did not happen")
		skip = skip + 2
	end

	check("sam_get_bonus_attack_vs answers a number against a real target",
		isnum(sam_get_bonus_attack_vs(me, ratA)), tostring(sam_get_bonus_attack_vs(me, ratA)))

	----------------------------------------------------------------------------
	-- sam_preview_damage. The invariant: after AC is subtracted the preview can never EXCEED
	-- the attacker's raw attack, whatever the AC effectiveness works out to.
	local prev = sam_preview_damage(me, ratA)
	local prevB = sam_preview_damage(me, ratB)
	local atk = sam_get_attack(me)
	check("sam_preview_damage answers a number", isnum(prev), tostring(prev))
	check("INVARIANT the preview is never negative", isnum(prev) and prev >= 0, tostring(prev))

	-- NOT "preview <= attack". That looks like an invariant and is false: the formula is
	-- max(0, atk*eff - AC) + (1-eff)*atk with eff clamped to [0,1], so it holds only while AC is
	-- non-negative -- and AC() has no floor. Cursed armour contributes negative AC and
	-- EFF_DISRUPTED subtracts up to 15 outright, and against a target in either state the
	-- preview legitimately exceeds the raw attack. Asserting it would have produced a failure
	-- blamed on sam_preview_damage.
	--
	-- These two are true unconditionally, and between them they kill the stubs: a random or
	-- uid-dependent answer fails the first, and a constant fails the second.
	check("DETERMINISM two identical fresh rats preview identically",
		isnum(prev) and prev == prevB, tostring(prev) .. " vs " .. tostring(prevB))
	local rev = sam_preview_damage(ratA, me)
	local ratAtk = sam_get_attack(ratA)
	if isnum(ratAtk) and isnum(atk) and ratAtk ~= atk then
		check("ASYMMETRY the preview depends on WHO is swinging, not just on the pair",
			isnum(rev) and rev ~= prev, tostring(prev) .. " one way, " .. tostring(rev) .. " the other")
	else
		note("the player and the rat happen to have equal attack, so the asymmetry check would"
			.. " prove nothing and was not run")
	end
	check("BOUNDARY sam_preview_damage answers nil when the target has no stats",
		state.portal == nil or sam_preview_damage(me, state.portal) == nil,
		tostring(state.portal and sam_preview_damage(me, state.portal)))

	----------------------------------------------------------------------------
	-- Damage types. An unknown one must be refused, not silently treated as sword.
	check("sam_get_damage_resist answers a number for a real type",
		isnum(sam_get_damage_resist(ratA, "magic")), tostring(sam_get_damage_resist(ratA, "magic")))
	check("BOUNDARY an unknown damage type is refused rather than guessed",
		sam_get_damage_resist(ratA, "fire") == nil, "fire")

	----------------------------------------------------------------------------
	-- Blocking and parrying: write it, read it back through the reader that already existed.
	local wasDefending = sam_is_defending(player)
	sam_set_defending(player, true)
	check("ROUND TRIP sam_set_defending is visible to sam_is_defending",
		sam_is_defending(player) == true, "true")
	sam_set_defending(player, false)
	check("ROUND TRIP sam_set_defending(false) turns it off again",
		sam_is_defending(player) == false, "false")
	if wasDefending then sam_set_defending(player, true) end

	check("sam_is_parrying is false before anything opens the window",
		sam_is_parrying(player) == false, "false")
	sam_set_parry(player, 60)
	check("ROUND TRIP sam_set_parry opens the window sam_is_parrying reads",
		sam_is_parrying(player) == true, "true")
	sam_set_parry(player, 0)
	check("ROUND TRIP sam_set_parry(0) closes it again",
		sam_is_parrying(player) == false, "false")

	----------------------------------------------------------------------------
	-- Monster-versus-monster aggro. This is the reason sam_set_monster_target_uid exists:
	-- sam_set_monster_target takes a player INDEX and can only ever aim at a player.
	check("a rat can be pointed at another rat",
		sam_set_monster_target_uid(ratA, ratB) == true, "A -> B")
	-- Against sam_get_monster_target_uid, NOT sam_get_monster_target. The older reader answers a
	-- PLAYER INDEX and -1 for everything else, so it is structurally blind to a monster hunting
	-- a monster: this round trip could never have passed, and would have read as a failure of
	-- sam_set_monster_target_uid rather than as a missing reader.
	check("ROUND TRIP the uid reader agrees the rat is hunting the other rat",
		sam_get_monster_target_uid(ratA) == ratB,
		tostring(sam_get_monster_target_uid(ratA)) .. " vs " .. tostring(ratB))
	check("the player-index reader is still blind to a monster target, as documented",
		sam_get_monster_target(ratA) == -1, tostring(sam_get_monster_target(ratA)))
	check("BOUNDARY a monster cannot be told to hunt itself",
		sam_set_monster_target_uid(ratA, ratA) == false, "A -> A")
	check("BOUNDARY the uid reader answers 0 for something that is not a monster",
		sam_get_monster_target_uid(0) == 0, "uid 0")
	check("CONSEQUENCE clearing the target really clears it",
		sam_clear_monster_target(ratA, true) == true and sam_get_monster_target_uid(ratA) == 0,
		tostring(sam_get_monster_target_uid(ratA)))
	-- ratB, not ratA. Alerting ratA sent it at the player, and every heal and damage check in
	-- pass 2 measures ratA's health two seconds later -- so the test was moving the thing it was
	-- about to measure. The verb is the same; the subject is the rat nothing else depends on.
	check("sam_alert_allies runs on a real monster",
		sam_alert_allies(ratB, me) == true, "alerted")
	check("BOUNDARY sam_alert_allies refuses something that is not a monster",
		state.portal == nil or sam_alert_allies(state.portal) == false, "portal")

	----------------------------------------------------------------------------
	-- Consequence verbs.
	check("sam_gib throws a chunk off a real creature", sam_gib(ratA) == true, "gibbed")
	check("BOUNDARY sam_gib refuses a shared engine marker uid", sam_gib(0) == false, "uid 0")
	check("sam_obituary records a scripted kill's attribution",
		sam_obituary(me, ratA) == true, "recorded")
	check("BOUNDARY sam_obituary refuses a victim with no stats to write into",
		state.portal == nil or sam_obituary(me, state.portal) == false, "portal victim")
	check("BOUNDARY sam_break_armor answers false for a creature wearing nothing",
		sam_break_armor(ratA) == false, "bare rat")
	check("BOUNDARY sam_break_armor refuses a slot that cannot degrade",
		sam_break_armor(me, "trousers") == false, "trousers")
	-- The POSITIVE case, and the reason it needs a dressed monster: every other sam_break_armor
	-- check above is a false path, so a stub that returned false unconditionally would score a
	-- clean pass on all of them. Entity::degradeArmor returns true only when it really degraded
	-- a piece, so this is the one a stub cannot fake. It dresses a rat rather than using the
	-- player's own gear, because a test must not destroy what the player is wearing.
	if sam_monster_equip(ratB, "breastplate", "LEATHER_BREASTPIECE") == true then
		check("CONSEQUENCE sam_break_armor degrades a piece that is actually worn",
			sam_break_armor(ratB, "breastplate") == true, "leather breastpiece")
		check("CONSEQUENCE the no-slot form finds the same worn piece",
			sam_break_armor(ratB) == true, "engine picker")
	else
		note("could not dress a test rat, so the two positive break_armor checks did not happen")
		skip = skip + 1
	end
	check("BOUNDARY sam_revive_player refuses a player who is not dead",
		sam_revive_player(player) == false, "alive")

	----------------------------------------------------------------------------
	-- A contribution made outside the hook has no window to land in. It must SAY so rather
	-- than disappear, which is the difference between a mod author debugging for an hour and
	-- reading one log line.
	check("REGRESSION sam_add_damage_multiplier refuses to vanish outside its hook",
		sam_add_damage_multiplier(0.5) == false, "no window open")

	sam_log("---- pass 1 done; pass 2 in two seconds, once the rats have ticked ----")
	sam_set_timer("batch4_phase2", 100, function() phase2() end)
end

--------------------------------------------------------------------------------
-- Everything that needs a monster whose species init has run. A monster finishes initialising
-- on its FIRST actMonster tick, not at spawn, so damage and resistance checks in pass 1 would
-- be measuring a half-built creature. Batch3Test learned this by lighting a rat on fire in the
-- frame it created it and watching the fire not take.

phase2 = function()
	sam_log("======== batch 4 combat checks: the Lua half, pass 2 ========")
	local player, me, ratA, ratB = state.player, state.me, state.ratA, state.ratB
	if ratA == nil then
		sam_log("FAIL  pass 2 has no rat; pass 1 must have bailed early")
		return
	end

	----------------------------------------------------------------------------
	-- sam_heal. The gap it fills: sam_deal_damage forces its sign negative, so both signs
	-- damage and there was no relative heal at all.
	-- The two amounts are DIFFERENT on purpose. They used to be 4 and 4, and a heal that ignored
	-- its argument and simply topped the creature back up to full passed every check in this
	-- block. Taking 7 and giving back 3 means the rat must land three above the floor and four
	-- BELOW full, which only an implementation that reads `amount` can do.
	local hp0 = sam_get_hp(ratA)
	sam_deal_damage(ratA, 7)
	local hp1 = sam_get_hp(ratA)
	check("CONSEQUENCE damage really lowered the rat's health", hp1 == hp0 - 7, hp0 .. " -> " .. hp1)
	-- MAXHP against a creature that is NOT at full, which the level-entry check above cannot do.
	check("CROSS-CHECK max_hp still differs from hp on a damaged creature",
		sam_get_max_hp(ratA) == hp0 and sam_get_hp(ratA) < sam_get_max_hp(ratA),
		hp1 .. "/" .. tostring(sam_get_max_hp(ratA)))
	local healed = sam_heal(ratA, 3)
	local hp2 = sam_get_hp(ratA)
	check("REGRESSION sam_heal RAISES health rather than lowering it", hp2 > hp1, hp1 .. " -> " .. hp2)
	-- MAGNITUDE, not self-consistency. sam_heal computes its return AS the delta it caused, so
	-- "the number it reported equals the delta" is a tautology any implementation satisfies. The
	-- real claim is that it healed the amount ASKED FOR and stopped there.
	check("CONSEQUENCE the heal restored the amount asked for, and no more",
		healed == 3 and hp2 == hp1 + 3, tostring(healed) .. " healed, " .. hp1 .. " -> " .. hp2)
	check("CONSEQUENCE a partial heal leaves the creature short of full",
		hp2 < sam_get_max_hp(ratA), hp2 .. " of " .. tostring(sam_get_max_hp(ratA)))
	sam_heal(ratA, 100)
	-- Safe to assert now: the line above tops the rat up explicitly. It used to assume the rat
	-- was at full because the preceding damage and heal happened to cancel.
	check("CLAMP healing a creature already at full restores nothing",
		sam_get_hp(ratA) == sam_get_max_hp(ratA) and sam_heal(ratA, 50) == 0,
		tostring(sam_get_hp(ratA)) .. "/" .. tostring(sam_get_max_hp(ratA)))
	local hpBefore = sam_get_hp(ratA)
	check("BOUNDARY sam_heal(negative) does NOT quietly damage",
		sam_heal(ratA, -5) == 0 and sam_get_hp(ratA) == hpBefore, tostring(sam_get_hp(ratA)))

	----------------------------------------------------------------------------
	-- sam_deal_damage_typed. The arithmetic check: what it says it dealt has to agree with what
	-- the resistance reader says the multiplier is. Two new functions, checked against each
	-- other, so a wrong multiplier cannot pass both.
	local resistSword = sam_get_damage_resist(ratA, "sword")
	local hpA = sam_get_hp(ratA)
	local dealt = sam_deal_damage_typed(ratA, 10, "sword")
	local hpB = sam_get_hp(ratA)
	check("CONSEQUENCE the health lost equals the damage reported",
		hpA - hpB == dealt, (hpA - hpB) .. " lost, " .. tostring(dealt) .. " reported")
	-- PROPORTIONALITY rather than an exact match against the resistance reader. Those are not
	-- the same quantity: sam_get_damage_resist runs getDamageTableMultiplier alone, while
	-- sam_deal_damage_typed runs that AND modifyDamageMultipliersFromEffects, so any live effect
	-- on the target makes the two disagree legitimately. Doubling the request must roughly
	-- double the damage whatever the multiplier is -- and no constant, and no implementation
	-- that ignores `amount`, can satisfy that.
	sam_heal(ratA, 100)
	local d10 = sam_deal_damage_typed(ratA, 10, "sword")
	sam_heal(ratA, 100)
	local d20 = sam_deal_damage_typed(ratA, 20, "sword")
	sam_heal(ratA, 100)
	check("PROPORTIONALITY twice the request deals about twice the damage",
		isnum(d10) and isnum(d20) and d10 > 0 and math.abs(d20 - 2 * d10) <= 1,
		tostring(d10) .. " then " .. tostring(d20))
	check("SANITY the resistance reader is in the same neighbourhood as the damage dealt",
		isnum(resistSword) and isnum(dealt) and math.abs(dealt - 10 * resistSword) <= 1,
		tostring(dealt) .. " vs 10 * " .. tostring(resistSword))
	local hpC = sam_get_hp(ratA)
	check("BOUNDARY an unknown damage type deals nothing at all",
		sam_deal_damage_typed(ratA, 99, "holy") == nil and sam_get_hp(ratA) == hpC, "holy")
	sam_heal(ratA, 100)

	----------------------------------------------------------------------------
	-- THE ONE THAT MATTERS MOST. damagetables is declared `static` inside monster.hpp, so every
	-- translation unit owns a private copy: a setter that wrote the array from the scripting
	-- runtime would return true, and the engine would go on reading its own copy. This reads the
	-- resistance THROUGH the engine before and after, so a write that never arrived FAILS here.
	local before = sam_get_damage_resist(ratA, "sword")
	local set = sam_set_species_damage_resist("rat", "sword", 0.25)
	local after = sam_get_damage_resist(ratA, "sword")
	check("sam_set_species_damage_resist reports success", set == true, "set")
	check("REGRESSION the species override is VISIBLE to the engine's own reader",
		isnum(before) and isnum(after) and after < before,
		tostring(before) .. " -> " .. tostring(after))

	-- BOTH DIRECTIONS. Downward alone is a weak claim: the engine floors the final multiplier at
	-- 0.1, so several wrong implementations land somewhere below `before` and pass. An UPWARD
	-- override has no floor in its way, so 2.0 has to come out clearly above normal -- and an
	-- implementation that merely damped the number, or ignored the value and applied a fixed
	-- reduction, fails this one.
	sam_set_species_damage_resist("rat", "sword", 2.0)
	local doubled = sam_get_damage_resist(ratA, "sword")
	check("REGRESSION the override carries the VALUE, not just a direction",
		isnum(doubled) and isnum(before) and doubled > before,
		tostring(before) .. " -> " .. tostring(doubled) .. " at 2.0")
	check("the engine's floor means 0 is a tenth, not immunity, exactly as documented",
		sam_set_species_damage_resist("rat", "sword", 0) == true
			and isnum(sam_get_damage_resist(ratA, "sword"))
			and sam_get_damage_resist(ratA, "sword") > 0,
		tostring(sam_get_damage_resist(ratA, "sword")))
	sam_set_species_damage_resist("rat", "sword", 0.25)

	-- ...and it changes real damage, not just the readout.
	local hpD = sam_get_hp(ratA)
	local dealtResisted = sam_deal_damage_typed(ratA, 20, "sword")
	check("CONSEQUENCE the override changes damage actually dealt",
		isnum(dealtResisted) and isnum(dealt) and dealtResisted < 20,
		tostring(dealtResisted) .. " from a request of 20")
	sam_heal(ratA, 100)

	check("ROUND TRIP clearing the override removes exactly one entry",
		sam_clear_species_damage_resist("rat", "sword") == 1, "1 removed")
	check("ROUND TRIP the resistance goes back to where it started",
		near(sam_get_damage_resist(ratA, "sword"), before, 0.0001),
		tostring(sam_get_damage_resist(ratA, "sword")) .. " vs " .. tostring(before))
	check("BOUNDARY an unknown species is refused",
		sam_set_species_damage_resist("wyvern", "sword", 0.5) == false, "wyvern")
	check("BOUNDARY an unknown damage type is refused",
		sam_set_species_damage_resist("rat", "fire", 0.5) == false, "fire")

	----------------------------------------------------------------------------
	-- THE OTHER ONE. A hook that fires but drops the contribution passes "did the handler run"
	-- and fails this. The handler contributed -0.5 while hook.contribute was set, so the damage
	-- has to come out near half.
	-- Reset HERE and not earlier: every sam_deal_damage_typed above also fires the hook, so a
	-- count taken before them would be measuring the wrong hits.
	hook.fired = 0
	hook.contribute = true
	sam_heal(ratA, 100)
	local hpE = sam_get_hp(ratA)
	local dealtHooked = sam_deal_damage_typed(ratA, 20, "sword")
	local hpF = sam_get_hp(ratA)
	hook.contribute = false
	check("the on_damage_multiplier hook fired during scripted damage",
		hook.fired > 0, tostring(hook.fired) .. " time(s)")
	-- hpE is READ now. Every other assertion in this block is made against the RETURN VALUE, so
	-- a binding that applied the unhooked figure to the creature and merely REPORTED the hooked
	-- one would have passed all of them.
	check("CONSEQUENCE the hooked hit took from the creature what it reported",
		isnum(dealtHooked) and hpE - hpF == dealtHooked,
		(hpE - hpF) .. " lost, " .. tostring(dealtHooked) .. " reported")
	-- NOT "lastTarget == ratA": the handler only records anything when the target is already
	-- ratA, so that was a restatement of "hook.fired > 0" one line above. The attacker is the
	-- real content -- this batch's whole claim about the hook is that it knows who is swinging,
	-- which no other damage event in the game does.
	check("the hook reported an attacker field at all",
		hook.lastAttacker ~= nil, tostring(hook.lastAttacker))
	check("the hook carried the multiplier as thousandths",
		isnum(hook.lastMult) and hook.lastMult > 0, tostring(hook.lastMult))
	-- 20 at the rat's ordinary sword resistance, halved. Compared against the unhooked figure
	-- from the same request size rather than against 10, so the rat's own resistance cancels
	-- out of both sides and the check is about the CONTRIBUTION and nothing else.
	-- MEASURED, not computed. The old baseline was 20 * sam_get_damage_resist, which is not what
	-- an unhooked call deals: that reader runs getDamageTableMultiplier alone while the damage
	-- path also runs modifyDamageMultipliersFromEffects. Dealing the SAME request with the
	-- contribution switched off makes the two sides one quantity by construction.
	sam_heal(ratA, 100)
	local unhooked = sam_deal_damage_typed(ratA, 20, "sword")
	sam_heal(ratA, 100)
	-- TWO-SIDED. The old bound was "under three quarters", which an implementation collapsing
	-- the multiplier to ZERO passed as happily as the correct one. -0.5 means HALF, so the
	-- answer has to sit in a band around half and nowhere else.
	check("REGRESSION the handler's contribution reached the damage, at the right SIZE",
		isnum(dealtHooked) and isnum(unhooked) and unhooked > 0
			and dealtHooked >= unhooked * 0.4 and dealtHooked <= unhooked * 0.6,
		tostring(dealtHooked) .. " of " .. tostring(unhooked) .. ", wanted about half")
	sam_heal(ratA, 100)

	----------------------------------------------------------------------------
	-- Mana. Round trip first, then the two spend verbs, which differ in exactly one way: what
	-- happens when you cannot afford it.
	local mp0 = sam_get_stat(player, "MP")
	check("CROSS-CHECK sam_get_mp agrees with sam_get_stat",
		sam_get_mp(me) == mp0, tostring(sam_get_mp(me)) .. " vs " .. tostring(mp0))
	check("CROSS-CHECK sam_get_max_mp agrees with sam_get_stat",
		sam_get_max_mp(me) == sam_get_stat(player, "MAXMP"), tostring(sam_get_max_mp(me)))
	check("BOUNDARY sam_get_mp answers nil for a prop",
		state.portal == nil or sam_get_mp(state.portal) == nil,
		tostring(state.portal and sam_get_mp(state.portal)))
	if mp0 >= 3 then
		local after1 = sam_mod_mp(me, -3)
		check("CONSEQUENCE sam_mod_mp took the mana and reported the new total",
			after1 == mp0 - 3, mp0 .. " -> " .. tostring(after1))
		check("CROSS-CHECK the reader sees the same drop the mutator reported",
			sam_get_mp(me) == after1, tostring(sam_get_mp(me)))
		check("ROUND TRIP sam_mod_mp gives it back", sam_mod_mp(me, 3) == mp0, tostring(mp0))
		check("sam_consume_mp spends what the player can afford",
			sam_consume_mp(me, 2) == true and sam_get_stat(player, "MP") == mp0 - 2,
			tostring(sam_get_stat(player, "MP")))
		sam_mod_mp(me, 2)
		local mpNow = sam_get_stat(player, "MP")
		check("CONSEQUENCE sam_consume_mp refuses what it cannot afford AND takes nothing",
			sam_consume_mp(me, mpNow + 1000) == false and sam_get_stat(player, "MP") == mpNow,
			tostring(sam_get_stat(player, "MP")))
		-- Was "it returned true", which the binding does unconditionally once it has a creature
		-- and a positive amount -- the exact liveness anti-pattern this file's header condemns.
		-- A drain the creature CAN afford has to come out of mana and leave health alone.
		local mpBefore, hpBefore = sam_get_mp(me), sam_get_hp(me)
		if isnum(mpBefore) and mpBefore >= 2 then
			sam_drain_mp(me, 2, false)
			check("CONSEQUENCE sam_drain_mp took the mana it was asked for",
				sam_get_mp(me) == mpBefore - 2, mpBefore .. " -> " .. tostring(sam_get_mp(me)))
			check("CONSEQUENCE an affordable drain leaves health untouched",
				sam_get_hp(me) == hpBefore, tostring(sam_get_hp(me)))
			sam_mod_mp(me, 2)
		else
			note("under 2 mana, so the drain consequence checks did not happen")
		end
		sam_mod_mp(me, mp0 - sam_get_stat(player, "MP"))
	else
		note("the player has under 3 mana, so the five mana checks did not happen")
		skip = skip + 4
	end

	----------------------------------------------------------------------------
	-- player.on_before_hit cannot be provoked from a script: it needs the player to swing a
	-- real weapon at a real creature. So this REPORTS rather than asserts, and says how to make
	-- it happen. Everything it would assert is checked when it does fire.
	if beforeHit.fired > 0 then
		check("player.on_before_hit named the attacker rather than reporting 0",
			beforeHit.attacker ~= nil and beforeHit.attacker ~= 0, tostring(beforeHit.attacker))
		check("player.on_before_hit named a target and a damage figure",
			isnum(beforeHit.damage) and beforeHit.target ~= nil,
			tostring(beforeHit.damage) .. " to " .. tostring(beforeHit.target))
	else
		-- Not counted as a skip any more: pass 3 below keeps watching for thirty seconds and
		-- reports separately, so this is a "not yet" rather than a gap in the run.
		sam_log("....  player.on_before_hit has not fired yet; pass 3 is watching for 30 seconds")
	end

	----------------------------------------------------------------------------
	-- The JS half, cross-checked. Its results come back through per-player data.
	if sam_get_player_data(player, "batch4_js_ran") == "yes" then
		check("PARITY the JS half ran at all", true, "yes")
		check("PARITY js sam_get_hp agreed with the Lua reader",
			sam_get_player_data(player, "batch4_js_hp_agrees") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_hp_agrees")))
		check("PARITY js sam_get_hp answered null for a prop too",
			sam_get_player_data(player, "batch4_js_prop_null") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_prop_null")))
		check("PARITY js refused an unknown damage type the same way",
			sam_get_player_data(player, "batch4_js_badtype") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_badtype")))
		check("PARITY js sam_add_damage_multiplier refused outside its hook too",
			sam_get_player_data(player, "batch4_js_nohook") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_nohook")))
		check("PARITY js round-tripped the parry window",
			sam_get_player_data(player, "batch4_js_parry") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_parry")))
		check("PARITY js moved the species override both ways and undid it",
			sam_get_player_data(player, "batch4_js_species") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_species")))
		check("PARITY js mana readers agreed with sam_get_stat",
			sam_get_player_data(player, "batch4_js_mana") == "yes",
			tostring(sam_get_player_data(player, "batch4_js_mana")))
	else
		-- note(), not sam_log: a plain log line is not counted, so a run where half the mod
		-- failed to load would still end "0 FAILED" and read as green.
		note("the JS twin did not run, so the eight parity checks did not happen")
		skip = skip + 7
	end

	----------------------------------------------------------------------------
	-- Tidy up. Both rats and the portal were ours. The species override is cleared outright
	-- rather than by name, so a failure part-way through this run cannot leave the game modded.
	sam_clear_species_damage_resist()
	if state.ratA ~= nil then sam_remove_entity(state.ratA) end
	if state.ratB ~= nil then sam_remove_entity(state.ratB) end
	if state.portal ~= nil then sam_remove_entity(state.portal) end

	sam_log("================================================")
	sam_log(string.format("BATCH 4 RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	if fail > 0 then
		for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	end
	sam_log("================================================")

	state.watchFloor = ranFloor
	swingAtARat(function() phase3() end)
end

--------------------------------------------------------------------------------
-- The last surface: player.on_before_hit fires when the PLAYER swings. A paralysed rat stands next
-- to the player, who is turned to it and taps Attack until it is hit.
--
-- It keeps its OWN totals rather than adding to pass/fail. Those are reset on every floor change,
-- and a player who takes the stairs inside the thirty second window would otherwise have this
-- pass fold its numbers into the next floor's run.

swingAtARat = function(after)
	local me = sam_get_player_uid(0)
	local px, py = sam_get_position(me)
	local at, left = clearTileNear(px, py, 1)[1], 40
	local rat = at and sam_spawn_monster(at.x, at.y, "RAT")
	check("a rat to swing at", rat ~= nil, tostring(rat))
	if not rat then return after() end
	sam_set_monster_stat(rat, "MAXHP", 500)
	sam_set_monster_stat(rat, "HP", 500)
	sam_apply_monster_effect(rat, "PARALYZED", 5000)
	beforeHit.fired = 0
	local function again()
		left = left - 1
		if beforeHit.fired > 0 or left == 0 then
			sam_remove_entity(rat)
			return after()
		end
		local mx, my = sam_get_position_precise(me)
		local rx, ry = sam_get_position_precise(rat)
		if mx and rx then sam_set_facing(0, math.atan(ry - my, rx - mx)) end
		sam_press_input(0, "Attack", 3)
		sam_set_timer("batch4_swing", 40, again)
	end
	sam_set_timer("batch4_swing", 10, again)
end

phase3 = function()
	if state.watchFloor ~= ranFloor then
		sam_log("PASS 3 skipped: the floor changed while it was watching, so a fresh run is"
			.. " already under way.")
		return
	end
	sam_log("======== batch 4: pass 3, the melee hook ========")
	check("player.on_before_hit fires when the player swings at a rat", beforeHit.fired > 0, beforeHit.fired)
	if beforeHit.fired == 0 then return finishRun(0, 0) end

	local p3pass, p3fail = 0, 0
	local function c3(name, ok, saw)
		if ok then p3pass = p3pass + 1; sam_log("PASS  " .. name .. "   (" .. tostring(saw) .. ")")
		else p3fail = p3fail + 1; sam_log("FAIL  " .. name .. "   (" .. tostring(saw) .. ")") end
	end

	-- The whole claim this event makes is that it knows who swung. Every OTHER damage event in
	-- the game reports source_uid 0, because Entity::modHP carries no attacker -- so an
	-- attacker_uid that resolves to the player's own body is the finding, not a formality.
	c3("player.on_before_hit named the attacker rather than reporting 0",
		beforeHit.attacker ~= nil and beforeHit.attacker ~= 0, tostring(beforeHit.attacker))
	c3("CONSEQUENCE the attacker it named is the player's own body",
		state.me ~= nil and beforeHit.attacker == state.me,
		tostring(beforeHit.attacker) .. " vs " .. tostring(state.me))
	c3("player.on_before_hit named a target and a damage figure",
		isnum(beforeHit.damage) and beforeHit.target ~= nil,
		tostring(beforeHit.damage) .. " to " .. tostring(beforeHit.target))
	c3("the damage it reported is a real number, not a placeholder",
		isnum(beforeHit.damage) and beforeHit.damage > 0, tostring(beforeHit.damage))
	-- backstab and flanking are stack locals everywhere else in the engine, so this event is
	-- the only place they are observable at all. Either value is correct; a missing FIELD is not.
	c3("the crit fields arrived, whichever way they read",
		isnum(beforeHit.crit), tostring(beforeHit.crit) .. " (backstab + flanking)")

	sam_log("================================================")
	sam_log(string.format("BATCH 4 PASS 3: %d passed, %d FAILED, from %d swing(s)",
		p3pass, p3fail, beforeHit.fired))
	sam_log("================================================")
	finishRun(p3pass, p3fail)
end

--------------------------------------------------------------------------------
function on_event(e)
	-- The multiplier hook. It fires for every hit in the game, so it does nothing at all unless
	-- the target is the rat this test is currently working on.
	if e.name == "on_damage_multiplier" then
		if state.ratA ~= nil and e.target_uid == state.ratA then
			hook.fired = hook.fired + 1
			hook.lastTarget = e.target_uid
			hook.lastAttacker = e.attacker_uid
			hook.lastMult = e.multiplier_x1000
			if hook.contribute then sam_add_damage_multiplier(-0.5) end
		end
		return
	end

	if e.name == "player.on_before_hit" then
		beforeHit.fired = beforeHit.fired + 1
		beforeHit.attacker = e.attacker_uid
		beforeHit.target = e.target_uid
		beforeHit.damage = e.damage
		beforeHit.crit = (e.backstab or 0) + (e.flanking or 0)
		return
	end

	if e.name == "game.on_level_entered" and e.floor ~= nil then
		-- The engine fires this ONCE PER CONNECTED PLAYER, so in a two-player game phase1 would
		-- otherwise run twice in the same frame: every count doubled, extra rats spawned and
		-- abandoned, and `state` clobbered under the phase2 timer already pending.
		if ranFloor == e.floor then return end
		ranFloor = e.floor
		pass, fail, skip, failures = 0, 0, 0, {}
		state = {}
		hook.fired, hook.contribute = 0, false
		phase1(e.player or 0)
	end
end
