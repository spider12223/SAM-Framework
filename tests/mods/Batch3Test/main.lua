-- Batch3Test: proves the ten world-and-entity functions added in the 2.6 batch 3 work, and
-- that the repairs the batch made to already-shipped functions are real.
--
-- WHY THESE CHECKS AND NOT SIMPLER ONES.
-- "It returned a number" passes just as happily on a wrong number, which is how three earlier
-- self-verifying test mods passed on broken code. Every check below is a RELATIONSHIP that a
-- wrong answer breaks:
--
--   round-trip    write it, read it back        (set_entity_size -> get_entity_size)
--   identity      a law that cannot be false    (you can stand where you are standing)
--   consequence   the thing it claims to do     (immune, then damage, then HP is unchanged)
--   boundary      what a real mod passes wrong  (a sentinel uid, a missing flag, 200)
--   timing        two moments                   (the removal is queued, not immediate)
--
-- Checks marked REGRESSION correspond to a specific defect this batch closed. Each one FAILS
-- against the code as it was before, which is the only way to know the fix is real.
--
-- Everything it writes to, it spawned itself, and it clears up after itself in pass 2.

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

local function near(a, b, tol)
	if type(a) ~= "number" or type(b) ~= "number" then return false end
	return math.abs(a - b) <= (tol or 0.001)
end

--------------------------------------------------------------------------------
-- Find a clear tile near the player to put test props on. Nothing is hardcoded to a map.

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

-- A blocked tile on the SAME ROW as the player, and how far away it is. The generic ring scan
-- below can return a diagonal, which a move along x would miss entirely, so the obstructed-move
-- check needs this stricter version or it fails for reasons unrelated to the code under test.
local function blockedTileOnRow(px, py)
	for d = 1, 12 do
		if not sam_is_spawnable(px + d, py) then return px + d, py, d, 1 end
		if not sam_is_spawnable(px - d, py) then return px - d, py, d, -1 end
	end
	return nil
end

local function blockedTileNear(px, py)
	for r = 1, 8 do
		for dx = -r, r do
			for dy = -r, r do
				if math.abs(dx) == r or math.abs(dy) == r then
					local x, y = px + dx, py + dy
					if not sam_is_spawnable(x, y) then return x, y end
				end
			end
		end
	end
	return nil, nil
end

--------------------------------------------------------------------------------
local state = {}

-- Forward-declared on purpose. `local function phase2` further down creates a NEW local, and
-- phase1 was already compiled by then, so its `phase2()` resolved to a GLOBAL of that name --
-- which is nil. The first run of this test died in the timer callback with "attempt to call a
-- nil value (global 'phase2')" and the entire second pass silently never happened.
local phase2

