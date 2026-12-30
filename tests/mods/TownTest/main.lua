-- Town Test: go to a town by name, come back to the very same floor, and continue a save made in town.
--
--   tools/run_mod_test.sh TownTest --floor 1 --reload 1500 --timeout 150

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local TOWN = "minetown"
local phase, tick, started = nil, 0, 0
local exit, refuse, asked = nil, false, {}
local layout1, seed1, layoutTown, goblin, townsman

local function here() return sam_get_level_info() end
-- One number for the whole floor's walls and floor tiles.
local function layout()
	local l, h = here(), 7
	for y = 0, l.height - 1 do for x = 0, l.width - 1 do
		local t = sam_get_tile(x, y)
		h = (h * 31 + t.wall * 1009 + t.floor) % 2147483647
	end end
	return h
end
local function me() return sam_get_player_uid(0) end
-- A free tile beside the player (n steps away in a straight line), and the player turned to face it.
local function beside(n)
	local px, py = sam_get_position(me())
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		local free = true
		for i = 1, n do free = free and sam_can_stand(me(), px + d[1] * i, py + d[2] * i) end
		if free then sam_set_facing(0, math.atan(d[2], d[1])); return math.floor(px) + d[1] * n, math.floor(py) + d[2] * n end
	end
end
local function go(p) phase, tick = p, 0 end
local function makeExit(opts)
	local x, y = beside(1)
	exit = x and sam_spawn_exit(x, y, opts)
	check("an exit can be made beside the player", exit ~= nil, exit)
	asked = {}
end

local function refusals()
	check("a map nobody has is refused", sam_travel_to_map("no_such_map") == false)
	check("a path out of the maps folder is refused", sam_travel_to_map("../mods/x") == false)
	check("a floor past 100 is refused", sam_travel_to_map(TOWN, { floor = 500 }) == false)
	check("a floor of the wrong kind is refused", sam_travel_to_map(TOWN, { floor = "two" }) == false)
	check("a floor below 0 is refused", sam_travel_to_level(-1) == false)
	local x, y = beside(1)
	check("an exit to a map nobody has is refused", sam_spawn_exit(x, y, { map = "no_such_map" }) == nil)
	check("an exit with an unknown look is refused", sam_spawn_exit(x, y, { look = "banana" }) == nil)
	check("an exit off the map is refused", sam_spawn_exit(-3, 2) == nil)
	check("an exit inside a wall is refused", sam_spawn_exit(0, 0) == nil)
	check("a rule nobody has is refused", sam_set_map_flag("no_fun") == false)
	check("a count is not a rule a script can set", sam_set_map_flag("perimeter_gap") == false)
	check("a uid that is no creature is refused", sam_set_monster_allegiance(me(), "peaceful") == false)
end

local function rules()
	local before = sam_get_map_flags()
	check("before: digging is allowed", before.no_digging == false)
	check("a rule can be set", sam_set_map_flag("no_digging") == true)
	sam_set_map_flag("no_hunger", true)
	local now = sam_get_map_flags()
	check("and reads back", now.no_digging == true and now.no_hunger == true)
	local others = true
	for k, v in pairs(before) do if k ~= "no_digging" and k ~= "no_hunger" and now[k] ~= v then others = k end end
	check("the other rules are as they were", others == true, others)
	sam_set_map_flag("no_hunger", 0)
	check("0 turns a rule off, in Lua too", sam_get_map_flags().no_hunger == false and sam_get_map_flags().no_digging == true)
end

local function creatures()
	local x, y = beside(2)
	goblin = sam_spawn_monster(x, y, "goblin")
	check("before: a goblin is an enemy", goblin and sam_is_enemy(goblin, me()) == true, goblin)
	check("an unknown word is refused", sam_set_monster_allegiance(goblin, "friendly") == false)
	check("a creature can be made peaceful", sam_set_monster_allegiance(goblin, "peaceful") == true)
	check("then neither side is the other's enemy", sam_is_enemy(goblin, me()) == false and sam_is_enemy(me(), goblin) == false)
	sam_set_monster_allegiance(goblin, "hostile")
	check("hostile", sam_is_enemy(goblin, me()) == true)
	sam_set_monster_allegiance(goblin, "default")
	check("default gives the goblin its own mind back", sam_is_enemy(goblin, me()) == true)
	sam_set_damage_immune(me(), true)
end

