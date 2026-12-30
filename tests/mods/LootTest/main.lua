-- LootTest: proves the loot pool bends the way sam_loot says it does, with numbers a script can
-- read back rather than a screenshot of a chest.
--
-- Every check asserts a RELATIONSHIP (before/after, with/without, this uid and not another), so
-- a build where a function exists but does nothing fails here instead of passing. A check that
-- needs something the floor may not have (a chest) is skipped with a note, never faked.
--
-- WHAT A SCRIPT CANNOT MEASURE HERE. The floor's own items and chests are rolled while the level
-- is built, on the loader thread, where no loot event fires: those are governed by the tables,
-- and this file checks the tables through sam_get_loot_pool and sam_roll_loot instead. The
-- fixture event (fountain, sink, boulder, lockpick) needs the player to use something, so it is
-- only counted, never asserted.
--
-- Unattended:  bash tools/run_mod_test.sh LootTest --floor 1
-- (the checks run on game.on_level_entered, which the opening floor never fires)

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

local state = {}
local phase1, phase2spawn, phase2, finish

-- Timers survive the stairs and `state` does not: each timer remembers the run that set it.
local function later(id, ticks, fn)
	local run = state
	sam_set_timer(id, ticks, function() if state == run then fn() end end)
end

-- What the handlers at the bottom record, reset per run.
local gate = {}
local function resetGate()
	gate = {
		force = nil,          -- an item type the pre-roll handler forces on console rolls
		forceMin = nil,       -- or a min_level it writes
		preRolls = 0, preCategory = nil, preContext = nil,
		nestTry = false, nestResult = "untried",
		post = {},            -- world.on_loot_rolled records for console rolls
		keepBooks = false, rerolls = 0, rerollItem = nil,
		shopBefore = {}, shopAfter = {}, monsters = {},
		cancelShop = nil,     -- the shopkeeper uid whose fill the handler cancels
		chestsFilled = 0, fixtures = 0,
	}
end
resetGate()

local function idOf(name)
	local info = sam_get_item_info(name)
	return (info and info.type) or -1
end

local function poolHas(pool, t)
	for _, e in ipairs(pool or {}) do if e.type == t then return true end end
	return false
end

local function poolWeight(pool, t)
	for _, e in ipairs(pool or {}) do if e.type == t then return e.weight end end
	return nil
end

local function rollMany(cat, lo, hi, n, ctx)
	local seen, count, nothing = {}, 0, 0
	for _ = 1, n do
		local t = sam_roll_loot(cat, lo, hi, ctx)
		if t == nil then nothing = nothing + 1 else seen[t] = (seen[t] or 0) + 1; count = count + 1 end
	end
	return seen, count, nothing
end

local function distinct(seen)
	local k = 0
	for _ in pairs(seen) do k = k + 1 end
	return k
end

