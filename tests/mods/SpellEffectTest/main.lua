-- SpellEffectTest: proves a custom SPELL can apply a custom EFFECT to a monster, and that a mod
-- spell is reported to scripts under the id its JSON declared.
--
--   tools/run_mod_test.sh SpellEffectTest
--
-- This came from a modder whose custom spell applied poison on hit but whose own "Plague" effect
-- never showed up. Three things were wrong at once, and each has a check that fails without its fix:
--
--   * plague_bolt (force payload, on_hit_effect = the effect's exact id): the effect must LAND.
--   * plague_venom (poison payload): that payload's helper reported a hit under the vanilla
--     SPELL_POISON id, so the custom on_hit_effect was skipped. The monster must be poisoned
--     AND have plague. "Poisoned but no plague" is exactly the old bug, so the check is the
--     relationship between the two, not the effect alone.
--   * plague_typo (on_hit_effect = "plague", not the id): must apply NOTHING. A control: a
--     resolver that guessed would pass the first two and apply plague here too. The bolt must
--     still HIT (the monster loses health), or "no plague" proves nothing.
--   * player.on_spell_cast must say "spelleffecttest:plague_bolt", not the engine's internal
--     "spell_sam_spelleffecttest_plague_bolt", and must still say "spell_forcebolt" for a vanilla one.
--
--   * the recipe in docs/scripting-reference.md: a handler that matches the spell by its id, spawns
--     two rats with sam_spawn_monster, makes each a follower with sam_make_follower and returns
--     false. Cancelled means no missile and no hit; the rats must be the caster's ALLIES.
--
-- A bolt can hit a wall, or fizzle, so each spell is tried at up to eight spots with a fresh monster.
-- A broken build never lands at ANY of them; that is what the checks rely on.

local pass, fail = 0, 0

local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local PLAGUE = "spelleffecttest:plague"
local BOLT   = "spelleffecttest:plague_bolt"
local VENOM  = "spelleffecttest:plague_venom"
local TYPO   = "spelleffecttest:plague_typo"
local SUMMON = "spelleffecttest:plague_summon"

local summonedRats = nil    -- the rats the cast hook spawned AND sam_make_follower accepted

local state = {}
local castNames = {}        -- every player.on_spell_cast: { name, id }
local timerCount = 0

-- Timers survive the stairs; a callback from an old run must not touch a new one.
local function later(ticks, fn)
	local run = state
	timerCount = timerCount + 1
	sam_set_timer("spelleffecttest_" .. timerCount, ticks, function() if state == run then fn() end end)
end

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

local function readEffects(uid)
	local out = { plague = false, plagueTicks = nil, poisoned = false }
	local list = sam_get_monster_effects(uid)
	if type(list) ~= "table" then return out end
	for _, ef in ipairs(list) do
		if ef.name == PLAGUE then out.plague = true; out.plagueTicks = ef.ticks end
		if ef.name == "poisoned" then out.poisoned = true end
	end
	return out
end

-- Fire `spell` at a fresh paralysed goblin on each spot until `stop(result)` says enough.
local function trySpell(player, spots, spell, stop, onDone)
	local result = { casts = 0, plague = false, plagueTicks = nil, poisoned = false, hpDrop = false, spots = 0 }
	local i = 0
	local function nextSpot()
		i = i + 1
		if stop(result) or i > #spots then onDone(result); return end
		local s = spots[i]
		local g = sam_spawn_monster(s.x, s.y, "goblin")
		if not g then nextSpot(); return end
		sam_apply_monster_effect(g, "PARALYZED", 3000)
		local hp0 = sam_get_monster_stat(g, "HP")
		result.spots = result.spots + 1
		if sam_cast_spell_at(player, g, spell) then result.casts = result.casts + 1 end
		later(75, function()
			local e = readEffects(g)
			if e.plague then result.plague = true; result.plagueTicks = e.plagueTicks end
			if e.poisoned then result.poisoned = true end
			if sam_get_monster_stat(g, "HP") < hp0 then result.hpDrop = true end
			sam_remove_entity(g)
			nextSpot()
		end)
	end
	nextSpot()
end

local function finish()
	sam_log(string.format("SPELL EFFECT RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local function run()
	local player = 0
	local me = sam_get_player_uid(player)
	if not me then check("a player body exists", false, "nil"); finish(); return end
	local px, py = sam_get_position(me)
	local spots = tilesAround(px, py, 3, 7, 8)
	check("there is room to place targets", #spots >= 2, #spots .. " spots")
	if #spots == 0 then finish(); return end

	-- 1. The vanilla spell name, through the same event.
	local g0 = sam_spawn_monster(spots[1].x, spots[1].y, "goblin")
	if g0 then sam_apply_monster_effect(g0, "PARALYZED", 3000); sam_cast_spell_at(player, g0, "SPELL_FORCEBOLT") end

	later(60, function()
		if g0 then sam_remove_entity(g0) end
		local vanillaSeen = false
		for _, c in ipairs(castNames) do if c.name == "spell_forcebolt" then vanillaSeen = true end end
		check("a vanilla spell still reports the engine's name", vanillaSeen, #castNames .. " casts seen")

		-- 2. A force bolt with a custom effect.
		trySpell(player, spots, BOLT, function(r) return r.plague end, function(rb)
			check("plague_bolt: the custom effect lands on the monster", rb.plague, rb.casts .. " casts, " .. rb.spots .. " spots")
			check("plague_bolt: it arrives with its own duration (500 ticks, a little spent)",
				rb.plagueTicks ~= nil and rb.plagueTicks > 100 and rb.plagueTicks <= 500, tostring(rb.plagueTicks))

			-- 3. A poison bolt with a custom effect: both, or it is the old bug.
			trySpell(player, spots, VENOM, function(r) return r.plague end, function(rv)
				check("plague_venom: the poison payload still poisons", rv.poisoned, rv.casts .. " casts")
				check("plague_venom: AND the custom effect lands (poisoned without plague is the old bug)",
					rv.plague and rv.poisoned, "plague " .. tostring(rv.plague) .. ", poisoned " .. tostring(rv.poisoned))

				-- 4. The misspelled id: the bolt hits, the effect does not appear.
				trySpell(player, spots, TYPO, function(r) return r.hpDrop end, function(rt)
					check("plague_typo: the bolt itself still hits (the monster lost health)", rt.hpDrop, rt.casts .. " casts")
					check("plague_typo: a misspelled effect id applies nothing", rt.plague == false, tostring(rt.plague))

					-- 5. The names the event carried for the mod's spells.
					local sawDeclared, sawMangled, idOk = false, false, false
					for _, c in ipairs(castNames) do
						if c.name == BOLT then sawDeclared = true; if c.id >= 2000 then idOk = true end end
						if string.sub(c.name, 1, 10) == "spell_sam_" then sawMangled = true end
					end
					check("on_spell_cast names a mod spell by its declared id", sawDeclared, #castNames .. " casts seen")
					check("and carries its runtime id (2000 or more)", idOk, "")
					check("no cast reported the internal spell_sam_ name", sawMangled == false, tostring(sawMangled))

					-- 6. The documented recipe: a script on player.on_spell_cast does the work and
					-- cancels the bolt. The bolt is a force bolt that WOULD hurt the goblin, so a
					-- cancel that did not cancel shows up as lost health and a missile uid.
					local gs = sam_spawn_monster(spots[1].x, spots[1].y, "goblin")
					if not gs then check("the summon check has a target", false, "no goblin"); finish(); return end
					sam_apply_monster_effect(gs, "PARALYZED", 3000)
					local hp0 = sam_get_monster_stat(gs, "HP")
					local missile = sam_cast_spell_at(player, gs, SUMMON)
					-- The rats are the caster's allies now, so they would walk over and bite the paralysed
					-- goblin and spoil the "kept its health" check below. They are looked at straight away
					-- and removed before they have had time to get there.
					later(5, function()
						local allies = 0
						for _, rat in ipairs(summonedRats or {}) do
							if sam_is_friend(rat, me) and sam_is_enemy(rat, me) == false then allies = allies + 1 end
						end
						check("the script ran from the cast hook and spawned two rats that follow the caster",
							summonedRats ~= nil and #summonedRats == 2, tostring(summonedRats and #summonedRats))
						check("and both rats are the caster's allies, not wild", allies == 2, allies .. " of 2")
						for _, rat in ipairs(summonedRats or {}) do sam_remove_entity(rat) end
					end)
					later(75, function()
						check("returning false cancelled the cast (no missile)", missile == nil, tostring(missile))
						check("and the bolt never hit (the goblin kept its health)",
							sam_get_monster_stat(gs, "HP") == hp0, hp0 .. " -> " .. tostring(sam_get_monster_stat(gs, "HP")))
						sam_remove_entity(gs)
						finish()
					end)
				end)
			end)
		end)
	end)
end

function on_event(e)
	if e.name == "player.on_spell_cast" then
		castNames[#castNames + 1] = { name = e.spell_name, id = e.spell_id }
		if e.spell_name == SUMMON then
			-- Exactly the recipe in docs/scripting-reference.md.
			summonedRats = {}
			local x, y = sam_get_position(sam_get_player_uid(e.player))
			for i = 1, 2 do
				local rat = sam_spawn_monster(x, y, "rat")
				if rat and not sam_make_follower(e.player, rat) then
					sam_remove_entity(rat)
				elseif rat then
					summonedRats[#summonedRats + 1] = rat
				end
			end
			return false
		end
	elseif e.name == "game.on_game_start" and e.player == 0 then
		state = {}
		later(50, run)
	end
end