local function phase1(player)
	sam_log("======== batch 3 checks: the Lua half ========")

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

	----------------------------------------------------------------------------
	-- sam_can_stand. The reason this function exists is that checkObstacle answers
	-- CLEAR for every coordinate outside the map, so a naive wrapper would cheerfully
	-- green-light a teleport into the void.
	check("REGRESSION can_stand is false off the west edge of the map",
		sam_can_stand(me, -1, -1) == false, "(-1,-1)")
	check("REGRESSION can_stand is false far past the east edge",
		sam_can_stand(me, 100000, 100000) == false, "(100000,100000)")
	check("IDENTITY you can stand where you are already standing",
		sam_can_stand(me, px, py) == true, px .. "," .. py)
	check("can_stand refuses a shared engine marker uid",
		sam_can_stand(0, px, py) == false, "uid 0")

	local bx, by = blockedTileNear(px, py)
	if bx ~= nil then
		check("IMPLICATION a tile the map calls unwalkable is also one you cannot stand on",
			sam_can_stand(me, bx, by) == false, bx .. "," .. by)
	else
		note("no unwalkable tile within 8 of the player, so the wall case was not checked")
	end

	----------------------------------------------------------------------------
	-- Props to experiment on, so nothing the player owns is touched.
	local spots = clearTileNear(px, py, 2)
	if #spots < 2 then
		sam_log("FAIL  could not find two clear tiles near the player; the rest cannot run")
		return
	end
	local portal = sam_spawn_portal(spots[1].x, spots[1].y)
	local rat = sam_spawn_monster(spots[2].x, spots[2].y, "rat")
	check("a portal and a monster were spawned to test on",
		portal ~= nil and rat ~= nil, tostring(portal) .. " / " .. tostring(rat))
	if portal == nil or rat == nil then return end
	state.portal, state.rat, state.player = portal, rat, player

	----------------------------------------------------------------------------
	-- sam_set_entity_size, round-tripped through the reader that already existed.
	local ox, oy = sam_get_entity_size(portal)
	check("set_entity_size round-trips one value onto both axes",
		sam_set_entity_size(portal, 6) == true and select(1, sam_get_entity_size(portal)) == 6
			and select(2, sam_get_entity_size(portal)) == 6,
		tostring(select(1, sam_get_entity_size(portal))))
	check("set_entity_size takes a separate height",
		sam_set_entity_size(portal, 3, 9) == true and select(1, sam_get_entity_size(portal)) == 3
			and select(2, sam_get_entity_size(portal)) == 9,
		tostring(select(1, sam_get_entity_size(portal))) .. "," ..
		tostring(select(2, sam_get_entity_size(portal))))
	-- REGRESSION: the wire carries the size as ONE SIGNED BYTE, so 200 arrives on a
	-- client as -56 and inverts its hitbox test. Clamped, and clamped in singleplayer too.
	sam_set_entity_size(portal, 200)
	check("REGRESSION a size past 127 is clamped, not wrapped negative on the wire",
		select(1, sam_get_entity_size(portal)) == 127,
		tostring(select(1, sam_get_entity_size(portal))))
	sam_set_entity_size(portal, -5)
	check("a negative size is clamped to 0, not left to invert the collision box",
		select(1, sam_get_entity_size(portal)) == 0,
		tostring(select(1, sam_get_entity_size(portal))))
	sam_set_entity_size(portal, ox or 4, oy or 4)

	----------------------------------------------------------------------------
	-- sam_set_elevation. Refused on anything whose species code rewrites z every frame,
	-- which is every player and every monster; allowed on a prop.
	check("REGRESSION set_elevation refuses a player, whose height is rewritten every frame",
		sam_set_elevation(me, -8) == false, "player")
	check("REGRESSION set_elevation refuses a monster, for the same reason",
		sam_set_elevation(rat, -8) == false, "monster")
	local ok = sam_set_elevation(portal, -8)
	local _, _, pz = sam_get_position_precise(portal)
	check("ROUND-TRIP set_elevation on a prop reads back through get_position_precise",
		ok == true and near(pz, -8), tostring(pz))
	sam_set_elevation(portal, -99999)
	local _, _, cz = sam_get_position_precise(portal)
	check("elevation is clamped to what the network can carry", near(cz, -1023), tostring(cz))
	sam_set_elevation(portal, 0)

	----------------------------------------------------------------------------
	-- Entity flags.
	check("ROUND-TRIP a flag written is a flag read back",
		sam_set_entity_flag(portal, "PASSABLE", true) == true
			and sam_get_entity_flag(portal, "PASSABLE") == true, "PASSABLE on")
	check("...and turning it off again reads back off",
		sam_set_entity_flag(portal, "PASSABLE", false) == true
			and sam_get_entity_flag(portal, "PASSABLE") == false, "PASSABLE off")
	-- REGRESSION: nil, not false. false is a real answer to "is this passable", so
	-- returning it for a name that does not exist would send a script down the wrong branch.
	check("REGRESSION an unknown flag name reads nil, never false",
		sam_get_entity_flag(portal, "SPARKLY") == nil,
		tostring(sam_get_entity_flag(portal, "SPARKLY")))
	check("a flag that has its own function is refused here and names it",
		sam_set_entity_flag(portal, "INVISIBLE", true) == false, "INVISIBLE -> sam_set_visible")
	check("BURNING is refused here too", sam_set_entity_flag(portal, "BURNING", true) == false,
		"BURNING -> sam_set_on_fire")
	check("the network sweep's own bookkeeping is not a script's to set",
		sam_set_entity_flag(portal, "NOUPDATE", true) == false, "NOUPDATE")
	check("a missing on/off value is refused, not guessed",
		sam_set_entity_flag(portal, "PASSABLE") == false, "no third argument")
	check("...but a read-only flag is still READABLE",
		sam_get_entity_flag(portal, "INVISIBLE") ~= nil,
		tostring(sam_get_entity_flag(portal, "INVISIBLE")))

	-- The FIRE checks are in pass 2, not here, and the first run of this test is why.
	-- A monster's species init (initRat, monster_rat.cpp:26) is what sets BURNABLE, and it runs
	-- on the monster's FIRST actMonster tick under MONSTER_INIT -- not at spawn. So a rat
	-- spawned two lines ago is not burnable yet, and sam_set_on_fire correctly refused it. The
	-- test was wrong, not the binding: nothing that touches a monster's species-initialised
	-- state can run in the frame that spawned it.

	----------------------------------------------------------------------------
	-- sam_move_entity. It returns the distance it MANAGED, which is the whole point.
	local sx, sy = sam_get_position_precise(portal)
	check("moving nowhere moves nowhere", near(sam_move_entity(portal, 0, 0), 0), "0,0")
	local moved = sam_move_entity(portal, 0.5, 0)
	local nx, ny = sam_get_position_precise(portal)
	check("IDENTITY the distance it reports is the distance it actually went",
		type(moved) == "number" and near(moved * 16.0, nx - sx, 0.01),
		tostring(moved) .. " tiles vs " .. tostring((nx - sx) / 16.0))
	check("REGRESSION a shared engine marker uid is refused, not resolved to a gib",
		sam_move_entity(0, 1, 1) == nil, "uid 0")

	-- On a CLEAR tile the distance requested and the distance managed are the same number, so the
	-- check above cannot tell them apart: replacing clipMove with `x += dx*16` passes it. Aim
	-- along the row at a wall, where the two differ, and prove the portal did not end up beyond it.
	-- The FIRST version of this put the portal on the player's own tile, and the player blocked the
	-- very first sub-step, so it reported "0.0 of 5 tiles" -- passing, but by never moving at all.
	-- A stub that always returned 0 would have passed it too. Start one tile clear of the player
	-- instead and demand a STRICTLY PARTIAL move: greater than zero (it really travelled) and less
	-- than asked (it really stopped). Neither the old full-distance behaviour nor a hardcoded 0
	-- can satisfy both.
	local wallX, wallY, wallDist, wallDir = blockedTileOnRow(px, py)
	if wallX ~= nil and wallDist >= 3 then
		-- every tile between the player and wallX is spawnable, by how blockedTileOnRow scans
		local startX = px + wallDir
		sam_set_position(portal, startX, py)
		local far = wallDist + 3            -- deliberately past the wall
		local got = sam_move_entity(portal, far * wallDir, 0)
		local ex, ey = sam_get_position(portal)
		check("REGRESSION a long move is stopped BY the wall, not stepped over it",
			type(got) == "number" and got > 0.01 and got < far - 0.01,
			tostring(got) .. " of " .. far .. " tiles asked")
		check("...and it ended on THIS side of the wall",
			type(ex) == "number" and ((wallDir > 0 and ex < wallX) or (wallDir < 0 and ex > wallX)),
			tostring(ex) .. " vs wall at " .. wallX)
		sam_set_position(portal, spots[1].x, spots[1].y)
	else
		note("no wall at least 3 tiles along the player's row, so the obstructed-move checks did not run")
	end

	----------------------------------------------------------------------------
	-- sam_apply_force. A raw velocity write does NOTHING to a creature, because both act
	-- functions throw velocity away unless the knockback effect is active. So the check is
	-- not "did it return true", it is "is the effect actually there afterwards".
	-- The KNOCKBACK effect is the binding's PRECONDITION, not its result: samApplyForce sets it
	-- as its very first action, before writing any velocity. So asserting the effect proves
	-- nothing -- delete both velocity writes and this still passed. Read the velocity back, at an
	-- OFF-AXIS angle so a swapped cos/sin or a negated angle is caught as well.
	local ang = 0.5
	local shoved = sam_apply_force(rat, 1.2, ang)
	local vx, vy = sam_get_velocity(rat)
	check("CONSEQUENCE shoving a monster knocks it back AND moves it that exact way",
		shoved == true and sam_monster_has_effect(rat, "KNOCKBACK") == true
			and near(vx, math.cos(ang) * 1.2, 0.01) and near(vy, math.sin(ang) * 1.2, 0.01),
		tostring(vx) .. "," .. tostring(vy))
	check("a force past the tunnelling ceiling is clamped to 7, not refused",
		sam_apply_force(rat, 999, 0.0) == true and near(select(1, sam_get_velocity(rat)), 7.0, 0.01),
		tostring(select(1, sam_get_velocity(rat))))
	check("REGRESSION apply_force refuses an entity nothing can push (a decorative portal)",
		sam_apply_force(portal, 1.0, 0.0) == false, "portal")

	----------------------------------------------------------------------------
	-- sam_set_damage_immune. The strongest check in the batch: deal real damage and
	-- watch the health not move.
	local hp0 = sam_get_monster_stat(rat, "HP")
	sam_deal_damage(rat, 1)
	local hp1 = sam_get_monster_stat(rat, "HP")
	check("BASELINE damage to an ordinary monster reduces its health",
		type(hp0) == "number" and type(hp1) == "number" and hp1 < hp0,
		tostring(hp0) .. " -> " .. tostring(hp1))
	check("set_damage_immune is accepted", sam_set_damage_immune(rat, true) == true, "on")
	check("...and reads back", sam_is_damage_immune(rat) == true,
		tostring(sam_is_damage_immune(rat)))
	sam_deal_damage(rat, 1)
	local hp2 = sam_get_monster_stat(rat, "HP")
	check("CONSEQUENCE an immune monster takes the hit and loses no health",
		hp2 == hp1, tostring(hp1) .. " -> " .. tostring(hp2))
	sam_set_damage_immune(rat, false)
	sam_deal_damage(rat, 1)
	local hp3 = sam_get_monster_stat(rat, "HP")
	check("CONSEQUENCE turning it off lets damage through again",
		type(hp3) == "number" and hp3 < hp2, tostring(hp2) .. " -> " .. tostring(hp3))
	check("a missing on/off value is refused here too",
		sam_set_damage_immune(rat) == false, "no second argument")

	----------------------------------------------------------------------------
	-- The repairs this batch made to functions that were already shipped.
	check("REGRESSION set_scale refuses a shared engine marker uid",
		sam_set_scale(0, 1.5) == false, "uid 0")
	-- REGRESSION: a scale of 0 used to silently become 1.0, which is FULL SIZE -- the opposite of
	-- what was asked -- with a true return and nothing in the log.
	check("REGRESSION a scale of 0 is refused, not quietly turned into full size",
		sam_set_scale(portal, 0) == false, "0")
	check("REGRESSION set_damage_immune refuses a prop, whose health modHP does not govern",
		sam_set_damage_immune(portal, true) == false, "portal")
	check("REGRESSION set_position refuses one too",
		sam_set_position(0, px, py) == false, "uid 0")
	check("REGRESSION set_visible with the flag left out is refused, not read as hide",
		sam_set_visible(portal) == false, "no second argument")
	-- REGRESSION: lua_toboolean says TRUE for the number 0 and JS_ToBool says FALSE, so
	-- this one call used to mean opposite things in the two runtimes.
	sam_set_visible(portal, 0)
	check("REGRESSION the number 0 means false in Lua now, matching JavaScript",
		sam_is_visible(portal) == false, tostring(sam_is_visible(portal)))
	sam_set_visible(portal, true)
	-- REGRESSION: the reader sweep. sam_get_monster_target answers 0 for a monster chasing
	-- nobody, so feeding that straight back into a reader is ordinary code, and it used to
	-- report some gib's position as the target's.
	check("REGRESSION reading a position from uid 0 gives nil, not a gib's position",
		sam_get_position(0) == nil, tostring(sam_get_position(0)))
	check("REGRESSION reading a type from uid 0 gives nil too",
		sam_get_entity_type(0) == nil, tostring(sam_get_entity_type(0)))

	----------------------------------------------------------------------------
	-- Deferred removal. The uid must still resolve THIS frame, because the engine that
	-- called into this script is still holding the pointer, and must be gone by the next.
	check("remove_entity accepts the portal", sam_remove_entity(portal) == true, "queued")
	check("REGRESSION the removal is deferred: still readable this frame",
		sam_get_entity_type(portal) ~= nil, tostring(sam_get_entity_type(portal)))

	sam_log(string.format("---- lua pass 1: %d passed, %d failed, %d skipped ----", pass, fail, skip))

	sam_set_timer("batch3_phase2", 100, function() phase2() end)
