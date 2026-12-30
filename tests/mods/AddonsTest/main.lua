-- AddonsTest: three additions, each with checks that fail without it.
--
--   tools/run_mod_test.sh AddonsTest,AddonsTestJS --race addonstest:pinned --timeout 300
--
-- 1. INNATE SPELLS ON THE HOTBAR. The race lists a custom spell, a vanilla spell and another custom
--    spell as starting_spells. initClass put them on the bar, and then assignHotbarSlots wiped the bar
--    and refilled it from a file that can name neither a custom race nor a custom spell, so they were
--    in the spell list and never on the bar. Read through sam_get_hotbar a moment after the game starts:
--    each must be on the bar exactly once, and the class's own items must still be there (placement
--    never takes a slot something else holds). sam_get_hotbar is read through JavaScript too and must
--    agree to the character.
-- 2. UNBREAKABLE. Two helmets differ only by the trait. Worn by a paralysed goblin and hit with
--    sam_break_armor eight times, the control piece wears out and the trait piece never does.
--    sam_break_armor goes through degradeArmor, the gate every armour, shield and spellbook wear asks.
-- 3. A WEAPON'S on_hit_effect. A goblin wielding each blade hunts the player; the player is the victim.
--    blade_always lands the effect; blade_never (chance 0), blade_typo (a name that matches nothing)
--    and blade_plain (no field) land nothing, and for those the goblin must demonstrably HIT, or "no
--    effect" proves nothing. blade_short lands it with ITS duration; hitting someone who already has the
--    effect for longer never shortens it.
--
-- A goblin can wander or miss, so each blade is tried at up to six spots with a fresh goblin.

local pass, fail = 0, 0

local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local PLAGUE = "addonstest:plague"
local state = {}
local timerCount = 0
local jsAnswer = {}

local function later(ticks, fn)
	local run = state
	timerCount = timerCount + 1
	sam_set_timer("addonstest_" .. timerCount, ticks, function() if state == run then fn() end end)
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

