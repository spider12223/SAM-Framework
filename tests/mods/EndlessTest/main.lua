-- Plays examples/EndlessMode. The seed picks the part, so that they can run side by side:
--   run_mod_test.sh EndlessTest,EndlessMode --probe hands --seed 1 --reload 2600   floors 35 to 41, and a save made below
--   ... --seed 2   floors 47 to 56      ... --seed 3   floors 57 to 66      ... --seed 4   67 to 72, then 249 and 250
--   ... --seed 5   finishing the run at floor 35 instead
local PART = sam_get_seed and sam_get_seed() or 0
local RUNS = { { 35, 41 }, { 47, 56 }, { 57, 66 }, { 67, 72 }, { 35, 35 } }
local NAMES = { "The Mines", "The Mines", "The Mines", "The Mines", "", "The Swamp", "The Swamp", "The Swamp", "The Swamp", "", "The Labyrinth", "The Labyrinth", "The Labyrinth", "The Labyrinth", "",
	"The Ruins", "The Ruins", "The Ruins", "The Ruins", "Boss", "Hell", "Hell", "Hell", "Hell Boss", "", "Caves", "Caves", "Caves", "Caves", "", "Citadel", "Citadel", "Citadel", "Citadel", "" }
local FILES = { [5] = "minetoswamp", [10] = "swamptolabyrinth", [15] = "labyrinthtoruins", [20] = "boss", [24] = "hellboss", [25] = "hamlet", [30] = "cavestocitadel", [35] = "sanctum" }
for i = 1, 35 do FILES[i] = FILES[i] or ({ "mine", "swamp", "labyrinth", "ruins", "hell", "caves", "citadel" })[math.ceil(i / 5)] end

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function hands(...) for _, s in ipairs({ ... }) do sam_log("HANDS " .. s) end end
local function here() return sam_get_level_info() end
local function me() return sam_get_player_uid(0) end
local function all(kind) return sam_find_entities(here().width / 2, here().height / 2, here().width + here().height, kind) end
local function done() sam_log(string.format("ENDLESS RESULT: %d passed, %d FAILED", pass, fail)); sam_test_done(pass, fail) end

local plain, seen, asked, escaped, clicked, tries = nil, nil, 0, false, 0, 0
local stop, side = 0, 0

local function any_open() for _, uid in ipairs(all("portal")) do if sam_is_visible(uid) then return true end end end

-- Brings a way out to the player and presses Use, from another side every time. (The Sanctum and Baphomet's floor allow no
-- teleporting, and a ladder can have a door in front of it, so going to it is the harder way round.)
local function leave()
	local px, py = sam_get_position(me())
	for _, kind in ipairs({ "ladder", "portal" }) do
		for _, uid in ipairs(all(kind)) do
			-- a boss's portal opens by an orb on a pedestal, or a boss who dies in his own time: the game's own doing on any
			-- floor, so it is only waited for a while here
			if tries > 30 and kind == "portal" and not any_open() then sam_set_visible(uid, true); sam_log("  opened by the test") end
			if sam_is_visible(uid) then
				for _ = 1, 4 do
					side = side % 4 + 1
					local d = ({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } })[side]
					if sam_can_stand(me(), px + d[1], py + d[2]) then
						sam_set_position(uid, px + d[1], py + d[2])
						sam_set_facing(0, math.atan(d[2], d[1]))
						sam_press_input(0, "Use", 40)
						return true
					end
				end
			end
		end
	end
	return false
end

local function arrive()
	local at, n = here(), (here().floor - 1) % 35 + 1
	local by = 1 + math.max(0, at.floor - 35) * 0.05
	sam_set_damage_immune(me(), true)
	tries, asked, escaped, side = 0, 0, false, 0
	-- the game saves on arrival, so what the continued run needs is stored a floor early
	if PART == 1 then sam_world_save("plain", { plain = plain, pass = pass, fail = fail, floor = at.floor + 1 }) end
	local mobs = #all("monster")
	check("floor " .. at.floor .. ": " .. FILES[n], (at.map == FILES[n] or at.floor <= 35 and at.map == "") and at.name:find(NAMES[n], 1, true) ~= nil, at.map .. ", " .. at.name)
	if n % 5 ~= 0 or n >= 20 and n ~= 30 then check("floor " .. at.floor .. ": somebody lives here", mobs > 0, mobs) end   -- not between two regions
	if n == 20 then   -- his portal needs the orb he drops (an "ornament" in the Christmas theme), on every one of his floors
		local orb
		for _, uid in ipairs(all("monster")) do
			for _, it in ipairs(sam_get_container_items(uid) or {}) do if it.name == "purple mystic orb" or it.name == "purple ornament" then orb = it.name end end
		end
		check("floor " .. at.floor .. ": Herx carries the orb that opens his portal", orb ~= nil, orb)
	end
	-- a rat nobody but the mod has touched
	local x, y = sam_get_position(me())
	for dx = -2, 2 do for dy = -2, 2 do
		if not seen and sam_is_spawnable(math.floor(x) + dx, math.floor(y) + dy) then seen = sam_spawn_monster(math.floor(x) + dx, math.floor(y) + dy, "rat") end
	end end
	local health = seen and sam_get_monster_stat(seen, "MAXHP")
	check("floor " .. at.floor .. ": " .. by .. " times as strong", health and math.abs(health - math.floor(plain * by)) <= 1, tostring(health) .. " / " .. plain)
	seen = nil
	for _, uid in ipairs(all("monster")) do if sam_is_enemy(uid, me()) then sam_kill_monster(uid) end end
