-- VisionTest: a race's "vision" / "sneak_vision" and the VISION / SNEAK_VISION stat modifiers.
--
--   tools/run_mod_test.sh VisionTest --race visiontest:owl --class rogue
--
-- HOW IT MEASURES. Barony keeps a SHARED lightmap (every light that is not a player's: wall
-- torches, lit rooms) and one per player, which is the shared light PLUS that player's own glow.
-- sam_get_light_at(x, y) reads the first and sam_get_light_at(x, y, 0) the second, so their
-- difference, summed over every tile within 8 of the player, is the player's own light and
-- nothing else. That matters: the first version summed the player's map alone, and torch flicker
-- moved it by 5% between two samples with nothing changed. Each state is sampled three times,
-- three ticks apart, after six ticks to settle (the light is rebuilt once a tick).
--
-- THE RACE PATH, through the clamp. S.A.M's part is (race + adds) x multipliers, clamped to -4..6,
-- and the engine's own part (Perception) is added untouched. The Owl declares vision 6. With the
-- race applied, a VISION modifier of -6 leaves S.A.M's part at 0, the same as x0; WITHOUT the race
-- it would be -6, clamped to -4, far darker than x0. So "minus six is at least as bright as x0" can
-- only hold if the race's 6 is really there. (Run without --race and it fails: 66 against 764.)
--
-- THE SNEAKING LIGHT needs the Sneak key held, which nobody does in an unattended run. So after
-- the walking checks the test waits 20 seconds of game time for Sneak: if it is held (by a person,
-- or by a tool pressing the key on the window) the sneaking checks run, and if not they are logged
-- as SKIPPED and the run still passes. Use a class without a shield (--class rogue): with a shield
-- in hand the same key defends instead of sneaking. While sneaking, VISION is held at x0 so the
-- only thing that differs between samples is the sneaking bonus.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local me, px, py
local function glowOnce()
	local sum = 0
	for dx = -8, 8 do
		for dy = -8, 8 do
			local mine = sam_get_light_at(px + dx, py + dy, 0) or 0
			local shared = sam_get_light_at(px + dx, py + dy) or 0
			if mine > shared then sum = sum + (mine - shared) end
		end
	end
	return sum
end

-- Within 2% (and at least 2): the same light, allowing for rounding.
local function same(a, b) return math.abs(a - b) <= math.max(2, 0.02 * math.max(a, b)) end

local L = {}
local samples = {}
local run = nil   -- { steps, index, wait, onDone, needSneak }

local function runSteps(steps, needSneak, onDone)
	run = { steps = steps, index = 1, wait = 6, onDone = onDone, needSneak = needSneak }
	samples = {}
	steps[1].set()
end

local function sneaking() return sam_is_action_held(0, "Sneak") == true end

local sneakResult = "skipped"   -- "skipped", "released" or "measured"

local function finish()
	check("with nothing added the Owl's vision 6 lights more than a VISION modifier of x0",
		L.none > L.zero and not same(L.none, L.zero), L.none .. " vs " .. L.zero)
	check("a VISION multiplier leaves Perception's own light bonus alone (x0 plus PER +20 is brighter than x0)",
		L.per_zero > L.zero and not same(L.per_zero, L.zero), L.per_zero .. " vs " .. L.zero)
	check("RACE: VISION -6 is at least as bright as x0 (only true if the race's +6 is really there)",
		L.minus6 >= L.zero or same(L.minus6, L.zero), L.minus6 .. " vs " .. L.zero)
	check("and darker than the Owl's full vision", L.minus6 < L.none and not same(L.minus6, L.none), L.minus6 .. " vs " .. L.none)
	check("CLAMP: VISION +100 on top of the race lights no more than the race alone (both clamp to 6)",
		same(L.plus100, L.none), L.plus100 .. " vs " .. L.none)
	check("SNEAK_VISION +5 while walking changes nothing (it is the sneaking light only)",
		same(L.sneakmod, L.none), L.sneakmod .. " vs " .. L.none)
	check("removing every modifier puts the light back", same(L.none2, L.none), L.none2 .. " vs " .. L.none)

	if sneakResult == "measured" then
		check("SNEAKING: the sneaking light at SNEAK_VISION x0 is bigger than the walking light at x0 (vanilla's own +2)",
			L.s_zero > L.zero and not same(L.s_zero, L.zero), L.s_zero .. " vs " .. L.zero)
		check("SNEAKING: the Owl's sneak_vision 3 lights more than SNEAK_VISION x0 (the race's bonus is really there)",
			L.s_race > L.s_zero and not same(L.s_race, L.s_zero), L.s_race .. " vs " .. L.s_zero)
		check("SNEAKING: a SNEAK_VISION +2 modifier stacks on the race's 3",
			L.s_plus2 > L.s_race and not same(L.s_plus2, L.s_race), L.s_plus2 .. " vs " .. L.s_race)
		check("SNEAKING: removing it puts the race's light back", same(L.s_back, L.s_race), L.s_back .. " vs " .. L.s_race)
	else
		sam_log("SKIP  the four sneaking checks: " .. (sneakResult == "released"
			and "Sneak was let go before they were measured." or "nobody held Sneak in the 20 seconds."))
	end

	sam_remove_stat_modifier(0, "probe"); sam_remove_stat_modifier(0, "sz"); sam_remove_stat_modifier(0, "per")
	sam_log(string.format("VISION RESULT: %d passed, %d FAILED, sneaking %s", pass, fail, sneakResult))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local waitForSneak = nil
