-- Item Data Test: what a mod writes on one item stays with that item, wherever it goes.
--   tools/run_mod_test.sh ItemDataTest,ItemDataTestJS                 writes, moves, takes it to floor 1 (which saves)
--   tools/run_mod_test.sh ItemDataTest,ItemDataTestJS --continue      the save still knows

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function finish()
	sam_log(string.format("ITEM DATA RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local function all(name)
	local out = {}
	for _, it in ipairs(sam_get_inventory(0)) do if it.name == name then out[#out + 1] = it end end
	return out
end
-- the one cloak with something written on it, among any others
local function marked(name)
	local found, n = nil, 0
	for _, it in ipairs(all(name)) do if sam_get_item_data(it.uid, "kills") then found, n = it, n + 1 end end
	return found, n
end
local function look(uid) return sam_get_item(uid).appearance end

local cloak, ally, answer, moved, number = nil, nil, nil, nil, nil
local stage, wait = 0, nil

local first = {
	{ function()
		sam_set_damage_immune(sam_get_player_uid(0), true)
		for i = 1, 2 do sam_grant_item(0, "CLOAK") end
		local c = all("cloak")
		check("two cloaks", #c == 2, #c)
		cloak = c[1].uid
		check("nothing is written on a new item", sam_get_item_data(cloak, "kills") == nil)
		local before = look(cloak)
		check("a number can be written", sam_set_item_data(cloak, "kills", 1) == true)
		check("and read", sam_get_item_data(cloak, "kills") == 1, sam_get_item_data(cloak, "kills"))
		number = look(cloak)
		check("the cloak looks the same", number ~= before and number % 4 == before % 4, before .. " -> " .. number)
		for k = 2, 7 do sam_set_item_data(cloak, "kills", k) end
		check("counting up", sam_get_item_data(cloak, "kills") == 7 and look(cloak) == number, sam_get_item_data(cloak, "kills"))
		check("the other cloak knows nothing", sam_get_item_data(c[2].uid, "kills") == nil)
		sam_set_item_data(cloak, "maker", "Ünal \"the\" smith")
		sam_set_item_data(cloak, "cursed", false)
		sam_set_item_data(cloak, "runes", { "fire", { level = 3 } })
		check("text, true/false and a table", sam_get_item_data(cloak, "maker") == "Ünal \"the\" smith" and sam_get_item_data(cloak, "cursed") == false
			and sam_get_item_data(cloak, "runes")[2].level == 3)
		sam_set_item_data(cloak, "cursed", nil)
		check("nil takes a key away", sam_get_item_data(cloak, "cursed") == nil and sam_get_item_data(cloak, "kills") == 7)
		check("too much is refused, and what was there stays", sam_set_item_data(cloak, "kills", string.rep("x", 2000)) == false and sam_get_item_data(cloak, "kills") == 7)
		check("a uid that is no item is refused", sam_set_item_data(987654, "kills", 1) == false)
		check("its look cannot be overwritten", sam_set_item_appearance(cloak, 1) == false and sam_get_item_data(cloak, "kills") == 7)
		sam_grant_item(0, "READABLE_BOOK")
		check("a book is refused", all("readable_book")[1] ~= nil and sam_set_item_data(all("readable_book")[1].uid, "kills", 1) == false)
		sam_fire_hook("itemdata:please", { uid = cloak })
	end, 10 },
	{ function()
		check("JavaScript reads what Lua wrote", answer and answer.other == 7, answer and answer.other)
		check("JavaScript keeps its own key, writes, reads and takes away", answer and answer.empty == 1 and answer.set == 1 and answer.back == 1 and answer.gone == 1 and answer.refused == 1)
		check("and Lua's is untouched", sam_get_item_data(cloak, "kills") == 7 and sam_get_item_data(cloak, "itemdatajs:kills").by == "js")

		-- piles
		sam_grant_item(0, "FOOD_APPLE", 0, 4, 3)
		local pile = all("food_apple")[1]
		check("a pile of apples", pile and pile.count >= 3, pile and pile.count)
		sam_set_item_data(pile.uid, "kills", "poisoned")
		sam_grant_item(0, "FOOD_APPLE", 0, 4, 2)
		local piles = all("food_apple")
		check("clean apples do not join the poisoned pile", #piles == 2, #piles)
		if #piles == 2 then
			local a, b = piles[1], piles[2]
			check("they would not merge", sam_can_items_stack(0, a.uid, b.uid) == false)
			local clean = sam_get_item_data(a.uid, "kills") and b or a
			sam_set_item_data(clean.uid, "kills", "poisoned")
			check("poisoned the same way, they would", sam_can_items_stack(0, a.uid, b.uid) == true and look(a.uid) ~= look(b.uid))
			sam_set_item_data(clean.uid, "kills", "blessed")
			check("changing one pile leaves the other alone", sam_get_item_data((clean == a and b or a).uid, "kills") == "poisoned")
		end

		-- a shop's stock, and every chest on the floor
		local me = sam_get_player_uid(0)
		local sx, sy = sam_get_position(me)
		local keeper
		for _, d in ipairs({ { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 }, { 2, 0 }, { 0, 2 }, { -2, 0 }, { 0, -2 } }) do keeper = keeper or sam_spawn_monster(sx + d[1], sy + d[2], "shopkeeper") end
		local places = sam_find_entities(sx, sy, 200, "chest")
		sam_log("chests on this floor: " .. #places)
		places[#places + 1] = keeper
		for _, place in ipairs(places) do
			local uid = sam_add_item_to_container(place, "IRON_AXE")
			check("written on in a shop or a chest", uid and sam_set_item_data(uid, "kills", 3) == true and sam_get_item_data(uid, "kills") == 3, uid)
		end
		if keeper then sam_remove_entity(keeper) end

		-- an ally
		local px, py = sam_get_position(sam_get_player_uid(0))
		for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do ally = ally or sam_spawn_monster(px + d[1], py + d[2], "human") end
		check("an ally", ally ~= nil and sam_make_follower(0, ally) == true, ally)
		for _, it in ipairs(all("food_apple")) do sam_remove_item(it.uid) end
	end, 50 },
	{ function() moved = nil; check("the ally is given the cloak", sam_give_item_to_ally(0, ally, cloak, 0).ok == true) end, 30 },
	{ function()
		local pocket
		local inv = sam_monster_get_inventory(ally)
		for _, list in ipairs({ inv.pockets, inv.worn }) do   -- it may have put it on
			for _, it in pairs(list) do if sam_get_item_data(it.uid, "kills") == 7 then pocket = it end end
		end
		check("the ally's cloak still knows", pocket ~= nil, pocket and pocket.uid)
		check("only the plain cloak is left here", #all("cloak") == 1 and marked("cloak") == nil, #all("cloak"))
		if pocket then sam_set_item_data(pocket.uid, "kills", 8) end
		-- it falls on the ground with the ally
		sam_kill_monster(ally)
	end, 60 },
	{ function()
		local me = sam_get_player_uid(0)
		local px, py = sam_get_position(me)
		local d
		for _, o in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do if not d and sam_can_stand(me, px + o[1], py + o[2]) then d = o end end
		local n = 0
		for _, uid in ipairs(sam_find_entities(px, py, 6, "item")) do n = n + 1; sam_set_position(uid, px + d[1], py + d[2]) end
		sam_set_facing(0, math.atan(d[2], d[1]))
		check("things lie on the ground", n > 0, n)
	end, 30 },
}
-- pick everything up, one press of Use at a time
for _ = 1, 12 do first[#first + 1] = { function() if not marked("cloak") then sam_press_input(0, "Use", 5) end end, 20 } end
first[#first + 1] = { function()
	local c, n = marked("cloak")
	check("picked up from the ground, it still knows", n == 1 and c and sam_get_item_data(c.uid, "kills") == 8 and sam_get_item_data(c.uid, "runes")[1] == "fire", n)
	check("it is the same number all along", c and look(c.uid) == number, c and look(c.uid))
	sam_world_save("phase", 1)
	sam_travel_to_level(1)
end }

local second = {
	{ function()
		local c, n = marked("cloak")
		check("after continuing the save: one cloak knows", n == 1, n)
		check("everything on it is there", c and sam_get_item_data(c.uid, "kills") == 8 and sam_get_item_data(c.uid, "maker") == "Ünal \"the\" smith"
			and sam_get_item_data(c.uid, "runes")[2].level == 3 and sam_get_item_data(c.uid, "itemdatajs:kills").list[2] == 2)
		check("the other cloak still knows nothing", #all("cloak") == 2, #all("cloak"))
		if c then sam_set_item_data(c.uid, "kills", 9) end
		check("and it keeps counting", c and sam_get_item_data(c.uid, "kills") == 9)
		finish()
	end },
}

local stages
function on_event(e)
	if e.name == "game.on_game_start" and not stages then
		stages = sam_world_load("phase") == 1 and second or first
		stage, wait = 1, 60
	elseif e.name == "game.on_level_entered" and stages == first and stage > #first then
		local c, n = marked("cloak")
		check("next floor: it still knows", n == 1 and sam_get_item_data(c.uid, "kills") == 8, n)
		finish()
	elseif e.name == "itemdata:answer" then answer = e
	end
end

function on_tick()
	if not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