local function finish()
	sam_log(string.format("ADDONS RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

-- ------------------------------------------------------------------ 1. the hotbar
local function barString(bar)
	local s = ""
	for _, b in ipairs(bar) do s = s .. b.slot .. ":" .. b.kind .. ":" .. b.name .. ":" .. b.type .. ";" end
	return s
end

local function hotbarChecks(next)
	-- guarded so the same test can be run against a build that lacks the function and fail there, not crash
	local bar = (type(sam_get_hotbar) == "function") and sam_get_hotbar(0) or nil
	check("sam_get_hotbar reads the player's bar", type(bar) == "table", type(bar))
	bar = bar or {}
	local count, slots, items = {}, {}, 0
	for _, b in ipairs(bar) do
		count[b.name] = (count[b.name] or 0) + 1
		slots[b.slot] = (slots[b.slot] or 0) + 1
		if b.kind == "item" then items = items + 1 end
	end
	local function once(name, label)
		check("the innate spell " .. label .. " is on the hotbar exactly once", count[name] == 1, tostring(count[name]))
	end
	once("addonstest:ember", "addonstest:ember (a custom spell)")
	once("spell_light", "SPELL_LIGHT (a vanilla spell in a custom race)")
	once("addonstest:spark", "addonstest:spark (a custom spell)")
	local dupSlot = false
	for _, n in pairs(slots) do if n > 1 then dupSlot = true end end
	check("no two entries share a slot", dupSlot == false, barString(bar))
	check("the class's own items are still on the bar", items >= 1, items .. " item(s)")
	local kinds_ok = true
	for _, b in ipairs(bar) do
		if b.name == "addonstest:ember" and b.kind ~= "spell" then kinds_ok = false end
	end
	check("a spell on the bar reports kind spell", kinds_ok, "")

	-- the same bar, read through JavaScript
	jsAnswer.hotbar = nil
	sam_fire_hook("addonstest:ask_js_hotbar", {})
	local js = jsAnswer.hotbar
	check("JavaScript's sam_get_hotbar agrees with Lua's, slot by slot",
		js ~= nil and js.s == barString(bar) and js.n == #bar, js and (js.n .. " vs " .. #bar) or "no answer")
	next()
end

-- ------------------------------------------------------------------ 2. unbreakable
local function unbreakableChecks(next)
	local ub = sam_item_id("addonstest:ub_helm")
	local ctl = sam_item_id("addonstest:ctl_helm")
	check("sam_item_has_trait reads the declared trait", sam_item_has_trait(ub, "UNBREAKABLE") == true
		and sam_item_has_trait(ctl, "UNBREAKABLE") == false, tostring(ub) .. " / " .. tostring(ctl))
	jsAnswer.traits = nil
	sam_fire_hook("addonstest:ask_js_traits", {})
	check("and JavaScript answers the same", jsAnswer.traits ~= nil and jsAnswer.traits.ub == 1 and jsAnswer.traits.ctl == 0,
		jsAnswer.traits and (jsAnswer.traits.ub .. "/" .. jsAnswer.traits.ctl) or "no answer")

	local me = sam_get_player_uid(0)
	local px, py = sam_get_position(me)
	local spots = tilesAround(px, py, 3, 7, 4)
	if #spots < 2 then check("there is room for two goblins", false, #spots); next(); return end
	local gu = sam_spawn_monster(spots[1].x, spots[1].y, "goblin")
	local gc = sam_spawn_monster(spots[2].x, spots[2].y, "goblin")
	if not (gu and gc) then check("two goblins spawned", false, tostring(gu) .. "," .. tostring(gc)); next(); return end
	sam_apply_monster_effect(gu, "PARALYZED", 3000)
	sam_apply_monster_effect(gc, "PARALYZED", 3000)
	check("both helmets were put on", sam_monster_equip(gu, "helmet", "addonstest:ub_helm", 0, 4) == true
		and sam_monster_equip(gc, "helmet", "addonstest:ctl_helm", 0, 4) == true, "")
	local ubWorn, ctlWorn, rounds = 0, 0, 8
	local function round(i)
		if i > rounds then
			check("the control helmet wears out under sam_break_armor", ctlWorn >= 1, ctlWorn .. " of " .. rounds .. " calls degraded it")
			check("the unbreakable helmet never does", ubWorn == 0, ubWorn .. " of " .. rounds .. " calls degraded it")
			-- sam_monster_unequip is true only when the slot still holds something
			check("the unbreakable helmet is still worn", sam_monster_unequip(gu, "helmet") == true, "")
			check("the control helmet is gone (broken and freed)", sam_monster_unequip(gc, "helmet") == false, "")
			sam_remove_entity(gu)
			sam_remove_entity(gc)
			next()
			return
		end
		if sam_break_armor(gu, "helmet") == true then ubWorn = ubWorn + 1 end
		if sam_break_armor(gc, "helmet") == true then ctlWorn = ctlWorn + 1 end
		later(15, function() round(i + 1) end)
	end
	round(1)
end

-- ------------------------------------------------------------------ 3. a weapon's on_hit_effect
local function playerPlague()
	local list = sam_get_effects(0)
	if type(list) ~= "table" then return false, nil end
	for _, ef in ipairs(list) do
		if ef.name == PLAGUE then return true, ef.ticks end
	end
	return false, nil
end

-- A goblin with `blade` hunts the player from each spot in turn until one lands a hit.
-- preApply: give the player the effect first, for this many ticks.
local function tryBlade(blade, preApply, onDone)
	local me = sam_get_player_uid(0)
	local px, py = sam_get_position(me)
	local spots = tilesAround(px, py, 3, 6, 6)
	local res = { hit = false, plague = false, ticks = nil, tried = 0 }
	local i = 0
	local function nextSpot()
		i = i + 1
		if res.hit or i > #spots then onDone(res); return end
		sam_clear_effects(0)
		sam_heal(me, 9999)
		if preApply then sam_apply_effect(0, PLAGUE, preApply) end
		local g = sam_spawn_monster(spots[i].x, spots[i].y, "goblin")
		if not g then nextSpot(); return end
		res.tried = res.tried + 1
		sam_monster_equip(g, "weapon", blade)
		local hp0 = sam_get_hp(me)
		local waited = 0
		local function poll()
			waited = waited + 25
			local hp = sam_get_hp(me)
			local has, ticks = playerPlague()
			if hp and hp < hp0 then res.hit = true end
			if has then res.plague = true; res.ticks = ticks end
			if res.hit and waited >= 50 and (waited >= 75 or has) then
				sam_remove_entity(g)
				nextSpot()
			elseif waited >= 250 then
				sam_remove_entity(g)
				nextSpot()
			else
				later(25, poll)
			end
		end
		later(25, poll)
	end
	nextSpot()
end

local function onHitChecks(next)
	tryBlade("addonstest:blade_always", nil, function(a)
		check("blade_always: the goblin hit the player", a.hit, a.tried .. " goblin(s)")
		check("blade_always: and the player has the weapon's effect", a.plague, tostring(a.ticks))
		tryBlade("addonstest:blade_never", nil, function(n)
			check("blade_never (on_hit_chance 0): the goblin hit the player", n.hit, n.tried .. " goblin(s)")
			check("blade_never: and the effect never landed", n.plague == false, tostring(n.plague))
			tryBlade("addonstest:blade_typo", nil, function(t)
				check("blade_typo (an effect name that matches nothing): the goblin hit the player", t.hit, t.tried .. " goblin(s)")
				check("blade_typo: and nothing was applied", t.plague == false, tostring(t.plague))
				tryBlade("addonstest:blade_plain", nil, function(p)
					check("blade_plain (no on_hit_effect): the goblin hit the player", p.hit, p.tried .. " goblin(s)")
					check("blade_plain: and nothing was applied", p.plague == false, tostring(p.plague))
					tryBlade("addonstest:blade_short", nil, function(s)
						check("blade_short (on_hit_duration 100): the effect landed", s.plague, tostring(s.ticks))
						check("blade_short: with ITS duration, not the effect's 500",
							s.ticks ~= nil and s.ticks > 0 and s.ticks <= 100, tostring(s.ticks))
						tryBlade("addonstest:blade_short", 500, function(l)
							check("blade_short on a player who already has the effect for 500: it hit", l.hit, l.tried .. " goblin(s)")
							check("a short hit never shortens a longer effect (kept above 100 ticks)",
								l.ticks ~= nil and l.ticks > 100, tostring(l.ticks))
							sam_clear_effects(0)
							next()
						end)
					end)
				end)
			end)
		end)
	end)
end

local function run()
	local me = sam_get_player_uid(0)
	if not me then check("a player body exists", false, "nil"); finish(); return end
	hotbarChecks(function()
		unbreakableChecks(function()
			onHitChecks(finish)
		end)
	end)
end

function on_event(e)
	if e.name == "addonstest:js_answer_hotbar" then
		jsAnswer.hotbar = { n = e.n, s = e.s }
	elseif e.name == "addonstest:js_answer_traits" then
		jsAnswer.traits = { ub = e.ub, ctl = e.ctl }
	elseif e.name == "game.on_game_start" and e.player == 0 then
		state = {}
		-- long enough for the new-game hotbar rebuild to be long over
		later(100, run)
	end
end
