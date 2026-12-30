-- Batch2Test: proves the 30 inventory and item functions added in the 2.6 batch 2 work,
-- and that the twenty defects two audits found are actually gone.
--
-- WHY THESE CHECKS AND NOT SIMPLER ONES.
-- A check like "returns a number" passes just as happily on a number that is wrong, which
-- is how the last few self-verifying test mods passed on broken code. Every check below is
-- a RELATIONSHIP that a wrong answer breaks:
--
--   cross-check   the same fact read a second way (is_shield vs get_item_slot)
--   round-trip    write it, read it back (set_item_status -> get_item.status)
--   identity      a law that cannot be false (a stack of three is worth three times one)
--   boundary      what a real mod passes by accident (-3, cap + 1, a missing argument)
--   timing        two moments, because "destroyed later" cannot be seen in one
--
-- Checks marked REGRESSION correspond to a specific defect an audit found. Each one FAILS
-- against the code as it was written, which is the only way to know the fix is real.
--
-- Nothing here touches an item the player already owned, except to read it. Everything it
-- writes to, it granted itself.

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

local first = {}

--------------------------------------------------------------------------------
-- Helpers. Nothing is hardcoded to an item name: the catalogue is read at runtime and
-- granted back, so this also cross-checks sam_list_items against sam_grant_item.

local catalogue = nil

