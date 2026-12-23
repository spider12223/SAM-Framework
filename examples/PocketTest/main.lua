-- Pocket Test: what an ally carries, unattended. See README.md.
--
--   tools/run_mod_test.sh PocketTest --timeout 300   ->  PASS, exit code 0

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

-- A missing function is a failed check, not a script error, so the test also ends on an older S.A.M.
local function keep(uid, item, on)
	if not sam_monster_keep_item then return { reason = "no such function" } end
	return sam_monster_keep_item(uid, item, on) or {}
end
local function move(from, to, item, count)
	if not sam_move_ally_item then return { reason = "no such function" } end
	return sam_move_ally_item(from, to, item, count) or {}
end
local function use(uid, item, slot) return sam_monster_use_item(uid, item or 0, slot) or {} end

local a, b, wild, robot, goat, rat
local stage, ticksLeft, waitLevel, stages = 0, nil, false, nil
local waiting = nil   -- a ticket the current stage waits for

local function inv(uid) return sam_monster_get_inventory(uid) or { pockets = {}, worn = {} } end
local function pocket(uid, item) for _, it in ipairs(inv(uid).pockets) do if it.uid == item then return it end end end
local function named(uid, name) local n = 0 for _, it in ipairs(inv(uid).pockets) do if it.name == name then n = n + it.count end end return n end
local function put(uid, name, count, status, beatitude) return sam_add_item_to_container(uid, name, count or 1, status or 4, beatitude or 0) end
local function empty(uid) for _, it in ipairs(inv(uid).pockets) do sam_remove_item_from_container(uid, it.type, it.count) end end
local function spawnNear(name, r)
	local px, py = sam_get_position(sam_get_player_uid(0))
	for far = r or 2, 6 do
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }) do
			local uid = sam_spawn_monster(px + d[1] * far, py + d[2] * far, name)
			if uid then return uid end
		end
	end
end

local function setup()
	a, b, wild = spawnNear("human"), spawnNear("human"), spawnNear("goblin", 4)
	robot, goat = spawnNear("automaton"), spawnNear("goatman")
	check("five monsters spawn", a and b and wild and robot and goat)
	for _, m in ipairs({ a, b, robot, goat }) do check(m .. " follows player 0", sam_make_follower(0, m) == true) end
end

local function rows()
	for _, m in ipairs({ a, b, robot, goat }) do sam_remove_monster_effect(m, "ASLEEP") empty(m) end
	local plate, sword, helm = put(a, "STEEL_BREASTPIECE"), put(a, "IRON_SWORD"), put(a, "IRON_HELM", 1, 4, 2)
	check("steel breastpiece: the engine's armour, not the tooltip's", pocket(a, plate).ac == 4, pocket(a, plate).ac)
	check("armour has no attack", pocket(a, plate).attack == nil)
	check("a sword has attack and no ac", pocket(a, sword).attack ~= nil and pocket(a, sword).ac == nil, pocket(a, sword).attack)
	sam_monster_equip(a, "weapon", "IRON_SWORD", 0, 4, 1)
	check("a worn weapon has it too", inv(a).worn.weapon.attack == pocket(a, sword).attack, inv(a).worn.weapon.attack)

	check("a new pocket item is not kept", pocket(a, sword).keep == false, pocket(a, sword).keep)
	check("keep on", keep(a, sword, true).ok == true and pocket(a, sword).keep == true)
	check("keep twice is fine", keep(a, sword, true).ok == true)
	check("only that one", pocket(a, plate).keep == false)
	check("keep off", keep(a, sword, false).ok == true and pocket(a, sword).keep == false)
	check("a worn item: not_in_pockets", keep(a, inv(a).worn.weapon.uid, true).reason == "not_in_pockets")
	check("nothing: not_in_pockets", keep(a, 987654, true).reason == "not_in_pockets")
	check("a wild monster: no_ally", keep(wild, 1, true).reason == "no_ally")
	check("a player: no_monster", keep(sam_get_player_uid(0), 1, true).reason == "no_monster")
	sam_kill_monster(wild)

	keep(a, helm, true)
	check("a kept item can still be put on", (sam_monster_equip_item(a, "helmet", helm) or {}).ok == true)
	sam_monster_unequip_to_inventory(a, "helmet")
	check("equipping clears the mark", pocket(a, helm) and pocket(a, helm).keep == false)

	empty(a)
	local born = 0
	for _ = 1, 20 do
		for _ = 1, 10 do keep(a, put(a, "IRON_BOOTS"), true) end
		empty(a)
		for _ = 1, 10 do put(a, "IRON_BOOTS") end
		for _, it in ipairs(inv(a).pockets) do if it.keep ~= false then born = born + 1 end end
		empty(a)
	end
	check("200 items made after 200 marked ones were destroyed: none is kept", born == 0, born)
