-- Carry Test: sam_set_backpack_rows, sam_set_extra_rings, sam_equip_item, sam_spawn_chest and named stashes.
--   tests/tools/run_mod_test.sh CarryTest --floor 1 --probe carry
--   tests/tools/run_mod_test.sh CarryTest --probe carry --continue      what the save keeps
--   tests/mods/CarryTest/check_log.sh <log>                             what the windows showed

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function finish() sam_test_done(pass, fail) end

local me, px, py
local events = {}
local function heard() local s = table.concat(events, ", "); events = {}; return s end
local function all(name) local out = {}; for _, it in ipairs(sam_get_inventory(0)) do if it.name == name then out[#out + 1] = it end end; return out end
local function worn(name) local n = 0; for _, it in ipairs(all(name)) do if it.equipped then n = n + 1 end end; return n end
local function str() return sam_get_effective_stat(me, "STR") end
local function inside(chest)
	local out = {}
	for _, it in ipairs(sam_get_container_items(chest) or {}) do out[#out + 1] = it.name .. "*" .. it.count end
	table.sort(out)
	return table.concat(out, " ")
end
local function bagStacks() local n = 0; for _, it in ipairs(sam_get_inventory(0)) do if not it.equipped then n = n + 1 end end; return n end

-- Free tiles next to the player, nearest first.
local function freeTiles()
	local out = {}
	for d = 1, 3 do for _, o in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
		if sam_can_stand(me, px + o[1] * d, py + o[2] * d) then out[#out + 1] = { px + o[1] * d, py + o[2] * d } end
	end end
	return out
end

local a, b, plainStr, plainAC, before
local first = {
	{ function()
		me = sam_get_player_uid(0); px, py = sam_get_position(me); px, py = math.floor(px), math.floor(py)
		sam_set_damage_immune(me, true)
		check("nothing is added at the start", sam_get_backpack_rows(0) == 0 and sam_get_extra_rings(0) == 0)
		check("bad rows are refused", sam_set_backpack_rows(0, 6) == false and sam_set_backpack_rows(0, -1) == false and sam_set_backpack_rows(3, 1) == false and sam_get_backpack_rows(0) == 0)
		check("bad rings are refused", sam_set_extra_rings(0, 5) == false and sam_set_extra_rings(9, 1) == false and sam_get_extra_rings(0) == 0)
		check("nobody by that number", sam_get_backpack_rows(9) == 0 and sam_get_extra_rings(-1) == 0)

		-- chests
		local free = freeTiles()
		check("there is room for two chests", #free >= 2, #free)
		a = sam_spawn_chest(free[1][1], free[1][2])
		b = sam_spawn_chest(free[2][1], free[2][2], { facing = math.pi / 2 })
		check("two chests", a and b and a ~= b, a)
		check("they are chests, and empty", #sam_find_entities(px, py, 6, "chest") >= 2 and inside(a) == "" and inside(b) == "", inside(a))
		check("no chest where one stands", sam_spawn_chest(free[1][1], free[1][2]) == nil)
		check("no chest outside the map", sam_spawn_chest(-1, 2) == nil and sam_spawn_chest(9999, 2) == nil)
		check("no misspelt option", sam_spawn_chest(px, py, { lot = true }) == nil)
		sam_log("CARRY show start")
		-- the test's class wears a ring of strength
		local own = all("ring_strength")[1]
		if own then sam_equip_item(own.uid, false); sam_remove_item(own.uid) end
	end, 20 },

	-- extra rings
	{ function()
		plainStr, plainAC = str(), sam_get_ac(me)
		for _ = 1, 3 do sam_grant_item(0, "RING_STRENGTH", 1) end
		sam_grant_item(0, "RING_PROTECTION", 2)
		heard()
		check("three rings of strength", #all("ring_strength") == 3, #all("ring_strength"))
		check("the first goes into the ring slot", sam_equip_item(all("ring_strength")[1].uid) == true and worn("ring_strength") == 1 and str() == plainStr + 2, str())
		local spare
		for _, it in ipairs(all("ring_strength")) do if not it.equipped then spare = it.uid end end
		check("without extra rings the next one takes its place", sam_equip_item(spare) == true and worn("ring_strength") == 1 and str() == plainStr + 2, str())
	end, 5 },
	{ function()
		heard()
		check("two extra rings", sam_set_extra_rings(0, 2) == true and sam_get_extra_rings(0) == 2)
		for _, it in ipairs(all("ring_strength")) do sam_equip_item(it.uid) end
		check("all three rings of strength count", worn("ring_strength") == 3 and str() == plainStr + 6, str())
	end, 5 },
	{ function()
		local said = heard()
		check("each was announced", said == "on ring, on ring", said)
		check("the ring slot's is the one the slot function names", sam_get_equipped_item(0, "ring") == "RING_STRENGTH", sam_get_equipped_item(0, "ring"))
		check("putting on what is worn changes nothing", sam_equip_item(all("ring_strength")[1].uid) == true and worn("ring_strength") == 3)
		-- places are full: the fourth goes into the slot, as in the normal game
		local slotAC = sam_get_ac(me)
		check("a fourth ring takes the ring slot", sam_equip_item(all("ring_protection")[1].uid) == true and worn("ring_strength") == 2 and str() == plainStr + 4, str())
		check("its armor counts", sam_get_ac(me) > slotAC, slotAC .. " -> " .. sam_get_ac(me))
		sam_log("CARRY show rings")
	end, 5 },
	{ function()
		heard()
		local off
		for _, it in ipairs(all("ring_strength")) do if it.equipped then off = it.uid end end
		check("an extra ring comes off", sam_equip_item(off, false) == true and worn("ring_strength") == 1 and str() == plainStr + 2, str())
		check("a worn ring is not destroyed", sam_remove_item(all("ring_protection")[1].uid) == false)
		sam_grant_item(0, "RING_STRENGTH", -1)
		for _, it in ipairs(all("ring_strength")) do if it.beatitude == -1 then off = it.uid end end
		check("a cursed one goes on", sam_equip_item(off) == true and str() == plainStr + 1, str())
		check("and stays on", sam_equip_item(off, false) == false and str() == plainStr + 1, str())
		check("nor can it be thrown away", sam_remove_item(off) == false)
		sam_set_item_beatitude(off, 1)
		check("until the curse is gone", sam_equip_item(off, false) == true and str() == plainStr + 2, str())
	end, 5 },
	{ function()
		local said = heard()
		check("those were announced too", said == "off ring", said)   -- the cursed one came and went within one tick
		check("no extra rings any more", sam_set_extra_rings(0, 0) == true and worn("ring_strength") == 0 and str() == plainStr, str())
		check("the ring slot keeps its ring", worn("ring_protection") == 1)
		sam_set_extra_rings(0, 2)
		-- other things that are worn or held
		sam_grant_item(0, "IRON_HELM"); sam_grant_item(0, "FOOD_APPLE"); sam_grant_item(0, "CLOAK_BACKPACK")
		check("a helmet goes on and off", sam_equip_item(all("iron_helm")[1].uid) == true and worn("iron_helm") == 1 and sam_equip_item(all("iron_helm")[1].uid, false) == true and worn("iron_helm") == 0)
		check("an apple cannot be worn", sam_equip_item(all("food_apple")[1].uid) == false)
		check("an item that does not exist", sam_equip_item(987654321) == false)
	end, 5 },

	-- the bag
	{ function()
		check("three rows more", sam_set_backpack_rows(0, 3) == true and sam_get_backpack_rows(0) == 3)
	end, 5 },
	{ function()
		for i = 1, 45 do sam_grant_item(0, "WOODEN_SHIELD") end
		before = bagStacks()
		sam_log("CARRY show three rows more")
	end, 10 },
	{ function()
		check("they are used", bagStacks() == 44, before .. " -> " .. bagStacks())
		check("with the backpack cloak there are five", sam_equip_item(all("cloak_backpack")[1].uid) == true and worn("cloak_backpack") == 1)
	end, 10 },
	{ function()
		for i = 1, 30 do sam_grant_item(0, "WOODEN_SHIELD") end
		sam_log("CARRY open " .. a .. " 0")
	end, 30 },
	{ function() sam_log("CARRY show with the cloak too"); before = bagStacks() end, 10 },
	{ function()
		check("and filled", before == 54, before)
		local spares = {}
		for _, it in ipairs(all("wooden_shield")) do if not it.equipped then spares[#spares + 1] = it.uid end end
		check("with a full bag the cloak stays on", sam_equip_item(all("cloak_backpack")[1].uid, false) == false)
		sam_remove_item(spares[1])   -- gone when this tick is over
	end, 5 },
	{ function()
		check("with a free place it comes off", sam_equip_item(all("cloak_backpack")[1].uid, false) == true)
		sam_set_backpack_rows(0, 1)
	end, 20 },
	{ function()
		sam_log("CARRY show one row more")
		check("what does not fit falls to the floor", bagStacks() == 34 and #sam_find_entities(px, py, 6, "item") >= 15, bagStacks() .. ", " .. #sam_find_entities(px, py, 6, "item"))
		for _, it in ipairs(all("wooden_shield")) do if not it.equipped then sam_remove_item(it.uid) end end
	end, 20 },

	-- stashes
	{ function()
		check("a stash with a name", sam_set_chest_stash(a, true, "carrytest:one") == true and inside(a) == "", inside(a))
		sam_add_item_to_container(a, "IRON_SWORD"); sam_add_item_to_container(a, "FOOD_APPLE", 3)
		check("the same name is the same stash", sam_set_chest_stash(b, true, "carrytest:one") == true and inside(b) == "apple*3 iron sword*1", inside(b))
		check("another name is another one", sam_set_chest_stash(b, true, "carrytest:two") == true and inside(b) == "", inside(b))
		sam_add_item_to_container(b, "IRON_AXE")
		check("no name is the game's own", sam_set_chest_stash(b) == true and inside(b) == "", inside(b))
		sam_add_item_to_container(b, "TOOL_TORCH")
		check("each keeps its own", sam_set_chest_stash(b, true, "carrytest:two") == true and inside(b) == "iron axe*1" and inside(a) == "apple*3 iron sword*1", inside(b))
		check("a name that cannot be", sam_set_chest_stash(b, true, "a|b") == false and sam_set_chest_stash(b, true, string.rep("x", 65)) == false and inside(b) == "iron axe*1")
		sam_log("CARRY open " .. a .. " 0")
	end, 30 },
	{ function() sam_log("CARRY show page one"); sam_log("CARRY put iron_helm") end, 10 },
	{ function()
		check("a thing put in lands in the open stash", inside(a) == "apple*3 iron helm*1 iron sword*1", inside(a))
		check("the open chest shows another page", sam_set_chest_stash(a, true, "carrytest:two") == true)
	end, 10 },
	{ function() sam_log("CARRY show page two"); before = #all("iron_axe"); sam_log("CARRY take") end, 10 },
	{ function()
		check("a thing taken out comes from that page", inside(a) == "" and #all("iron_axe") == before + 1, inside(a))
		check("and back", sam_set_chest_stash(a, true, "carrytest:one") == true)
	end, 10 },
	{ function()
		sam_log("CARRY show page one again")
		check("a chest again: its own things", sam_set_chest_stash(b, false) == true and inside(b) == "", inside(b))
		-- for the save: two extra rings on, one row, two stashes and the game's own
		sam_add_item_to_container(a, "RING_WARNING", 1, 3, -2, false)
		sam_set_chest_stash(b, true, "carrytest:two"); sam_add_item_to_container(b, "GEM_ROCK", 5)
		sam_set_item_beatitude(all("ring_strength")[1].uid, 0)
		sam_equip_item(all("ring_strength")[1].uid); sam_equip_item(all("ring_strength")[2].uid)
		check("two extra rings for the save", worn("ring_strength") == 2 and worn("ring_protection") == 1, str())
		sam_world_save("str", str() - plainStr)
		sam_world_save("phase", 1)
	end, 10 },
	{ function() sam_travel_to_level(2) end, 1000 },
}

-- After the floor changed, and again after --continue: the same things must hold.
local function kept(when)
	me = sam_get_player_uid(0); px, py = sam_get_position(me); px, py = math.floor(px), math.floor(py)
	check(when .. ": the row and the rings", sam_get_backpack_rows(0) == 1 and sam_get_extra_rings(0) == 2, sam_get_backpack_rows(0) .. " " .. sam_get_extra_rings(0))
	check(when .. ": three rings are worn", worn("ring_strength") == 2 and worn("ring_protection") == 1, worn("ring_strength") .. " " .. worn("ring_protection"))
	local free = freeTiles()
	local chest = #free > 0 and sam_spawn_chest(free[1][1], free[1][2]) or 0
	check(when .. ": the first stash", sam_set_chest_stash(chest, true, "carrytest:one") == true and inside(chest) == "apple*3 iron helm*1 iron sword*1 ring of warning*1", inside(chest))
	for _, it in ipairs(sam_get_container_items(chest) or {}) do
		if it.name == "ring of warning" then check(when .. ": a thing is as it was", it.status == 3 and it.beatitude == -2 and it.identified == false, it.status .. " " .. it.beatitude) end
	end
	check(when .. ": the second", sam_set_chest_stash(chest, true, "carrytest:two") == true and inside(chest) == "rock*5", inside(chest))
	check(when .. ": the game's own", sam_set_chest_stash(chest) == true and inside(chest) == "torch*1", inside(chest))
	sam_log("CARRY show " .. when)
end
local second = { { function() kept("continued") end, 10 }, { function() finish() end, 1 } }

local stages, stage, wait
function on_event(e)
	if e.name == "player.on_equip" and e.player == 0 then events[#events + 1] = "on " .. e.slot
	elseif e.name == "player.on_unequip" and e.player == 0 then events[#events + 1] = "off " .. e.slot
	elseif e.name == "game.on_game_start" and not stages then
		stages = sam_world_load("phase") == 1 and second or first
		stage, wait = 1, 60
	elseif e.name == "game.on_level_entered" and stages == first and stage > #first then
		stages = { { function() kept("next floor") end, 10 }, { function() finish() end, 1 } }
		stage, wait = 1, 30
	end
end

function on_tick()
	if not stages or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