local function loadCatalogue()
	if catalogue then return catalogue end
	catalogue = {}
	local all = sam_list_items()
	if type(all) == "table" then
		for _, e in ipairs(all) do
			if type(e) == "table" and e.name and not e.custom then catalogue[#catalogue + 1] = e end
		end
	end
	return catalogue
end

-- First vanilla item matching a predicate.
local function findItem(pred)
	for _, e in ipairs(loadCatalogue()) do
		if pred(e) then return e end
	end
	return nil
end

local function inventoryUids(player)
	local seen = {}
	local inv = sam_get_inventory(player)
	if type(inv) == "table" then
		for _, e in ipairs(inv) do seen[e.uid] = true end
	end
	return seen
end

-- Grant an item and return the uid of whatever appeared. nil if nothing did, which happens
-- when the name did not resolve or the bag is full.
local function grantAndFind(player, name)
	local before = inventoryUids(player)
	if not sam_grant_item(player, name) then return nil end
	local inv = sam_get_inventory(player)
	if type(inv) ~= "table" then return nil end
	for _, e in ipairs(inv) do
		if not before[e.uid] then return e.uid end
	end
	return nil
end

local function itemField(uid, field)
	local t = sam_get_item(uid)
	if type(t) ~= "table" then return nil end
	return t[field]
end

--------------------------------------------------------------------------------
local function phase1(player)
	pass, fail, skip = 0, 0, 0
	failures = {}
	sam_log("======== batch 2 checks: pass 1 of 2 ========")
	first.player = player

	local puid = sam_get_player_uid(player)
	if not puid then
		sam_log("FAIL  no player uid; the rest of this test cannot run")
		return
	end
	first.puid = puid

	------------------------------------------------------------ the probe items
	local cat = loadCatalogue()
	check("list_items returned a catalogue", #cat > 20, #cat .. " vanilla entries")
	if #cat == 0 then return end

	local eDagger = findItem(function(e) return e.category == "WEAPON" and e.name:find("DAGGER") end)
		or findItem(function(e) return e.category == "WEAPON" end)
	local eBow = findItem(function(e) return e.category == "WEAPON" and (e.name:find("BOW") or e.name:find("SLING")) end)
	local eShield = findItem(function(e) return e.category == "ARMOR" and e.name:find("SHIELD") end)
	local eFood = findItem(function(e) return e.category == "FOOD" end)
	local eBook = findItem(function(e) return e.category == "SPELLBOOK" end)
	local ePotion = findItem(function(e) return e.category == "POTION" end)
	-- Item TYPE 14 by number, not by name. This is the exact value the old appearance guard
	-- listed by mistake (it wrote TOME_SPELL, which is a CATEGORY whose value is 14, into a
	-- switch over item TYPES), so type 14 is the one item that must still be writable.
	local eType14 = findItem(function(e) return e.type == 14 end)

	local dagger = eDagger and grantAndFind(player, eDagger.name) or nil
	local dagger2 = eDagger and grantAndFind(player, eDagger.name) or nil
	local bow = eBow and grantAndFind(player, eBow.name) or nil
	local shield = eShield and grantAndFind(player, eShield.name) or nil
	local food = eFood and grantAndFind(player, eFood.name) or nil
	local book = eBook and grantAndFind(player, eBook.name) or nil
	local potion = ePotion and grantAndFind(player, ePotion.name) or nil
	local t14 = eType14 and grantAndFind(player, eType14.name) or nil

	check("grant_item created an item whose uid sam_get_item can read",
		dagger ~= nil and type(sam_get_item(dagger)) == "table", tostring(dagger))
	if not dagger then
		sam_log("FAIL  could not grant a weapon; most of this test cannot run")
		return
	end
	-- Cross-check: the type sam_list_items advertised is the type that actually got made.
	check("the granted item's type matches the catalogue entry",
		itemField(dagger, "type") == eDagger.type,
		tostring(itemField(dagger, "type")) .. " vs " .. tostring(eDagger.type))

	------------------------------------------------------------ reads
	local nm = sam_get_item_name(dagger)
	check("item_name is a non-empty string", type(nm) == "string" and #nm > 0, nm)
	-- The breadcrumb the parity check in pass 2 compares against the JavaScript half's.
	sam_set_player_data(player, "batch2_lua_name", nm)

	check("item_value is a positive number", (sam_get_item_value(dagger) or 0) > 0, sam_get_item_value(dagger))
	check("item_weight is a positive number", (sam_get_item_weight(dagger) or 0) > 0, sam_get_item_weight(dagger))

	-- The wielder argument is documented as NOT adding the character's skill or strength.
	-- If it ever did, these two would differ, and the documentation would be wrong.
	check("item_attack with and without a wielder agree for an ordinary character",
		sam_get_item_attack(dagger) == sam_get_item_attack(dagger, player),
		tostring(sam_get_item_attack(dagger)) .. " vs " .. tostring(sam_get_item_attack(dagger, player)))
	if shield then
		check("item_ac with and without a wearer agree for an ordinary character",
			sam_get_item_ac(shield) == sam_get_item_ac(shield, player),
			tostring(sam_get_item_ac(shield)) .. " vs " .. tostring(sam_get_item_ac(shield, player)))
	end

	check("item_name of a dead uid is nil", sam_get_item_name(999999) == nil, tostring(sam_get_item_name(999999)))
	check("get_item of a dead uid is nil", sam_get_item(999999) == nil, tostring(sam_get_item(999999)))

	------------------------------------------------------------ value counts the stack
	-- REGRESSION (audit 2, finding 20). getGoldValue is per unit and never looks at count,
	-- so this used to report a stack of three as the price of one.
	if food then
		-- The cap first, because the stack test below writes a 3 and an item that stacks to
		-- two would fail on the write rather than on the thing being measured.
		local cap = sam_get_max_stack(player, food)
		check("max_stack is a positive number", type(cap) == "number" and cap > 0, cap)
		if type(cap) == "number" and cap >= 3 then
			sam_set_item_count(food, 1)
			local v1 = sam_get_item_value(food)
			local w1 = sam_get_item_weight(food)
			sam_set_item_count(food, 3)
			local v3 = sam_get_item_value(food)
			local w3 = sam_get_item_weight(food)
			check("REGRESSION item_value counts the whole stack (3x one is 3x the price)",
				type(v1) == "number" and type(v3) == "number" and v3 == v1 * 3,
				tostring(v1) .. " -> " .. tostring(v3))
			check("item_weight counts the whole stack too",
				type(w1) == "number" and type(w3) == "number" and w3 == w1 * 3,
				tostring(w1) .. " -> " .. tostring(w3))
		else
			note("this food stacks to fewer than three; the per-stack value check was skipped")
		end
		local heldNow = itemField(food, "count")
		check("REGRESSION a count above the cap is refused, not wrapped",
			sam_set_item_count(food, cap + 1) == false, tostring(cap + 1))
		check("...and the refused write left the count alone", itemField(food, "count") == heldNow,
			tostring(itemField(food, "count")))

		check("REGRESSION can_items_stack of an item with itself is false",
			sam_can_items_stack(player, food, food) == false, "same uid twice")
		check("a weapon does not stack with a food", sam_can_items_stack(player, dagger, food) == false, "")
		if dagger2 then
			check("two identical weapons do not stack (weapons never do)",
				sam_can_items_stack(player, dagger, dagger2) == false, "")
		end
		note("no TRUE case for can_items_stack: anything stackable merges the moment it is granted,"
			.. " so a script cannot hold two unmerged halves of one stack")

		check("food_satiation of a food type is positive",
			(sam_get_food_satiation(itemField(food, "type")) or 0) > 0,
			sam_get_food_satiation(itemField(food, "type")))
		check("food_satiation of a weapon type is zero",
			(sam_get_food_satiation(itemField(dagger, "type")) or -1) == 0,
			sam_get_food_satiation(itemField(dagger, "type")))
	else
		note("no vanilla FOOD in the catalogue; stack, value and satiation checks skipped")
	end

	------------------------------------------------------------ status
	-- REGRESSION (audit 2, finding 10). A negative used to be clamped up to BROKEN here and
	-- refused in JavaScript, so the same script reported two different outcomes.
	local st0 = itemField(dagger, "status")
	check("REGRESSION set_item_status(-3) is refused, not clamped to BROKEN",
		sam_set_item_status(dagger, -3) == false, "-3")
	check("set_item_status(99) is refused too", sam_set_item_status(dagger, 99) == false, "99")
	check("...and neither refusal changed the status", itemField(dagger, "status") == st0, tostring(st0))
	check("set_item_status(2) round-trips",
		sam_set_item_status(dagger, 2) == true and itemField(dagger, "status") == 2,
		tostring(itemField(dagger, "status")))
	check("set_item_status by name round-trips",
		sam_set_item_status(dagger, "EXCELLENT") == true and itemField(dagger, "status") == 4,
		tostring(itemField(dagger, "status")))
	-- PARITY: a string is a NAME in both runtimes, so the string "2" is not a status.
	check("REGRESSION the string \"2\" is read as a name and refused, matching JavaScript",
		sam_set_item_status(dagger, "2") == false, "\"2\"")
	check("an unknown status name is refused", sam_set_item_status(dagger, "SHINY") == false, "SHINY")

	------------------------------------------------------------ beatitude
	check("set_item_beatitude round-trips",
		sam_set_item_beatitude(dagger, 5) == true and itemField(dagger, "beatitude") == 5,
		tostring(itemField(dagger, "beatitude")))
	check("beatitude clamps to the documented 100, not to 10",
		sam_set_item_beatitude(dagger, 500) == true and itemField(dagger, "beatitude") == 100,
		tostring(itemField(dagger, "beatitude")))
	check("a negative beatitude round-trips (that is a curse, not an error)",
		sam_set_item_beatitude(dagger, -2) == true and itemField(dagger, "beatitude") == -2,
		tostring(itemField(dagger, "beatitude")))
	sam_set_item_beatitude(dagger, 0)

	------------------------------------------------------------ appearance
	-- REGRESSION (audit 2, findings 8 and B1). The guard used TOME_SPELL, which is a
	-- CATEGORY whose value is 14, in a switch over item TYPES. So it protected item type 14
	-- (a sword) and left every real tome and spellbook wide open: exactly backwards.
	if t14 then
		check("REGRESSION appearance on item TYPE 14 is allowed (it is a weapon, not a tome)",
			sam_set_item_appearance(t14, 1) == true, "type 14")
		check("...and it round-trips", itemField(t14, "appearance") == 1, tostring(itemField(t14, "appearance")))
	else
		note("item type 14 is not in the catalogue; the exact steel-sword regression was not checked")
	end
	check("appearance on a plain weapon is allowed", sam_set_item_appearance(dagger, 2) == true, "")
	check("...and it round-trips", itemField(dagger, "appearance") == 2, tostring(itemField(dagger, "appearance")))
	check("a negative appearance is refused", sam_set_item_appearance(dagger, -1) == false, "-1")

	if book then
		local spellBefore = sam_get_tome_spell(book)
		-- REGRESSION (audit 2, finding 15). getTomeSpellID matches only the three TOME_
		-- types and answered SPELL_NONE for every SPELLBOOK, so this used to return 0.
		check("REGRESSION get_tome_spell on a SPELLBOOK returns a real spell, not 0",
			type(spellBefore) == "number" and spellBefore > 0, tostring(spellBefore))
		-- A SPELLBOOK's spell comes from its TYPE (getSpellIDFromSpellbook(item.type)), so its
		-- appearance is decoration and writing it is correct. The guard exists for TOMEs, whose
		-- appearance picks the spell. Both halves asserted here so the distinction is locked in.
		check("appearance on a SPELLBOOK is allowed (its spell is in the type, not the appearance)",
			sam_set_item_appearance(book, 3) == true, "")
		check("...and the book still teaches the same spell", sam_get_tome_spell(book) == spellBefore,
			tostring(sam_get_tome_spell(book)))
		local eTome = findItem(function(e) return e.category == "TOME_SPELL" end)
		local tome = eTome and grantAndFind(player, eTome.name) or nil
		if tome then
			check("REGRESSION appearance on a TOME is REFUSED (a tome's appearance IS its spell)",
				sam_set_item_appearance(tome, 3) == false, eTome.name)
		else
			note("no TOME_SPELL item in the catalogue; the tome appearance guard was not checked")
		end
	else
		note("no vanilla SPELLBOOK in the catalogue; the tome checks were skipped")
	end
	check("get_tome_spell on a weapon is nil", sam_get_tome_spell(dagger) == nil,
		tostring(sam_get_tome_spell(dagger)))

	------------------------------------------------------------ owner
	-- REGRESSION (audit 2, finding 23). This used to push 0 for an unowned item, which is
	-- truthy in Lua and falsy in JavaScript, so `if owner then` took opposite branches.
	-- NOTE: a granted item is NOT unowned -- grant hands it to a player and the engine records
	-- that player -- so the nil case is proven by CLEARING the owner below, not by reading a
	-- fresh item. An earlier version of this test asserted the wrong premise and failed on
	-- correct behaviour.
	check("item_owner of a granted item is a number (its new owner)",
		type(sam_get_item_owner(dagger)) == "number", tostring(sam_get_item_owner(dagger)))
	check("set_item_owner round-trips",
		sam_set_item_owner(dagger, puid) == true and sam_get_item_owner(dagger) == puid,
		tostring(sam_get_item_owner(dagger)))
	sam_set_item_owner(dagger, 0)
	check("...and clearing it goes back to nil", sam_get_item_owner(dagger) == nil,
		tostring(sam_get_item_owner(dagger)))

	------------------------------------------------------------ droppable
	-- REGRESSION (audit 2, finding 8b). A forgotten flag used to read as false, silently
	-- pinning the item in place for the rest of the game.
	check("REGRESSION set_item_droppable with the flag left out is refused",
		sam_set_item_droppable(dagger) == false, "no second argument")
	check("set_item_droppable(false) round-trips",
		sam_set_item_droppable(dagger, false) == true and itemField(dagger, "droppable") == false,
		tostring(itemField(dagger, "droppable")))
	check("set_item_droppable(true) round-trips",
		sam_set_item_droppable(dagger, true) == true and itemField(dagger, "droppable") == true,
		tostring(itemField(dagger, "droppable")))

	------------------------------------------------------------ classification
	-- Cross-check: two functions that must agree about the same item, computed from
	-- different fields. is_shield reads the engine's own test; get_item_slot reads the
	-- item table's slot. A disagreement means one of them is guessing.
	local function slotOf(uid) return sam_get_item_slot(itemField(uid, "type")) end
	check("is_shield agrees with get_item_slot on a weapon",
		sam_is_shield(dagger) == (slotOf(dagger) == "SHIELD"), slotOf(dagger))
	if shield then
		check("is_shield agrees with get_item_slot on a shield",
			sam_is_shield(shield) == true and slotOf(shield) == "SHIELD", slotOf(shield))
	end
	check("get_item_slot of a weapon says WEAPON", slotOf(dagger) == "WEAPON", slotOf(dagger))
	if food then
		check("get_item_slot of a food says NONE", slotOf(food) == "NONE", slotOf(food))
	end

	check("a dagger is a melee weapon and not a ranged one",
		sam_is_melee_weapon(dagger) == true and sam_is_ranged_weapon(dagger) == false,
		tostring(sam_is_melee_weapon(dagger)) .. "/" .. tostring(sam_is_ranged_weapon(dagger)))
	if bow then
		check("a bow is a ranged weapon and not a melee one",
			sam_is_ranged_weapon(bow) == true and sam_is_melee_weapon(bow) == false,
			tostring(sam_is_ranged_weapon(bow)) .. "/" .. tostring(sam_is_melee_weapon(bow)))
	else
		note("no BOW or SLING in the catalogue; the ranged check was skipped")
	end
	if food then
		check("a food is neither a melee nor a ranged weapon",
			sam_is_melee_weapon(food) == false and sam_is_ranged_weapon(food) == false, "")
	end

	check("item_has_trait rejects an unknown trait name",
		sam_item_has_trait(itemField(dagger, "type"), "SPARKLY") == false, "SPARKLY")
	check("a weapon has no QUIVER trait",
		sam_item_has_trait(itemField(dagger, "type"), "QUIVER") == false, "")

	if potion then
		check("is_potion_bad answers a boolean for a potion",
			type(sam_is_potion_bad(potion)) == "boolean", tostring(sam_is_potion_bad(potion)))
	end
	check("is_potion_bad on a weapon is false", sam_is_potion_bad(dagger) == false, "")

	------------------------------------------------------------ better weapon / armour
	-- REGRESSION (audit 2, findings 19 and 18). Both engine comparisons short-circuit to
	-- TRUE when there is nothing to compare against, with no test that the new item is even
	-- the right kind of thing, so a loot filter written the documented way picked up bread.
	check("is_better_weapon of a weapon on its own is true", sam_is_better_weapon(dagger) == true, "")
	if food then
		check("REGRESSION is_better_weapon of a FOOD on its own is false",
			sam_is_better_weapon(food) == false, "")
	end
	if shield then
		check("is_better_armor of a shield on its own is true", sam_is_better_armor(shield) == true, "")
	end
	if food then
		check("REGRESSION is_better_armor of a FOOD on its own is false",
			sam_is_better_armor(food) == false, "")
	end
	check("REGRESSION is_better_armor of a WEAPON on its own is false",
		sam_is_better_armor(dagger) == false, "")

	------------------------------------------------------------ equipped, by pointer
	-- REGRESSION (audit 2, the equipped-twin defect). The engine's own itemIsEquipped
	-- compares by VALUE, so a loose spare of something you are wearing reports as worn.
	-- sam_is_item_equipped compares pointers, and this is the only way to see the
	-- difference: sam_get_inventory's own `equipped` flag still uses the value test, so the
	-- two are expected to DISAGREE about the twin.
	check("the freshly granted weapon is not equipped", sam_is_item_equipped(player, dagger) == false,
		tostring(sam_is_item_equipped(player, dagger)))

	local wornUid, twinUid = nil, nil
	local inv = sam_get_inventory(player)
	if type(inv) == "table" then
		for _, e in ipairs(inv) do
			if sam_is_item_equipped(player, e.uid) then wornUid = e.uid; break end
		end
	end
	if wornUid then
		-- Build a twin of it: same type, same condition, same blessing, same identified
		-- state. That is precisely what itemCompare looks at, so the engine cannot tell
		-- them apart, which is the situation that used to corrupt the save.
		local wornType = itemField(wornUid, "type")
		local entry = findItem(function(e) return e.type == wornType end)
		twinUid = entry and grantAndFind(player, entry.name) or nil
		if twinUid then
			sam_set_item_status(twinUid, itemField(wornUid, "status"))
			sam_set_item_beatitude(twinUid, itemField(wornUid, "beatitude"))
			check("REGRESSION a loose twin of the worn item is NOT reported as equipped",
				sam_is_item_equipped(player, twinUid) == false, tostring(twinUid))
			-- Cross-check that the twin really is indistinguishable to the engine, so the
			-- check above was not passing for the trivial reason that they differ.
			check("...and the twin really is identical to the engine (same type/status/beatitude)",
				itemField(twinUid, "type") == itemField(wornUid, "type")
				and itemField(twinUid, "status") == itemField(wornUid, "status")
				and itemField(twinUid, "beatitude") == itemField(wornUid, "beatitude"),
				tostring(itemField(twinUid, "type")))
		else
			note("could not grant a twin of the worn item; the twin checks were skipped")
		end
	else
		note("the character is wearing nothing this test can pair with; the twin checks were skipped")
	end

	-- REGRESSION. Item::canUnequip IDENTIFIES the item as a side effect, so a mod polling
	-- this every tick would identify the player's whole bag. The binding answers from the
	-- fields instead, and this proves it stayed quiet.
	local probe = potion or dagger
	local wasIdentified = itemField(probe, "identified")
	sam_can_unequip(player, probe)
	sam_can_unequip(player, probe)
	sam_can_unequip(player, probe)
	check("REGRESSION can_unequip does not identify the item it is asked about",
		itemField(probe, "identified") == wasIdentified, tostring(wasIdentified))
	check("can_unequip answers a boolean", type(sam_can_unequip(player, dagger)) == "boolean",
		tostring(sam_can_unequip(player, dagger)))

	check("inventory_has_space answers a boolean",
		type(sam_inventory_has_space(player)) == "boolean", tostring(sam_inventory_has_space(player)))

	------------------------------------------------------------ monster_can_wield
	-- Two locals, not a nested call: Lua adjusts a multi-value expression to ONE value
	-- unless it is the last argument, so passing sam_get_position(puid) inline would have
	-- asked about the tile (x, 30) instead of (x, y).
	local mx, my = sam_get_position(puid)
	local nearby = sam_find_entities(mx, my, 30, "monster")
	if type(nearby) == "table" and #nearby > 0 then
		local m = nearby[1]
		local r = sam_monster_can_wield(m, itemField(dagger, "type"))
		check("monster_can_wield answers a boolean for a real monster", type(r) == "boolean", tostring(r))
		check("monster_can_wield of an impossible item type is false",
			sam_monster_can_wield(m, 99999) == false, "type 99999")
	else
		note("no monster within 30 tiles; monster_can_wield was not checked")
	end

	------------------------------------------------------------ THE DESTROY PAIR
	-- REGRESSION (audit 2, the use-after-free). A count of zero destroys the item, and it
	-- used to be freed on the spot: the engine frame that dispatched the event was still
	-- holding that pointer. It is queued now and drained on the next frame, so the item
	-- must STILL be readable right here and GONE by pass two.
	--
	-- This pair is what makes the check falsifiable. An inline free passes the second half
	-- and fails this one; a destroy that never happens passes this one and fails the second.
	local doomed = dagger2 or bow or food
	if doomed then
		check("set_item_count(0) is accepted", sam_set_item_count(doomed, 0) == true, tostring(doomed))
		check("REGRESSION the destroy is DEFERRED: the item is still readable this frame",
			sam_get_item(doomed) ~= nil, "still alive, as it must be")
		first.doomed = doomed
	else
		note("nothing spare to destroy; the deferred-destroy pair was skipped")
	end

	-- The other destroy door. sam_remove_item used to free inline as well, and used a
	-- value-based equipped test that refused a loose item merely resembling a worn one.
	if twinUid then
		check("REGRESSION remove_item accepts a loose twin of a worn item",
			sam_remove_item(twinUid) == true, tostring(twinUid))
		check("...and that destroy is deferred too", sam_get_item(twinUid) ~= nil, "still alive this frame")
		first.doomedTwin = twinUid
		first.wornUid = wornUid
		first.wornType = itemField(wornUid, "type")
	end

	first.slotsBefore = {}
	for _, s in ipairs({ "WEAPON", "SHIELD", "HELM", "BREASTPLATE", "GLOVES", "BOOTS", "CLOAK", "AMULET", "RING", "MASK" }) do
		first.slotsBefore[s] = sam_get_equipped_item_id(player, s)
	end

	sam_log(string.format("---- pass 1: %d passed, %d failed, %d skipped ----", pass, fail, skip))
	sam_set_timer("batch2_phase2", 100, phase2)   -- 2 seconds at 50 ticks
	sam_log("NOTE  pass 2 runs in 2 seconds and checks that the queued destroys really happened")
end

--------------------------------------------------------------------------------
function phase2()
	sam_log("======== batch 2 checks: pass 2 of 2 ========")
	local player = first.player or 0

	if first.doomed then
		check("REGRESSION the queued destroy actually happened by the next frame",
			sam_get_item(first.doomed) == nil, tostring(sam_get_item(first.doomed)))
	end
	if first.doomedTwin then
		check("REGRESSION remove_item's queued destroy happened too",
			sam_get_item(first.doomedTwin) == nil, tostring(sam_get_item(first.doomedTwin)))
		-- THE defect this whole round was about. consumeItem's cleanup nulls whichever slot
		-- itemSlot matches, and itemSlot matches by value, so destroying the loose twin used
		-- to unequip the worn one and the unequip was saved.
		if first.wornUid then
			check("REGRESSION destroying the twin did NOT unequip the real worn item",
				sam_is_item_equipped(player, first.wornUid) == true,
				tostring(sam_is_item_equipped(player, first.wornUid)))
		end
	end

	-- Nothing anywhere in this test equips or unequips, so every slot must read exactly what
	-- it read before. A single cleared slot here is the corruption.
	if first.slotsBefore then
		local changed = {}
		for _, s in ipairs({ "WEAPON", "SHIELD", "HELM", "BREASTPLATE", "GLOVES", "BOOTS", "CLOAK", "AMULET", "RING", "MASK" }) do
			if sam_get_equipped_item_id(player, s) ~= first.slotsBefore[s] then
				changed[#changed + 1] = s
			end
		end
		check("REGRESSION no equipment slot was disturbed by any of the above",
			#changed == 0, #changed == 0 and "all ten unchanged" or table.concat(changed, ","))
	end

	-- PARITY. The JavaScript half stores what it read; on one machine the two runtimes must
	-- agree exactly. This is the check the name-matching ship gate cannot make.
	local jsName = sam_get_player_data(player, "batch2_js_name")
	if jsName ~= nil then
		check("PARITY js and lua read the same name for the same item",
			jsName == sam_get_player_data(player, "batch2_lua_name"),
			tostring(jsName) .. " vs " .. tostring(sam_get_player_data(player, "batch2_lua_name")))
		check("PARITY js also refused a negative status",
			sam_get_player_data(player, "batch2_js_negstatus") == "refused",
			tostring(sam_get_player_data(player, "batch2_js_negstatus")))
		check("PARITY js also refused a droppable call with no flag",
			sam_get_player_data(player, "batch2_js_nodroparg") == "refused",
			tostring(sam_get_player_data(player, "batch2_js_nodroparg")))
		check("PARITY js refused a count of \"two\" instead of destroying the item",
			sam_get_player_data(player, "batch2_js_strcount") == "refused",
			tostring(sam_get_player_data(player, "batch2_js_strcount")))
		check("PARITY js read null, not 0, for an unowned item's owner",
			sam_get_player_data(player, "batch2_js_owner") == "null",
			tostring(sam_get_player_data(player, "batch2_js_owner")))
	else
		sam_log("NOTE  the JS twin did not run, so parity was not checked")
	end

	sam_log("================================================")
	sam_log(string.format("BATCH 2 RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	if fail > 0 then
		for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	end
	sam_log("================================================")

	-- An unattended run ends here, with the JavaScript half's checks counted in. A half that never
	-- finished counts as a failure.
	sam_set_timer("batch2_end", 60, function()
		local p, f = tostring(sam_get_player_data(player, "batch2_js_result")):match("^(%d+)/(%d+)$")
		check("the JavaScript half finished", p ~= nil, tostring(p) .. " passed, " .. tostring(f) .. " failed")
		sam_test_done(pass + (tonumber(p) or 0), fail + (tonumber(f) or 0))
	end)
end

--------------------------------------------------------------------------------
function on_event(e)
	if e.name == "game.on_level_entered" and e.floor ~= nil then
		phase1(e.player or 0)
	end
end