end

-- { scroll, its blessing, slot, target, its status and blessing before, after }
local READS = {
	{ "SCROLL_REPAIR", 0, "helmet", "IRON_HELM", 0, 0, 1, 0 },
	{ "SCROLL_REPAIR", 0, "helmet", "IRON_HELM", 1, 0, 3, 0 },
	{ "SCROLL_REPAIR", 1, "helmet", "IRON_HELM", 1, 0, 4, 0 },
	{ "SCROLL_REPAIR", 0, "helmet", "ARTIFACT_HELM", 1, 0, 2, 0 },
	{ "SCROLL_REPAIR", 0, "weapon", "BOOMERANG", 1, 0, 2, 0 },
	{ "SCROLL_REMOVECURSE", 0, "helmet", "IRON_HELM", 4, -2, 4, 0 },
	{ "SCROLL_ENCHANTARMOR", 0, "shoes", "IRON_BOOTS", 4, 0, 4, 1 },
	{ "SCROLL_ENCHANTARMOR", 2, "shoes", "IRON_BOOTS", 4, 1, 4, 4 },
	{ "SCROLL_ENCHANTWEAPON", 0, "weapon", "IRON_SWORD", 4, 0, 4, 1 },
	{ "SCROLL_ENCHANTWEAPON", 0, "gloves", "IRON_KNUCKLES", 4, 0, 4, 1 },
}
-- { scroll, its blessing, slot asked for, what is worn there, its status and blessing, the reason }
local REFUSED = {
	{ "SCROLL_REPAIR", 0, "helmet", "IRON_HELM", 4, 0, "wrong_target" },
	{ "SCROLL_REMOVECURSE", 0, "helmet", "IRON_HELM", 4, 0, "wrong_target" },
	{ "SCROLL_ENCHANTARMOR", 0, "ring", "RING_STRENGTH", 4, 0, "wrong_target" },
	{ "SCROLL_ENCHANTARMOR", 0, "weapon", "IRON_SWORD", 4, 0, "wrong_target" },
	{ "SCROLL_ENCHANTWEAPON", 0, "helmet", "IRON_HELM", 4, 0, "wrong_target" },
	{ "SCROLL_REPAIR", 0, "hat", nil, 0, 0, "bad_slot" },
	{ "SCROLL_REPAIR", 0, nil, nil, 0, 0, "bad_slot" },
	{ "SCROLL_REPAIR", -1, "helmet", "IRON_HELM", 1, 0, "cursed_scroll" },
	{ "SCROLL_LIGHT", 0, "helmet", "IRON_HELM", 1, 0, "unsupported" },
}
local function scrolls()
	for i, r in ipairs(READS) do
		empty(a)
		sam_monster_equip(a, r[3], r[4], r[6], r[5], 1)
		local s = put(a, r[1], 2, 4, r[2])
		local got = use(a, s, r[3])
		local it = inv(a).worn[r[3]] or {}
		check(i .. ": " .. r[1] .. " on " .. r[4], got.ok == true and it.status == r[7] and it.beatitude == r[8], tostring(got.reason) .. " " .. tostring(it.status) .. " " .. tostring(it.beatitude))
		check("   one scroll fewer", pocket(a, s) and pocket(a, s).count == 1, pocket(a, s) and pocket(a, s).count)
		if i == 1 then use(a, s, r[3]) check("   the last one is gone", pocket(a, s) == nil) end
	end
	for i, r in ipairs(REFUSED) do
		empty(a)
		if r[4] then sam_monster_equip(a, r[3], r[4], r[6], r[5], 1) end
		local s = put(a, r[1], 2, 4, r[2])
		local got = use(a, s, r[3])
		check("refused " .. i .. ": " .. r[1] .. " " .. r[7], got.reason == r[7] and pocket(a, s) and pocket(a, s).count == 2, got.reason)
	end
	empty(a)
	sam_monster_equip(a, "ring", "RING_STRENGTH", 0, 4, 1)
	sam_monster_unequip_to_inventory(a, "ring")
	empty(a)
	check("an empty slot: empty_slot", use(a, put(a, "SCROLL_REPAIR"), "ring").reason == "empty_slot")
	sam_set_monster_stat(a, "HP", 1)
	check("a healing potion still needs no slot", use(a, put(a, "POTION_HEALING")).ok == true)
	empty(a)
