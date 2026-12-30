-- Plays examples/WaveArena. Seed 1: the canyon, all 40 waves and the way out. Seed 2: the temple, and a save made there.
--   run_mod_test.sh WaveArenaTest,WaveArena --class wavetest:knight --probe hands --seed 1
--   ... --seed 2 --reload 1500
local MAP = sam_get_seed() == 2 and "arena_temple" or "arena_canyon"
local BOSSES = { ["Old Boulderback"] = 10, ["Karrak the Horned"] = 20, ["The Jade Colossus"] = 30, ["The Arena's Heart"] = 40 }
local pass, fail, clock, begun, met, hurt, shops, fought = 0, 0, 0, nil, {}, {}, 0, 0
local continued, last, quiet = false, 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function me() return sam_get_player_uid(0) end
local function all(kind) return sam_find_entities(12, 12, 40, kind) end
local function done() sam_test_done(pass, fail) end

-- Ironclad: 3 worn is not the second bonus, 4 worn is +6 constitution. The helm goes on the way a player puts it on.
local function sets()
	local function bonus() return sam_get_effective_stat(me(), "CON") - sam_get_stat(0, "CON") end
	check("three pieces: not the second bonus", bonus() == 0, bonus())
	sam_open_window("inventory")
	for _, it in ipairs(sam_get_inventory(0)) do
		if it.name:lower():find("helm") then for _, step in ipairs({ "wait", "wait", "over item " .. it.uid, "wait", "wait", "right hold", "wait", "wait", "wait", "over menu Wear", "right release" }) do sam_log("HANDS " .. step) end end
	end
	sam_set_timer("four", 200, function()
		sam_open_window(nil)
		check("the helm is on", sam_get_equipped_item(0, "HELMET") == "IRON_HELM", sam_get_equipped_item(0, "HELMET"))
		check("four pieces: there it is", bonus() == 6, bonus())
		sam_set_game_speed(8)
	end)
end

local function painted()
	local wall, l = sam_get_tile(0, 0).wall, sam_get_level_info()
	check("the arena has walls of its own", wall == sam_tile_id("wavearena:" .. MAP:sub(7) .. "_wall"), wall)
	check("and a sky of its own", l.skybox == sam_tile_id("wavearena:" .. MAP:sub(7) .. "_sky"), l.skybox)
	sam_set_damage_immune(me(), true)      -- a new floor, a new body
	check("the player stands on the floor", sam_can_stand(me(), 12, 12))
	if MAP == "arena_temple" then check("the pool is water", sam_get_tile(3, 12).water) end
end

function on_event(e)
	if e.name == "game.on_game_start" then
		sam_set_damage_immune(me(), true)
		if sam_get_level_info().map == MAP then
			continued, begun = true, nil
			sam_set_timer("back", 100, function()
				check("the save continues in the arena", sam_get_level_info().map == MAP)
				painted()
				done()
			end)
		else sam_set_timer("pick", 120, function() sam_log("HANDS over button arenas/" .. MAP); sam_log("HANDS left") end) end
	elseif e.name == "game.on_level_entered" and sam_get_level_info().map == MAP and not begun and not continued then
		begun = clock + 100
	elseif e.name == "game.on_level_entered" and begun and sam_get_level_info().map == "" then
		check("the way out leads to the dungeon", sam_get_floor() == 1, sam_get_floor())
		done()
	elseif e.name == "world.on_shop_stocked" then shops = shops + 1
	elseif e.name == "on_monster_died" then fought = fought + 1 end
end

function on_tick()
	clock = clock + 1
	if not begun or clock < begun or sam_get_level_info().map ~= MAP then return end
	if clock == begun then
		painted()
		if MAP == "arena_temple" then begun = nil; return end      -- --reload comes
		sets()
	end
	if (clock - begun) % 40 ~= 0 then return end
	if fought ~= quiet then quiet, last = fought, clock end
	if clock - last > 4000 then      -- a merchant's rest is 1600
		for _, uid in ipairs(all("monster")) do sam_log("  still here: " .. sam_get_monster_name(uid) .. ", " .. sam_get_hp(uid) .. " health, an enemy: " .. tostring(sam_is_enemy(uid, me()))) end
		check("the waves go on", false, fought .. " fought")
		return done()
	end
	for _, uid in ipairs(all("monster")) do
		local name = sam_get_monster_name(uid)
		if BOSSES[name] and not hurt[uid] then
			met[name], hurt[uid] = true, clock
			sam_set_monster_stat(uid, "HP", sam_get_monster_stat(uid, "MAXHP") // 2)
		elseif hurt[uid] and clock - hurt[uid] < 80 then
			if clock - hurt[uid] == 40 then check(name .. " calls for help", #all("monster") >= 3, #all("monster")) end
		elseif sam_is_enemy(uid, me()) then sam_kill_monster(uid) end
	end
	for _, uid in ipairs(all("portal")) do
		if not met.out and sam_is_visible(uid) then
			met.out = true
			sam_set_game_speed(1)
			local n = 0
			for name in pairs(BOSSES) do if met[name] then n = n + 1 end end
			check("all four bosses came", n == 4, n)
			check("a merchant after every fifth wave but the last", shops >= 7, shops)
			check("and a lot of monsters", fought > 200, fought)
			local px, py = sam_get_position(me())
			local x, y = sam_get_position(uid)
			sam_set_facing(0, math.atan(y - py, x - px))
			sam_set_timer("leave", 20, function() sam_press_input(0, "Use", 70) end)
		end
	end
end
