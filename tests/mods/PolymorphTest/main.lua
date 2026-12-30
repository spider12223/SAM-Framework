-- PolymorphTest: a spell's on_hit_effect EFF_POLYMORPH, and "damage_max": 0 (both 3.15.0).
--
--   bash tools/run_mod_test.sh PolymorphTest
--
-- Each spell is fired with sam_cast_spell_at at a fresh paralysed goblin, at up to eight spots (a bolt
-- can hit a wall).
--   1. numb (force, damage_max 0, EFF_SLOW): the bolt hits, so the goblin is slowed, and takes no
--      health. Before, a written 0 was read as left out and the force bolt did its own damage.
--   2. sting (force, damage_max 3, EFF_SLOW), the control: it hits and takes health. Without it, a
--      health reading that never moves would pass the first check.
--   3. morph (force, damage_max 0, EFF_POLYMORPH): the goblin is gone and a monster that is not a
--      goblin stands where it was. Before, the goblin stayed a goblin with the polymorph icon.
--   4. the same from a script: sam_apply_monster_effect(uid, "POLYMORPH", ticks).

local MORPH = "polymorphtest:morph"
local NUMB  = "polymorphtest:numb"
local STING = "polymorphtest:sting"

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local function finish()
	sam_log(string.format("POLYMORPH RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local timerCount = 0
local function later(ticks, fn)
	timerCount = timerCount + 1
	sam_set_timer("polymorphtest_" .. timerCount, ticks, fn)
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

-- Fire `spell` at a fresh paralysed goblin on each spot until `stop(result)` says enough.
local function trySpell(spots, spell, stop, onDone)
	local r = { casts = 0, spots = 0, slowed = false, slowedHpDrop = nil, gone = false, newKind = nil, oldKind = nil }
	local i = 0
	local function nextSpot()
		i = i + 1
		if stop(r) or i > #spots then onDone(r); return end
		local s = spots[i]
		local g = sam_spawn_monster(s.x, s.y, "goblin")
		if not g then nextSpot(); return end
		sam_apply_monster_effect(g, "PARALYZED", 3000)
		local hp0 = sam_get_monster_stat(g, "HP")
		r.spots = r.spots + 1
		if sam_cast_spell_at(0, g, spell) then r.casts = r.casts + 1 end
		later(75, function()
			if sam_get_monster_type(g) == nil then
				r.gone = true
				for _, u in ipairs(sam_find_entities(s.x, s.y, 2, "monster") or {}) do
					if u ~= g and sam_get_monster_type(u) then r.newKind = sam_get_monster_type(u); sam_remove_entity(u); break end
				end
			else
				r.oldKind = sam_get_monster_type(g)
				if sam_monster_has_effect(g, "SLOW") then
					r.slowed = true
					r.slowedHpDrop = sam_get_monster_stat(g, "HP") < hp0
				end
				sam_remove_entity(g)
			end
			nextSpot()
		end)
	end
	nextSpot()
end

local function run()
	local me = sam_get_player_uid(0)
	if not me then check("a player body exists", false, "nil"); finish(); return end
	local px, py = sam_get_position(me)
	local spots = tilesAround(px, py, 3, 7, 8)
	check("there is room to place targets", #spots >= 2, #spots .. " spots")
	if #spots == 0 then finish(); return end

	trySpell(spots, NUMB, function(r) return r.slowed end, function(rn)
		check("numb: the damage-0 bolt hits (the goblin is slowed)", rn.slowed, rn.casts .. " casts, " .. rn.spots .. " spots")
		check("numb: and takes no health", rn.slowed and rn.slowedHpDrop == false, tostring(rn.slowedHpDrop))

		trySpell(spots, STING, function(r) return r.slowed end, function(rs)
			check("sting (control): the damage-3 bolt hits and takes health", rs.slowed and rs.slowedHpDrop == true,
				"slowed " .. tostring(rs.slowed) .. ", hp drop " .. tostring(rs.slowedHpDrop))

			trySpell(spots, MORPH, function(r) return r.gone end, function(rm)
				check("morph: the goblin it hits is gone", rm.gone, rm.casts .. " casts, " .. rm.spots .. " spots, last kept " .. tostring(rm.oldKind))
				check("morph: and a monster that is not a goblin stands in its place", rm.newKind ~= nil and rm.newKind ~= "goblin", tostring(rm.newKind))
				local s = spots[1]
				local g = sam_spawn_monster(s.x, s.y, "goblin")
				check("sam_apply_monster_effect takes POLYMORPH", sam_apply_monster_effect(g, "POLYMORPH", 100) == true, tostring(g))
				later(10, function()
					local kind
					for _, u in ipairs(sam_find_entities(s.x, s.y, 1, "monster") or {}) do kind = sam_get_monster_type(u) or kind end
					check("...the goblin is gone", sam_get_monster_type(g) == nil, tostring(sam_get_monster_type(g)))
					check("...and something else stands there", kind ~= nil and kind ~= "goblin", tostring(kind))
					finish()
				end)
			end)
		end)
	end)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then later(75, run) end
end