end

local BREAD = "food_bread"
local function bread()   -- every loaf in the two pockets and the backpack, and whether a uid is there twice
	local n, seen, twice = 0, {}, 0
	for _, list in ipairs({ inv(a).pockets, inv(b).pockets, sam_get_inventory(0) or {} }) do
		for _, it in ipairs(list) do
			if it.name == BREAD then n = n + it.count end
			if seen[it.uid] then twice = twice + 1 end
			seen[it.uid] = true
		end
	end
	return n, twice
end

local function moves()
	empty(a) empty(b)
	local helm, loaves = put(a, "IRON_HELM"), put(a, "FOOD_BREAD", 3)
	keep(a, helm, true)
	local r = move(a, b, helm)
	check("whole stack: same uid, gone from A, in B", r.ok and r.item_uid == helm and not pocket(a, helm) and pocket(b, helm) ~= nil, r.reason)
	check("and its mark went along", pocket(b, helm) and pocket(b, helm).keep == true)
	r = move(a, b, loaves, 1)
	check("one of three: two stay, one arrives", r.ok and named(a, BREAD) == 2 and named(b, BREAD) == 1 and r.item_uid ~= loaves and pocket(b, r.item_uid) ~= nil, r.reason)
	check("count 0 is the whole stack", move(a, b, loaves, 0).ok and named(a, BREAD) == 0 and named(b, BREAD) == 3)
	loaves = put(a, "FOOD_BREAD", 3)
	check("more than there are: bad_count", move(a, b, loaves, 4).reason == "bad_count")
	check("fewer than none: bad_count", move(a, b, loaves, -1).reason == "bad_count")
	check("same ally twice: same_ally", move(a, a, loaves).reason == "same_ally")
	check("to a player: no_ally", move(a, sam_get_player_uid(0), loaves).reason == "no_ally")
	check("something else: not_in_pockets", move(a, b, 987654).reason == "not_in_pockets")
	sam_monster_equip(a, "weapon", "IRON_SWORD", 0, 4, 1)
	check("a worn item: equipped", move(a, b, inv(a).worn.weapon.uid).reason == "equipped")
	check("half a loaf: bad_count, not the whole stack", move(a, b, loaves, 0.5).reason == "bad_count" and named(a, BREAD) == 3)
	for _ = #inv(b).pockets + 1, 10 do put(b, "IRON_BOOTS") end
	check("full pockets: pockets_full, nothing moved", move(a, b, loaves).reason == "pockets_full" and pocket(a, loaves).count == 3)
	check("nor a part of it", move(a, b, loaves, 1).reason == "pockets_full" and pocket(a, loaves).count == 3)
	empty(b)
	local t = sam_take_item_from_ally(0, a, loaves, 0) or {}
	check("busy while a take is out", t.ok and move(a, b, loaves).reason == "busy", t.reason)
	waiting = t.ticket
end