function on_event(e)
	if e.name == "game.on_game_start" then
		started = started + 1
		if started == 2 and phase == "town" then go("continued") end
	elseif e.name == "game.on_level_entered" then
		if phase == nil and e.floor == 1 then go("floor1")
		elseif phase == "leaving" then go("town")
		elseif phase == "going back" then go("back")
		elseif phase == "again" then go("same floor")
		elseif phase == "zero" then go("floor 0") end
	elseif e.name == "player.on_before_exit" then
		asked[#asked + 1] = e
		if refuse then e.message = "The gate is shut."; return false end
	end
end

-- An exit wants Use HELD, as every way off a floor does, on what is lit up in front of the player.
local function pressing() if tick % 100 == 10 then sam_press_input(0, "Use", 70) end end

function on_tick()
	if phase == nil then return end
	tick = tick + 1
	if phase == "floor1" and tick == 40 then
		check("the game's own floor has no map name", here().map == "", here().map)
		layout1, seed1 = layout(), sam_get_map_seed()
		refusals()
		rules()
		creatures()
	elseif phase == "floor1" and tick == 290 then
		sam_set_monster_target_uid(goblin, me())
		check("the goblin, itself again, is after the player", sam_get_monster_target_uid(goblin) == me(), sam_get_monster_target_uid(goblin))
		sam_set_monster_allegiance(goblin, "peaceful")
		check("made peaceful, it lets go at once", sam_get_monster_target_uid(goblin) == 0, sam_get_monster_target_uid(goblin))
	elseif phase == "floor1" and tick == 540 then
		check("and five seconds later it still has nobody", sam_get_monster_target_uid(goblin) == 0, sam_get_monster_target_uid(goblin))
		check("nobody has gone anywhere yet", here().floor == 1 and here().map == "", here().floor)
		sam_remove_entity(goblin)
		sam_world_save("marker", 7)
		makeExit({ map = TOWN, label = "Go to town" })
		refuse = true
		go("shut")
	elseif phase == "shut" then
		if #asked == 0 and tick < 500 then return pressing() end
		if #asked > 0 and tick < 60 then return end
		local e = asked[1] or {}
		check("the exit asks the mod first", e.exit_uid == exit and e.kind == "mod" and e.player == 0, tostring(e.exit_uid) .. " " .. tostring(e.kind))
		check("and says where it leads", e.to_map == TOWN and e.to_floor == -1 and e.map == "" and e.floor == 1, tostring(e.to_map) .. " " .. tostring(e.to_floor))
		check("refused, the party stays", here().map == "" and here().floor == 1, here().map)
		refuse = false
		go("leaving")
	elseif phase == "leaving" then
		if tick > 500 then check("the exit opens", false); return sam_test_done(pass, fail) end
		pressing()
	elseif phase == "town" and tick == 40 then
		check("the exit led to the town", here().map == TOWN, here().map)
		check("on the same floor number", here().floor == 1, here().floor)
		check("which is a different place", layout() ~= layout1)
		check("the rules of the floor behind stayed there", sam_get_map_flags().no_digging == false)
		layoutTown = layout()
	elseif phase == "town" and tick > 1500 then
		check("the save is continued", false)
		sam_test_done(pass, fail)
	elseif phase == "continued" and tick == 40 then
		check("a save made in the town continues in the town", here().map == TOWN and layout() == layoutTown, here().map .. " floor " .. here().floor)
		check("with the mod's own numbers", sam_world_load("marker") == 7, sam_world_load("marker"))
		makeExit({ floor = 1, seed = seed1, look = "portal" })
		go("going back")
	elseif phase == "going back" then
		if tick > 500 then check("the way back opens", false); return sam_test_done(pass, fail) end
		pressing()
	elseif phase == "back" and tick == 40 then
		check("back on floor 1, with no map name", here().floor == 1 and here().map == "", here().floor)
		check("the exit said its floor", asked[1] and asked[1].to_floor == 1 and asked[1].to_map == "" and asked[1].map == TOWN, asked[1] and asked[1].to_floor)
		check("the same seed gives the same floor", layout() == layout1 and sam_get_map_seed() == seed1, sam_get_map_seed())
		check("the same floor can be made anew", sam_travel_to_level(1, { seed = seed1 + 1 }) == true)
		check("a second trip in the same breath is refused", sam_travel_to_map(TOWN) == false)
		go("again")
	elseif phase == "same floor" and tick == 40 then
		check("another seed gives another floor", here().floor == 1 and layout() ~= layout1, here().floor)
		sam_travel_to_level(0)
		go("zero")
	elseif phase == "floor 0" and tick == 40 then
		check("floor 0 can be reached again", here().floor == 0, here().floor)
		sam_log(string.format("TOWN RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	elseif (phase == "again" or phase == "zero") and tick > 500 then
		check("the trip happens", false, phase)
		sam_test_done(pass, fail)
	end
end