end

--------------------------------------------------------------------------------
phase2 = function()
	check("REGRESSION the queued removal really happened by the next pass",
		sam_get_entity_type(state.portal) == nil, tostring(sam_get_entity_type(state.portal)))

	----------------------------------------------------------------------------
	-- sam_set_on_fire, now that the rat has had a frame to run its own setup and is BURNABLE.
	-- The engine's own SetEntityOnFire answers FALSE for something that was already alight, so
	-- a binding that passed its boolean through would report failure about a visibly burning
	-- thing and a retry loop would spin for ever.
	local rat = state.rat
	if rat ~= nil then
		check("a spawned monster IS burnable once it has had one frame to set itself up",
			sam_get_entity_flag(rat, "BURNABLE") == true,
			tostring(sam_get_entity_flag(rat, "BURNABLE")))
		local lit = sam_set_on_fire(rat)
		check("CONSEQUENCE setting a monster on fire really sets the BURNING flag",
			lit == true and sam_get_entity_flag(rat, "BURNING") == true, tostring(lit))
		check("REGRESSION lighting something already alight answers true, not the engine's false",
			sam_set_on_fire(rat) == true, "second call")
		sam_set_on_fire(rat, false)
		check("CONSEQUENCE putting it out really clears the flag",
			sam_get_entity_flag(rat, "BURNING") == false,
			tostring(sam_get_entity_flag(rat, "BURNING")))
	end

	local player = state.player or 0
	local jsRan = sam_get_player_data(player, "batch3_js_ran")
	if jsRan ~= nil then
		check("PARITY js also refused an off-map can_stand",
			sam_get_player_data(player, "batch3_js_offmap") == "false",
			tostring(sam_get_player_data(player, "batch3_js_offmap")))
		check("PARITY js also read nil for an unknown flag name",
			sam_get_player_data(player, "batch3_js_badflag") == "null",
			tostring(sam_get_player_data(player, "batch3_js_badflag")))
		check("PARITY js also refused set_visible with no flag",
			sam_get_player_data(player, "batch3_js_novisarg") == "refused",
			tostring(sam_get_player_data(player, "batch3_js_novisarg")))
		check("PARITY js clamped an oversized entity size the same way",
			sam_get_player_data(player, "batch3_js_sizeclamp") == "127",
			tostring(sam_get_player_data(player, "batch3_js_sizeclamp")))
		check("PARITY js also saw damage immunity actually stop the damage",
			sam_get_player_data(player, "batch3_js_immune") == "held",
			tostring(sam_get_player_data(player, "batch3_js_immune")))
	else
		-- note(), not sam_log: this used to print a line nobody counts, so a run where half the
		-- mod failed to load still ended "0 FAILED, 0 skipped" and read as green.
		note("the JS twin did not run, so the five parity checks did not happen")
		skip = skip + 4
	end

	-- tidy up: the rat was ours
	if state.rat ~= nil then sam_remove_entity(state.rat) end

	sam_log("================================================")
	sam_log(string.format("BATCH 3 RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	if fail > 0 then
		for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	end
	sam_log("================================================")

	-- An unattended run ends here, with the JavaScript half's checks counted in. A half that never
	-- finished counts as a failure.
	sam_set_timer("batch3_end", 60, function()
		local p, f = tostring(sam_get_player_data(player, "batch3_js_result")):match("^(%d+)/(%d+)$")
		check("the JavaScript half finished", p ~= nil, tostring(p) .. " passed, " .. tostring(f) .. " failed")
		sam_test_done(pass + (tonumber(p) or 0), fail + (tonumber(f) or 0))
	end)
end

--------------------------------------------------------------------------------
local ranFloor = nil

function on_event(e)
	if e.name == "game.on_level_entered" and e.floor ~= nil then
		-- The engine fires this ONCE PER CONNECTED PLAYER (game.cpp:2626 loops MAXPLAYERS), so in
		-- a two-player game phase1 used to run twice in the same frame: every count doubled, a
		-- second rat was spawned and abandoned, and `state` was clobbered under the phase2 timer
		-- that was already pending. Counters also accumulated across floors, so a failure on
		-- floor 1 still showed on floor 3.
		if ranFloor == e.floor then return end
		ranFloor = e.floor
		pass, fail, skip, failures = 0, 0, 0, {}
		phase1(e.player or 0)
	end
end