local left, total, bad, moved = 200, nil, 0, 0
local function shuffle()   -- one random move a tick
	if not total then
		empty(a) empty(b)
		put(a, "FOOD_BREAD", 12)
		total = bread()
	end
	local places = { a, b, false }   -- false: the backpack
	local from = places[math.random(3)]
	local to = places[math.random(3)]
	local list = {}
	for _, it in ipairs(from and inv(from).pockets or sam_get_inventory(0) or {}) do if it.name == BREAD then list[#list + 1] = it end end
	local it = list[math.random(math.max(1, #list))]
	if it and from ~= to then
		local count = math.random(3) == 1 and math.random(it.count) or 0
		local r
		if from and to then r = move(from, to, it.uid, count)
		elseif from then r = sam_take_item_from_ally(0, from, it.uid, count)
		else r = sam_give_item_to_ally(0, to, it.uid, count) end
		if r and r.ok then moved = moved + 1 end
	end
	local n, twice = bread()
	if n ~= total or twice > 0 then bad = bad + 1 end
	left = left - 1
	if left > 0 then stage = stage - 1 end   -- again next tick
end

local swords, potion, blade, dagger
local bladeOut, daggerOut = false, false   -- seen in the goatman's hand, or gone from its pockets
local function guards()
	local n, twice = bread()
	check("200 random moves: the total count never changed", bad == 0 and n == total and moved > 50, bad .. " bad, " .. moved .. " moved, " .. n .. " of " .. tostring(total))
	check("no uid is in two places", twice == 0)
	empty(robot) empty(goat)
	swords = { put(robot, "IRON_SWORD"), put(robot, "IRON_SWORD") }
	potion = put(goat, "POTION_HEALING")
	sam_monster_equip(goat, "weapon", "IRON_SWORD", 0, 4, 1)   -- an empty hand: it looks for a weapon
	sam_monster_unequip_to_inventory(goat, "weapon")
	sam_remove_item_from_container(goat, sam_item_id("IRON_SWORD"), 1)
	blade, dagger = put(goat, "IRON_MACE"), put(goat, "IRON_DAGGER")
	keep(goat, blade, true)
	keep(goat, dagger, true)
	for _, s in ipairs(swords) do keep(robot, s, true) end
	keep(goat, potion, true)
	local x, y = sam_get_position(goat)
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		rat = rat or sam_spawn_monster(x + d[1], y + d[2], "rat")
	end
	check("something for the goatman to fight", rat ~= nil)
	if rat then sam_set_monster_stat(rat, "MAXHP", 9000) sam_set_monster_stat(rat, "HP", 9000) end
end
local function fight()   -- run every tick while the guards are tested
	if rat then sam_apply_monster_effect(rat, "PARALYZED", 100) end
	if goat and rat then
		sam_set_monster_stat(goat, "HP", math.floor((sam_get_monster_stat(goat, "MAXHP") or 100) / 2))
		if sam_get_monster_target_uid(goat) ~= rat then sam_set_monster_target_uid(goat, rat) end
		if blade and not pocket(goat, blade) then bladeOut = true end
		if dagger and not pocket(goat, dagger) then daggerOut = true end
	end
end
local function both() return pocket(robot, swords[1]) ~= nil and pocket(robot, swords[2]) ~= nil end
local function guarded()
	check("marked swords are not melted", both() and named(robot, "iron_sword") == 2 and pocket(robot, swords[1]).status == 4, named(robot, "iron_sword"))
	check("a marked potion is not thrown", pocket(goat, potion) ~= nil)
	for _, s in ipairs(swords) do keep(robot, s, false) end
	keep(goat, potion, false)
	check("a marked mace is not taken in hand", not bladeOut and pocket(goat, blade) ~= nil)
	check("a marked dagger stays in the pockets", not daggerOut and pocket(goat, dagger) ~= nil)
	keep(goat, blade, false)
	keep(goat, dagger, false)
end
local function controls()
	check("CONTROL: unmarked swords are melted", not both() or pocket(robot, swords[1]).status < 4 or pocket(robot, swords[2]).status < 4)
	check("CONTROL: an unmarked potion is thrown", pocket(goat, potion) == nil)
	check("CONTROL: an unmarked mace is taken in hand", bladeOut)
	check("CONTROL: an unmarked dagger is used", daggerOut)
	sam_kill_monster(rat) sam_kill_monster(robot) sam_kill_monster(goat)
	rat, goat = nil, nil
	empty(a) empty(b)
	keep(b, put(b, "STEEL_HELM", 1, 4, 3), true)
	put(b, "STEEL_BOOTS", 1, 4, 3)
end
local tries, caster = 0, nil
local function turn()   -- the goblin casts at B until B is something else
	tries = tries + 1
	if not sam_get_position(b) or tries > 40 then return end
	local x, y = sam_get_position(b)
	if caster and not sam_get_position(caster) then caster = nil end   -- it died: another
	for _, r in ipairs({ 2, 1 }) do for _, d in ipairs({ { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r } }) do   -- two tiles off: the bolt starts in front of it
		if not caster and sam_line_of_sight(x, y, x + d[1], y + d[2]) then caster = sam_spawn_monster(x + d[1], y + d[2], "goblin") end
	end end
	if not caster then return end
	stage = stage - 1
	sam_set_position(b, x, y)   -- the middle of its tile: that is where the goblin aims
	for _, m in ipairs({ caster, b }) do sam_apply_monster_effect(m, "PARALYZED", 60) end
	sam_monster_face(caster, math.floor(x), math.floor(y))
	sam_monster_cast_spell(caster, "pockettest:turn")
end
local function turned()
	local helm, boots, new
	for _, uid in ipairs(sam_get_nearby_entities(0, 30) or {}) do
		for _, it in ipairs(uid ~= a and sam_get_follower_leader(uid) == 0 and inv(uid).pockets or {}) do
			if it.name == "steel_helm" then helm, new = it, uid end
			if it.name == "steel_boots" then boots = it end
		end
	end
	check("B was polymorphed and still follows", new ~= nil and new ~= b, tostring(b) .. " -> " .. tostring(new) .. ", " .. tries .. " casts")
	check("the mark survives a polymorph", helm and helm.keep == true, helm and helm.keep)
	check("and an unmarked item stays unmarked", boots == nil or boots.keep == false, boots and boots.keep)
	if new then sam_kill_monster(new) end
	if caster then sam_kill_monster(caster) end
	keep(a, put(a, "IRON_HELM", 1, 4, 3), true)
	put(a, "IRON_BOOTS")
	waitLevel = true
	sam_travel_to_level(1)
end

local function newFloor()
	local helm, boots
	for _, uid in ipairs(sam_get_nearby_entities(0, 20) or {}) do
		if sam_get_follower_leader(uid) == 0 then
			for _, it in ipairs(inv(uid).pockets) do
				if it.name == "iron_helm" and it.beatitude == 3 then helm = it end
				if it.name == "iron_boots" then boots = it end
			end
		end
	end
	check("a marked item survives a floor change", helm and helm.keep == true, helm and helm.keep)
	check("and an unmarked one stays unmarked", boots and boots.keep == false, boots and boots.keep)
end

local function finish()
	sam_log(string.format("POCKET RESULT: %d passed, %d FAILED", pass, fail))
	stages = {}
	sam_test_done(pass, fail)
end

stages = { { setup, 50 }, { rows, 1 }, { scrolls, 1 }, { moves, 5 }, { shuffle, 1 }, { guards, 1500 }, { guarded, 1500 }, { controls, 5 }, { turn, 25 }, { turned }, { newFloor, 1 }, { finish } }

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and stage == 0 then stage, ticksLeft = 1, 50
	elseif e.name == "game.on_level_entered" and e.player == 0 and waitLevel then waitLevel, ticksLeft = false, 50
	elseif (e.name == "item.on_ally_transfer_done" or e.name == "item.on_ally_transfer_failed") and e.ticket == waiting then waiting = nil end
end

function on_tick()
	if stage == 0 or not stages[stage] or waitLevel then return end
	if goat and rat then fight() end
	if ticksLeft then
		ticksLeft = ticksLeft - 1
		if ticksLeft > 0 then return end
		ticksLeft = nil
	end
	if waiting then return end
	local s = stages[stage]
	stage = stage + 1
	ticksLeft = s[2]
	local ok, err = pcall(s[1])
	if not ok then check("stage " .. stage - 1 .. " ran", false, err) end
end