end

local function step()   -- twice a second of game time, once arrived
	local at = here()
	tries = tries + 1
	if PART == 1 and at.floor == stop then return end   -- --reload comes
	if at.floor == stop and PART ~= 5 and not (at.floor == 72) then return done() end
	if at.floor == 72 then return sam_travel_to_map("mine", { floor = 249 }) end
	if asked == 0 then
		for _, uid in ipairs(all("monster")) do if sam_is_enemy(uid, me()) then sam_kill_monster(uid) end end   -- what a boss leaves behind
		if tries % 6 == 2 and not leave() and tries > 40 then check("floor " .. at.floor .. ": a way out", false, #all("ladder") .. " ladders, " .. #all("portal") .. " portals, " .. #all("monster") .. " left"); done() end
		if tries > 80 then check("floor " .. at.floor .. ": the way out leads on", false, "stuck"); done() end
	end
end

local clock, arrivedAt = 0, nil
function on_event(e)
	if e.name == "game.on_game_start" then
		clock, arrivedAt = 0, nil
		if not RUNS[PART] then check("the seed names a part", false, PART); return done() end
		sam_set_timer("begin", 60, function()
			local saved = sam_world_load("plain")
			if saved then   -- continued below
				plain, pass, fail, stop = saved.plain, saved.pass, saved.fail, 43
				check("continued on floor " .. saved.floor, here().floor == saved.floor and here().map == FILES[(saved.floor - 1) % 35 + 1], here().floor .. " " .. here().map)
				PART = 2
				arrivedAt = clock
				return
			end
			local x, y = sam_get_position(me())
			for dx = -2, 2 do for dy = -2, 2 do
				if not plain and sam_is_spawnable(math.floor(x) + dx, math.floor(y) + dy) then
					plain = sam_get_monster_stat(sam_spawn_monster(math.floor(x) + dx, math.floor(y) + dy, "rat"), "MAXHP")
				end
			end end
			local first = RUNS[PART][1]
			stop = RUNS[PART][2]
			if first == 35 then sam_travel_to_level(35) else sam_travel_to_map(FILES[(first - 1) % 35 + 1], { floor = first }) end
		end)
	elseif e.name == "game.on_level_entered" and e.player == 0 and plain then
		sam_set_game_speed(3)
		arrivedAt = clock + 50
		if e.floor == 249 then stop = -1 end
		if stop == -1 and e.floor == 250 then
			if clicked == "again" then check("from the deepest floor to another as deep", true); return done() end
			clicked = "again"
		end
	elseif e.name == "player.on_before_exit" and e.kind == "victory" and asked == 0 then
		asked = 1   -- the mod asks: Escape once, then press again and answer
		sam_set_game_speed(1)
		if not escaped then
			escaped = true
			hands("escape")
			sam_set_timer("again", 40, function() sam_set_game_speed(1); asked = 2; check("floor " .. here().floor .. ": Escape: still here", true); leave() end)
		end
	elseif e.name == "player.on_before_exit" and e.kind == "victory" and asked == 2 then
		asked = 3
		local x, y = sam_get_exit_position()
		local uid = all("portal")[1]
		check("floor " .. here().floor .. ": a mod can find the last portal", x ~= nil and sam_get_entity_type(uid) == "portal", tostring(x) .. " " .. tostring(y))
		hands("over button end/" .. (PART == 5 and "finish" or "deeper"), "left")
		if PART == 5 then sam_set_timer("finish", 60, function() asked = 4; leave() end) end
	elseif e.name == "game.on_game_end" then
		check("finishing is the game's own win", PART == 5 and asked == 4 and e.won == 1 and e.floor_reached == 35, e.won)
		done()
	end
end
function on_tick()
	clock = clock + 1
	if not arrivedAt or clock < arrivedAt then return end
	if clock == arrivedAt then arrive() elseif (clock - arrivedAt) % 25 == 0 then step() end
end