local function listTypes(items)
	local t = {}
	for _, it in ipairs(items or {}) do t[#t + 1] = tostring(it.type) .. "x" .. tostring(it.count) end
	return table.concat(t, " ")
end

local function countType(items, t)
	local n = 0
	for _, it in ipairs(items or {}) do if it.type == t then n = n + it.count end end
	return n
end

local function stacksOf(items, t)
	local n = 0
	for _, it in ipairs(items or {}) do if it.type == t then n = n + 1 end end
	return n
end

local function spotNear(px, py, rmin, rmax)
	for r = rmin, rmax do
		for dx = -r, r do
			for dy = -r, r do
				if (math.abs(dx) == r or math.abs(dy) == r) and sam_is_spawnable(px + dx, py + dy) then
					return px + dx, py + dy
				end
			end
		end
	end
	return nil, nil
end

--------------------------------------------------------------------------------
-- Pass 1: the tables, the roll, and the three roll events. Run from a timer, not from inside
-- game.on_level_entered: sam_roll_loot fires loot events of its own.
phase1 = function()
	sam_log("======== loot checks: pass 1, the tables and the roll ========")
	local SWORD, ARTIFACT, ROCK = idOf("IRON_SWORD"), idOf("ARTIFACT_SWORD"), idOf("GEM_ROCK")
	check("the items this test talks about resolve by their vanilla names",
		SWORD >= 0 and ARTIFACT >= 0 and ROCK >= 0, "iron sword " .. SWORD .. ", artifact sword " .. ARTIFACT .. ", rock " .. ROCK)
	state.SWORD, state.ARTIFACT, state.ROCK = SWORD, ARTIFACT, ROCK

	-- F1 with sam_patch_item: the pool is the real candidate set, and a level patch joins it.
	local before = sam_get_loot_pool("WEAPON", 0, 0)
	check("sam_get_loot_pool answers a list for WEAPON 0..0", type(before) == "table" and #before > 0, tostring(before and #before) .. " entries")
	check("BOUNDARY a category that is not one answers nil", sam_get_loot_pool("SWORDS", 0, 0) == nil, "SWORDS")
	check("the artifact sword (item_level -1) is NOT in the WEAPON 0..0 pool before the patch", not poolHas(before, ARTIFACT), "level -1")
	check("sam_patch_item accepts { level = 0 } on it", sam_patch_item("ARTIFACT_SWORD", { level = 0 }) == true, "patched")
	local after = sam_get_loot_pool("WEAPON", 0, 0)
	check("CONSEQUENCE and now it IS in the WEAPON 0..0 pool", poolHas(after, ARTIFACT), tostring(#after) .. " entries")
	check("the pool grew by exactly that one item", #after == #before + 1, tostring(#before) .. " -> " .. tostring(#after))

	-- F5: the context allow-list.
	check("sam_set_loot_context keeps it out of shops", sam_set_loot_context("ARTIFACT_SWORD", "shop", false) == true, "shop = false")
	check("CONSEQUENCE the shop pool no longer has it", not poolHas(sam_get_loot_pool("WEAPON", 0, 0, "shop"), ARTIFACT), "shop")
	check("but the floor pool still does", poolHas(sam_get_loot_pool("WEAPON", 0, 0, "floor"), ARTIFACT), "floor")
	check("and the pool asked without a context still does", poolHas(sam_get_loot_pool("WEAPON", 0, 0), ARTIFACT), "no context")
	check("BOUNDARY a context that is not one is refused", sam_set_loot_context("ARTIFACT_SWORD", "bathroom", false) == false, "bathroom")
	check("BOUNDARY an item that is not one is refused", sam_set_loot_weight("NOT_AN_ITEM_AT_ALL", 0) == false, "NOT_AN_ITEM_AT_ALL")
	check("BOUNDARY a negative weight is refused", sam_set_loot_weight("IRON_SWORD", -1) == false, "-1")

	-- F7b with F2: sam_roll_loot draws from that pool, and weight 0 takes an item out of it.
	local seen, count, nothing = rollMany("WEAPON", 0, 0, 200, "console")
	check("sam_roll_loot answers a type 200 times out of 200", count == 200 and nothing == 0, count .. " types, " .. nothing .. " nothing")
	check("the 200 draws landed on more than one type", distinct(seen) > 1, distinct(seen) .. " distinct")
	local everySeenInPool = true
	for t in pairs(seen) do if not poolHas(after, t) then everySeenInPool = false end end
	check("every type the roll produced is in the pool sam_get_loot_pool reported", everySeenInPool, "200 draws")
	local x, xn = nil, 0
	for t, n in pairs(seen) do if n > xn and t ~= ROCK then x, xn = t, n end end
	if x then
		check("sam_set_loot_weight(x, 3) shows as weight 3 in the pool", sam_set_loot_weight(x, 3) == true and poolWeight(sam_get_loot_pool("WEAPON", 0, 0), x) == 3, "x=" .. x)
		check("sam_set_loot_weight(x, 0) is accepted", sam_set_loot_weight(x, 0) == true, "x=" .. x .. " (was drawn " .. xn .. " times)")
		local seen2, count2 = rollMany("WEAPON", 0, 0, 200, "console")
		check("CONSEQUENCE x never comes out of 200 more draws", (seen2[x] or 0) == 0 and count2 == 200, "x=" .. x .. " drawn " .. tostring(seen2[x] or 0) .. " times")
		check("and it left the pool listing", not poolHas(sam_get_loot_pool("WEAPON", 0, 0), x), "x=" .. x)
		sam_set_loot_weight(x, 1)
		check("weight 1 puts it back in the pool", poolHas(sam_get_loot_pool("WEAPON", 0, 0), x), "x=" .. x)
	else
		note("no draw to weight (every roll was the rock?), the weight checks were not run")
	end

	-- F4: the floor window. The runner takes the stairs to floor 1 first.
	local floor = sam_get_floor()
	check("sam_set_loot_floor_range(iron sword, 0, 0) is accepted", sam_set_loot_floor_range("IRON_SWORD", 0, 0) == true, "0..0")
	if floor > 0 then
		check("CONSEQUENCE on floor " .. floor .. " the iron sword is outside its window and out of the pool",
			not poolHas(sam_get_loot_pool("WEAPON", 0, 99), SWORD), "floor " .. floor)
	else
		note("floor 0: a 0..0 window excludes nothing here (run with --floor 1)")
	end
	sam_set_loot_floor_range("IRON_SWORD", 0)
	check("removing the window puts it back", poolHas(sam_get_loot_pool("WEAPON", 0, 99), SWORD), "no window")
	check("BOUNDARY max_floor below min_floor is refused", sam_set_loot_floor_range("IRON_SWORD", 5, 2) == false, "5..2")

	-- E1: a handler forcing item_type makes every roll that type, and the fields are right.
	gate.preRolls, gate.force = 0, SWORD
	local seen3, count3 = rollMany("WEAPON", 0, 0, 20, "console")
	gate.force = nil
	check("world.on_before_loot_roll fired once per console roll", gate.preRolls == 20, gate.preRolls .. " for 20 rolls")
	check("it reported category WEAPON and context console", gate.preCategory == "WEAPON" and gate.preContext == "console", tostring(gate.preCategory) .. "/" .. tostring(gate.preContext))
	check("CONSEQUENCE a handler forcing item_type made all 20 rolls that type", count3 == 20 and (seen3[SWORD] or 0) == 20, "iron sword x" .. tostring(seen3[SWORD] or 0))

	-- E1b with F7: the post event sees every roll, is_fallback tells a rock apart, and the
	-- fallback table replaces it.
	gate.post = {}
	sam_roll_loot("WEAPON", 0, 0, "console")
	check("world.on_loot_rolled fired for a console roll and said is_fallback = 0", #gate.post == 1 and gate.post[1].is_fallback == 0, tostring(gate.post[1] and gate.post[1].is_fallback))
	local empty = sam_get_loot_pool("WEAPON", 99, 99)
	check("WEAPON 99..99 is an empty pool", type(empty) == "table" and #empty == 0, tostring(empty and #empty) .. " entries")
	gate.post = {}
	local rockRoll = sam_roll_loot("WEAPON", 99, 99, "console")
	check("an empty pool rolls GEM_ROCK, as vanilla does", rockRoll == ROCK, tostring(rockRoll))
	check("and world.on_loot_rolled said is_fallback = 1 for it", #gate.post == 1 and gate.post[1].is_fallback == 1, tostring(gate.post[1] and gate.post[1].is_fallback))
	check("sam_set_loot_fallback(WEAPON, IRON_SWORD) is accepted", sam_set_loot_fallback("WEAPON", "IRON_SWORD") == true, "iron sword")
	gate.post = {}
	local swordRoll = sam_roll_loot("WEAPON", 99, 99, "console")
	check("CONSEQUENCE the same impossible window now rolls the iron sword instead of the rock", swordRoll == SWORD, tostring(swordRoll))
	check("and is_fallback is still 1 (a fallback is a fallback whatever it is)", #gate.post == 1 and gate.post[1].is_fallback == 1, tostring(gate.post[1] and gate.post[1].is_fallback))
	sam_set_loot_fallback("WEAPON", nil)
	check("removing the fallback brings the rock back", sam_roll_loot("WEAPON", 99, 99, "console") == ROCK, "rock")
	check("BOUNDARY a fallback for a category that is not one is refused", sam_set_loot_fallback("SWORDS", "IRON_SWORD") == false, "SWORDS")

	-- E1 again: the Hamlet fix in miniature, a handler lowering min_level.
	gate.forceMin = 0
	local fixed = sam_roll_loot("WEAPON", 99, 99, "console")
	gate.forceMin = nil
	check("a handler lowering min_level turns the empty window into a real roll", fixed ~= nil and fixed ~= ROCK and poolHas(sam_get_loot_pool("WEAPON", 0, 99), fixed), tostring(fixed))

	-- E2 with F6: the spellbook re-draw.
	gate.keepBooks, gate.rerolls, gate.rerollItem = true, 0, nil
	local book = sam_roll_loot("SPELLBOOK", 0, 5, "console")
	gate.keepBooks = false
	check("a SPELLBOOK roll fires world.on_before_spellbook_reroll once", gate.rerolls == 1, gate.rerolls .. " fired")
	check("CONSEQUENCE keep = 1 makes the roll answer the very book the event named", book ~= nil and book == gate.rerollItem, tostring(book) .. " vs " .. tostring(gate.rerollItem))
	check("sam_set_spell_droppable accepts a SPELL_ name", sam_set_spell_droppable("SPELL_FIREBALL", true, 0) == true, "SPELL_FIREBALL")
	check("BOUNDARY and refuses a spell that is not one", sam_set_spell_droppable("SPELL_OF_NOTHING", true) == false, "SPELL_OF_NOTHING")

	-- F3: only its argument rules can be seen from a script (the draw itself is made while a
	-- floor is built, in a random chest, and in the general store).
	check("sam_set_loot_category_weight accepts WEAPON", sam_set_loot_category_weight("WEAPON", 3) == true, "WEAPON 3")
	check("BOUNDARY it refuses SPELL_CAT, which is never rolled", sam_set_loot_category_weight("SPELL_CAT", 3) == false, "SPELL_CAT")
	sam_set_loot_category_weight("WEAPON", 1)

	-- BOUNDARY: a roll from inside a loot handler is refused (it would wipe the outer handler's
	-- write-backs), and answers nothing rather than an item.
	gate.nestTry, gate.nestResult = true, "untried"
	sam_roll_loot("WEAPON", 0, 0, "console")
	check("BOUNDARY sam_roll_loot from inside a loot event handler answers nothing", gate.nestResult == nil, tostring(gate.nestResult))

	sam_log("---- pass 2: two shopkeepers and a goblin, then their pockets ----")
	phase2spawn()
end

--------------------------------------------------------------------------------
-- Pass 2a: spawn what pass 2b reads. A shopkeeper stocks on its first tick (E4/E4b/E5 fire
-- there), so the reads wait a few ticks.
phase2spawn = function()
	local px, py = sam_get_position(state.me)
	if px == nil then
		note("no player position; the shop, monster and chest checks were not run")
		return finish()
	end
	state.px, state.py = px, py
	local sx, sy = spotNear(px, py, 2, 5)
	local tx, ty = spotNear(px, py, 6, 9)
	local gx, gy = spotNear(px, py, 10, 14)
	if sx == nil or tx == nil or gx == nil then
		note("no free tiles around the player; the shop, monster and chest checks were not run")
		return finish()
	end
	local keeper = sam_spawn_monster(sx, sy, "shopkeeper", 9)   -- a general store
	check("sam_spawn_monster makes a shopkeeper", keeper ~= nil, tostring(keeper))
	local keeper2 = sam_spawn_monster(tx, ty, "shopkeeper", 9)
	check("and a second one", keeper2 ~= nil, tostring(keeper2))
	local goblin = sam_spawn_monster(gx, gy, "goblin")
	check("and a goblin", goblin ~= nil, tostring(goblin))
	state.keeper, state.keeper2, state.goblin = keeper, keeper2, goblin
	-- A third shopkeeper, whose every rolled item the world.on_loot_rolled handler removes from
	-- inside the event (see the handler). Spawned last so the first two stock undisturbed.
	local hx, hy = spotNear(px, py, 3, 8)
	local keeper3 = hx and sam_spawn_monster(hx, hy, "shopkeeper", 9) or nil
	check("and a third shopkeeper, for the remove-inside-the-event case", keeper3 ~= nil, tostring(keeper3))
	state.keeper3 = keeper3
	gate.removeOwnShop, gate.removeOwnCalls, gate.removeOwnTypes = keeper3, {}, {}
	if keeper2 then
		-- F11: before its first tick the store type may still change; the handler below will
		-- also CANCEL this shop's fill, so its stock is nothing but the consumables row.
		check("sam_set_shop_type before the first tick is accepted", sam_set_shop_type(keeper2, 6) == true, "food store")
		check("BOUNDARY a store type past 10 is refused", sam_set_shop_type(keeper2, 11) == false, "11")
		gate.cancelShop = keeper2
	end
	later("loottest_p2", 15, function() phase2() end)
end

--------------------------------------------------------------------------------
-- Pass 2b: the shop and monster events, then the container functions on a shop, a creature
-- and (if the floor has one) a chest.
phase2 = function()
	sam_log("======== loot checks: pass 2, shops, pockets and chests ========")
	local SWORD = state.SWORD
	local keeper, keeper2, goblin = state.keeper, state.keeper2, state.goblin
	local WATER, HELM, DAGGER = idOf("POTION_WATER"), idOf("LEATHER_HELM"), idOf("IRON_DAGGER")

	if keeper and keeper2 then
		local b1, b2 = gate.shopBefore[keeper], gate.shopBefore[keeper2]
		check("world.on_before_shop_stock fired for the first shopkeeper", b1 ~= nil, tostring(b1 and b1.store_type))
		check("it reported the general store (9) sam_spawn_monster asked for", b1 ~= nil and b1.store_type == 9, tostring(b1 and b1.store_type))
		check("the second shopkeeper reported the food store (6) sam_set_shop_type set", b2 ~= nil and b2.store_type == 6, tostring(b2 and b2.store_type))
		check("world.on_shop_stocked fired for both", gate.shopAfter[keeper] ~= nil and gate.shopAfter[keeper2] ~= nil,
			tostring(gate.shopAfter[keeper] and gate.shopAfter[keeper].item_count) .. " / " .. tostring(gate.shopAfter[keeper2] and gate.shopAfter[keeper2].item_count))
		check("world.on_monster_inventory fired for the shopkeeper and said is_shopkeeper = 1",
			gate.monsters[keeper] ~= nil and gate.monsters[keeper].is_shopkeeper == 1, tostring(gate.monsters[keeper] and gate.monsters[keeper].is_shopkeeper))
		check("BOUNDARY sam_set_shop_type after the shop has stocked is refused", sam_set_shop_type(keeper, 3) == false, "already stocked")
	end

	-- The remove-inside-the-event shop. Reaching this line at all is half the proof: with the
	-- removal freeing the item in place, the stocking loop wrote into freed memory.
	if state.keeper3 then
		gate.removeOwnShop = nil   -- no more removals from here on; the checks read what happened
		local calls, okAll = #gate.removeOwnCalls, true
		for _, r in ipairs(gate.removeOwnCalls) do if r ~= true then okAll = false end end
		check("a world.on_loot_rolled handler may remove the event's own item from its shop (the call is accepted, deferred)", calls > 0 and okAll, calls .. " calls")
		local left, kinds = 0, 0
		for _ in pairs(gate.removeOwnTypes) do kinds = kinds + 1 end
		for _, it in ipairs(sam_get_container_items(state.keeper3) or {}) do
			if gate.removeOwnTypes[it.type] then left = left + 1 end
		end
		check("CONSEQUENCE by the next frame every one of those items is gone from that shop", calls > 0 and left == 0, left .. " of " .. kinds .. " kinds still there")

		-- The cancelled shop: its listing is only the consumables row, so clearing the
		-- non-consumables changes nothing. (A fill that went ahead would shrink here.)
		local cancelled = sam_get_container_items(keeper2)
		check("the cancelled shop's listing agrees with world.on_shop_stocked's item_count",
			type(cancelled) == "table" and gate.shopAfter[keeper2] ~= nil and #cancelled == gate.shopAfter[keeper2].item_count,
			tostring(cancelled and #cancelled) .. " vs " .. tostring(gate.shopAfter[keeper2] and gate.shopAfter[keeper2].item_count))
		check("sam_set_shop_stock({}) on it is accepted", sam_set_shop_stock(keeper2, {}) == true, "{}")
		local cancelledNow = sam_get_container_items(keeper2)
		check("CONSEQUENCE a cancelled fill left nothing but consumables, so the clear removed nothing",
			cancelledNow ~= nil and cancelled ~= nil and #cancelledNow == #cancelled, tostring(cancelled and #cancelled) .. " -> " .. tostring(cancelledNow and #cancelledNow))

		-- F10 on the store that did stock: an empty list leaves the consumables, a list is exact.
		local stock = sam_get_container_items(keeper)
		check("the general store has stock", type(stock) == "table" and #stock > 0, listTypes(stock))
		check("world.on_shop_stocked's item_count is that listing's length", gate.shopAfter[keeper] ~= nil and stock ~= nil and gate.shopAfter[keeper].item_count == #stock,
			tostring(gate.shopAfter[keeper] and gate.shopAfter[keeper].item_count) .. " vs " .. tostring(stock and #stock))
		check("sam_set_shop_stock with an empty list is accepted", sam_set_shop_stock(keeper, {}) == true, "{}")
		local cons = sam_get_container_items(keeper) or {}
		local K = #cons
		check("CONSEQUENCE the stock shrank to the consumables row", stock ~= nil and K < #stock, tostring(stock and #stock) .. " -> " .. K)
		local want = { { item = "IRON_SWORD" }, { item = "POTION_WATER", count = 3 }, "LEATHER_HELM" }
		check("sam_set_shop_stock with a list is accepted", sam_set_shop_stock(keeper, want) == true, "3 entries")
		local now = sam_get_container_items(keeper) or {}
		check("CONSEQUENCE the listing is exactly the consumables plus the 3 entries", #now == K + 3, K .. " + 3 vs " .. #now)
		check("the iron sword is there once", countType(now, SWORD) == countType(cons, SWORD) + 1 and stacksOf(now, SWORD) == stacksOf(cons, SWORD) + 1, listTypes(now))
		check("three water potions arrived as one stack of three", countType(now, WATER) == countType(cons, WATER) + 3 and stacksOf(now, WATER) == stacksOf(cons, WATER) + 1, listTypes(now))
		check("a bare name entry works too", countType(now, HELM) == countType(cons, HELM) + 1, "leather helm")
		check("BOUNDARY a list with an item that is not one is refused and changes nothing",
			sam_set_shop_stock(keeper, { "IRON_SWORD", "NOT_AN_ITEM" }) == false and #(sam_get_container_items(keeper) or {}) == K + 3, "NOT_AN_ITEM")

		-- F8/F9 on a creature's pockets (a shopkeeper's stock IS its inventory).
		local added = sam_add_item_to_container(keeper, "IRON_DAGGER", 2)
		check("sam_add_item_to_container on the shopkeeper answers an item uid", added ~= nil and added > 0, tostring(added))
		local now2 = sam_get_container_items(keeper) or {}
		check("CONSEQUENCE the listing gained the two daggers", countType(now2, DAGGER) == countType(now, DAGGER) + 2 and #now2 == #now + 1, listTypes(now2))
		check("sam_remove_item_from_container by uid takes them out", added ~= nil and sam_remove_item_from_container(keeper, added) == true, tostring(added))
		check("CONSEQUENCE and the listing lost them", countType(sam_get_container_items(keeper) or {}, DAGGER) == countType(now, DAGGER), "daggers gone")
		check("removing by type with count 1 takes one of the three potions",
			sam_remove_item_from_container(keeper, "POTION_WATER", 1) == true and countType(sam_get_container_items(keeper) or {}, WATER) == countType(cons, WATER) + 2, "3 -> 2")
		check("BOUNDARY removing a type the container does not hold answers false", sam_remove_item_from_container(keeper, "ARTIFACT_SWORD") == false, "artifact sword")
		check("BOUNDARY a uid that is no container is refused", sam_add_item_to_container(state.me, "IRON_SWORD") == nil, "the player's uid")
		check("BOUNDARY an item that is not one is refused", sam_add_item_to_container(keeper, "NOT_AN_ITEM") == nil, "NOT_AN_ITEM")
	else
		note("no shopkeeper could be spawned; the shop checks were not run")
	end

	-- E5 for an ordinary creature: the event names it, and its count matches its pockets.
	if goblin then
		local m = gate.monsters[goblin]
		check("world.on_monster_inventory fired for the goblin and said is_shopkeeper = 0", m ~= nil and m.is_shopkeeper == 0, tostring(m and m.is_shopkeeper))
		local pockets = sam_get_container_items(goblin)
		check("its item_count is the goblin's pocket listing length", m ~= nil and pockets ~= nil and m.item_count == #pockets, tostring(m and m.item_count) .. " vs " .. tostring(pockets and #pockets))
		local gu = sam_add_item_to_container(goblin, "IRON_SWORD")
		check("sam_add_item_to_container fills a creature's pockets (what it will drop)", gu ~= nil and countType(sam_get_container_items(goblin) or {}, SWORD) == countType(pockets, SWORD) + 1, tostring(gu))
	else
		note("no goblin could be spawned; the monster inventory checks were not run")
	end

	-- A chest, if the floor has one: it was filled while the floor was built (no event), but
	-- the container functions reach it all the same.
	local chests = sam_find_entities(state.px, state.py, 200, "chest")
	if #chests == 0 then
		note("no chest on this floor; the chest container checks were not run")
	else
		local chest = chests[1]
		local was = sam_get_container_items(chest)
		check("sam_get_container_items reads a floor chest", type(was) == "table", tostring(was and #was) .. " item(s)")
		local n0 = countType(was, SWORD)
		local cu = sam_add_item_to_container(chest, "IRON_SWORD")
		check("sam_add_item_to_container on a closed chest answers an item uid", cu ~= nil, tostring(cu))
		local now = sam_get_container_items(chest) or {}
		check("CONSEQUENCE the chest listing gained the sword", was ~= nil and countType(now, SWORD) == n0 + 1 and #now == #was + 1, listTypes(now))
		check("sam_remove_item_from_container takes it back out", cu ~= nil and sam_remove_item_from_container(chest, cu) == true, tostring(cu))
		local back = sam_get_container_items(chest) or {}
		check("CONSEQUENCE and the listing agrees", was ~= nil and countType(back, SWORD) == n0 and #back == #was, listTypes(back))
	end
	check("world.on_chest_filled did not fire for the floor's own chests (they are filled on the loader thread)", gate.chestsFilled == 0, gate.chestsFilled .. " fired")
	sam_log("....  world.on_fixture_loot fired " .. gate.fixtures .. " time(s); it needs a fountain, sink, boulder or lockpick, so it is counted, not asserted")

	later("loottest_done", 10, function() finish() end)
end

finish = function()
	sam_log("================================================")
	sam_log(string.format("LOOT RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_log("================================================")
	-- An unattended run (barony.exe -samtest=LootTest) ends here, with the exit code taken from
	-- `fail`. In an ordinary game this does nothing and returns false.
	sam_test_done(pass, fail)
end

--------------------------------------------------------------------------------
function on_event(e)
	if e.name == "game.on_level_entered" and e.floor ~= nil then
		local key = "loottest_ran_" .. tostring(e.floor)
		if sam_get_player_data(0, key) == "1" then return end
		sam_set_player_data(0, key, "1")
		pass, fail, skip, failures = 0, 0, 0, {}
		state = {}
		resetGate()
		state.player = e.player or 0
		state.me = sam_get_player_uid(state.player)
		later("loottest_p1", 5, function() phase1() end)
		return
	end

	if e.name == "world.on_before_loot_roll" then
		if e.context ~= "console" then return end
		gate.preRolls = gate.preRolls + 1
		gate.preCategory, gate.preContext = e.category, e.context
		if gate.nestTry then
			gate.nestTry = false
			gate.nestResult = sam_roll_loot("WEAPON", 0, 0, "console")
		end
		if gate.force then e.item_type = gate.force end
		if gate.forceMin then e.min_level = gate.forceMin end
		return
	end

	if e.name == "world.on_loot_rolled" then
		if e.context == "console" then
			gate.post[#gate.post + 1] = { item_type = e.item_type, is_fallback = e.is_fallback, rerolled = e.was_spellbook_rerolled }
		end
		if e.context == "shop" and gate.removeOwnShop and e.shop_uid == gate.removeOwnShop then
			-- The audit's use-after-free: a handler removing the event's OWN item, while the engine
			-- is still writing to it. The framework must defer that removal to the next frame, not
			-- free the item under the engine; the game surviving the stocking loop and the item
			-- being gone by pass 2b are the two halves of the proof.
			gate.removeOwnCalls[#gate.removeOwnCalls + 1] = sam_remove_item_from_container(e.shop_uid, e.item_type)
			gate.removeOwnTypes[e.item_type] = true
		end
		return
	end

	if e.name == "world.on_before_spellbook_reroll" then
		if e.context ~= "console" then return end
		gate.rerolls = gate.rerolls + 1
		gate.rerollItem = e.item_type
		if gate.keepBooks then e.keep = 1 end
		return
	end

	if e.name == "world.on_before_shop_stock" then
		gate.shopBefore[e.shopkeeper_uid] = { store_type = e.store_type, num_items = e.num_items }
		if gate.cancelShop and e.shopkeeper_uid == gate.cancelShop then return false end
		return
	end

	if e.name == "world.on_shop_stocked" then
		gate.shopAfter[e.shopkeeper_uid] = { store_type = e.store_type, item_count = e.item_count }
		return
	end

	if e.name == "world.on_monster_inventory" then
		gate.monsters[e.monster_uid] = { is_shopkeeper = e.is_shopkeeper, item_count = e.item_count, worn = e.worn_count, type = e.monster_type }
		return
	end

	if e.name == "world.on_chest_filled" then gate.chestsFilled = gate.chestsFilled + 1 return end
	if e.name == "world.on_fixture_loot" then gate.fixtures = gate.fixtures + 1 return end
end
