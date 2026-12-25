-- Town Hub: a way to town on every floor, and two ways back. Host only; everybody travels together.
-- The town is one of the game's own maps, so there is no map in this folder. Put yours in maps/ and name it here.
local TOWN = "hamlet"

-- An exit on a free tile beside the party's leader. `n` picks another side for the second one.
local function exit_beside(n, opts)
	local me = sam_get_player_uid(0)
	local px, py = sam_get_position(me)
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }) do
		if sam_can_stand(me, px + d[1], py + d[2]) then
			n = n - 1
			if n == 0 then return sam_spawn_exit(math.floor(px) + d[1], math.floor(py) + d[2], opts) end
		end
	end
	sam_log("no room for an exit beside the player")
end

-- Where the party goes back to: the deepest floor so far, with the rooms it had.
local function deepest()
	return { floor = sam_world_load("floor") or 1, secret = sam_world_load("secret") or false, seed = sam_world_load("seed") or 0 }
end

local function in_town(here)
	sam_set_map_flag("no_digging")
	sam_set_map_flag("no_hunger")
	local x, y, all = here.width / 2, here.height / 2, here.width + here.height
	for _, uid in ipairs(sam_find_entities(x, y, all, "monster")) do sam_set_monster_allegiance(uid, "peaceful") end
	for _, uid in ipairs(sam_find_entities(x, y, all, "chest")) do sam_set_chest_stash(uid) end
	if sam_world_load("been_here") then   -- the town is made anew each visit: what lies about is only there once
		for _, uid in ipairs(sam_find_entities(x, y, all, "item")) do sam_remove_entity(uid) end
	end
	sam_world_save("been_here", true)

	local back = deepest()
	back.label = "Back to floor " .. back.floor
	exit_beside(1, back)
	if back.floor > 1 then
		exit_beside(2, { floor = 1, seed = sam_world_load("first_seed") or 0, look = "portal", label = "To the first floor" })
	end
	for p = 0, 3 do
		if sam_get_player_uid(p) then sam_message(p, "Welcome to town. Any chest here is your stash.") end
	end
end

local function in_dungeon(here)
	if here.floor == 1 and not here.secret then sam_world_save("first_seed", sam_get_map_seed()) end
	if here.floor >= (sam_world_load("floor") or 0) then
		sam_world_save("floor", here.floor)
		sam_world_save("secret", here.secret)
		sam_world_save("seed", sam_get_map_seed())
	end
	exit_beside(1, { map = TOWN, label = "Go to town" })
end

local function arrived()
	local here = sam_get_level_info()
	if here.map == TOWN then in_town(here)
	elseif here.map == "" and here.floor >= 1 then in_dungeon(here) end   -- not another mod's map, nor the start
end

function on_event(e)
	-- on_game_start as well, for a run continued from a save. Half a second, so everybody is standing where they arrived.
	if (e.name == "game.on_level_entered" or e.name == "game.on_game_start") and e.player == 0 then
		sam_set_timer("townhub", 25, arrived)
	elseif e.name == "player.on_before_exit" and e.map == TOWN and e.kind ~= "mod" then
		-- The town's own way out leads further down. Here it leads back to the dungeon too.
		e.message = ""
		local back = deepest()
		sam_travel_to_level(back.floor, back)
		return false
	end
end