local function sneakPhase()
	sam_log("Hold Sneak now to measure the sneaking light (waiting 20 seconds).")
	waitForSneak = 1000
end

local function startChecks()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)
	check("the player has a position", px ~= nil, tostring(px) .. "," .. tostring(py))
	check("the player is the Owl (-samtestrace put the race on)", sam_get_race(0) == "visiontest:owl", sam_get_race(0))

	-- Names and refusals, before anything is measured.
	check("VISION is a stat sam_add_stat_modifier accepts", sam_add_stat_modifier(0, "VISION", "probe", 1) == true, "add 1")
	local r = sam_get_stat_modifier(0, "VISION", "probe")
	check("and reads back", r ~= nil and r.add == 1, r and (tostring(r.add) .. " x" .. tostring(r.multiply)) or "nil")
	check("stat names are not case sensitive", sam_add_stat_modifier(0, "sneak_vision", "probe2", 1) == true, "sneak_vision")
	sam_remove_stat_modifier(0, "probe"); sam_remove_stat_modifier(0, "probe2")
	check("an unknown stat is still refused", sam_add_stat_modifier(0, "NIGHT_VISION", "x", 1) == false, "NIGHT_VISION")

	local gx, gy
	for r2 = 2, 6 do
		for dx = -r2, r2 do for dy = -r2, r2 do
			if not gx and sam_is_spawnable(px + dx, py + dy) then gx, gy = px + dx, py + dy end
		end end
	end
	local goblin = gx and sam_spawn_monster(gx, gy, "goblin") or nil
	check("a goblin to try it on", goblin ~= nil, tostring(goblin))
	if goblin then
		check("a creature takes an ordinary modifier", sam_add_monster_stat_modifier(goblin, "STR", "g", 1) == true, "STR")
		check("but VISION is refused for a creature (no light of its own)", sam_add_monster_stat_modifier(goblin, "VISION", "g", 1) == false, "VISION")
		check("and so is SNEAK_VISION", sam_add_monster_stat_modifier(goblin, "SNEAK_VISION", "g", 1) == false, "SNEAK_VISION")
		sam_remove_entity(goblin)
	end

	runSteps({
		{ key = "none",     set = function() end },
		{ key = "zero",     set = function() sam_add_stat_modifier(0, "VISION", "probe", 0, 0) end },
		-- Perception up by 20 (its light bonus is clamp(PER / 5, 0, 2), so 2) while VISION stays x0.
		{ key = "per_zero", set = function() sam_add_stat_modifier(0, "PER", "per", 20) end },
		{ key = "minus6",   set = function() sam_remove_stat_modifier(0, "per"); sam_add_stat_modifier(0, "VISION", "probe", -6, 1) end },
		{ key = "plus100",  set = function() sam_add_stat_modifier(0, "VISION", "probe", 100, 1) end },
		{ key = "sneakmod", set = function() sam_remove_stat_modifier(0, "probe"); sam_add_stat_modifier(0, "SNEAK_VISION", "sneak", 5, 1) end },
		{ key = "none2",    set = function() sam_remove_stat_modifier(0, "sneak") end },
	}, false, sneakPhase)
end

-- While sneaking, VISION stays at x0 so the sneaking bonus is the only thing that changes.
local sneakSteps = {
	{ key = "s_race",  set = function() sam_add_stat_modifier(0, "VISION", "probe", 0, 0) end },
	{ key = "s_zero",  set = function() sam_add_stat_modifier(0, "SNEAK_VISION", "sz", 0, 0) end },
	{ key = "s_plus2", set = function() sam_add_stat_modifier(0, "SNEAK_VISION", "sz", 2, 1) end },
	{ key = "s_back",  set = function() sam_remove_stat_modifier(0, "sz") end },
}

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
	if waitForSneak then
		if sneaking() then
			waitForSneak = nil
			sam_log("Sneak is held; measuring. Keep holding it.")
			runSteps(sneakSteps, true, function() sneakResult = "measured"; finish() end)
			run.wait = 20
		else
			waitForSneak = waitForSneak - 1
			if waitForSneak <= 0 then waitForSneak = nil; finish() end
		end
		return
	end
	if not run then return end
	if run.needSneak and not sneaking() then
		run = nil; sneakResult = "released"; finish(); return
	end
	run.wait = run.wait - 1
	if run.wait > 0 then return end
	local step = run.steps[run.index]
	samples[#samples + 1] = glowOnce()
	if #samples < 3 then run.wait = 3; return end
	L[step.key] = math.floor((samples[1] + samples[2] + samples[3]) / 3 + 0.5)
	sam_log(string.format("  the player's own glow, %s: %d  (samples %d %d %d)", step.key, L[step.key], samples[1], samples[2], samples[3]))
	samples = {}
	run.index = run.index + 1
	if run.index > #run.steps then
		local done = run.onDone
		run = nil
		done()
		return
	end
	run.steps[run.index].set()
	run.wait = 6
end
