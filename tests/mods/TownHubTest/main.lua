-- Plays examples/TownHub with the Use key: floor 1, floor 2, to town, back, to town again, and out by the town's own portal.
--
--   tools/run_mod_test.sh TownHub,TownHubTest --floor 2 --timeout 120

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local step, tick, floor2, items, own = 0, 0, nil, nil, nil
local function here() return sam_get_level_info() end
local function near(radius, kind)
	local x, y = sam_get_position(sam_get_player_uid(0))
	return sam_find_entities(math.floor(x), math.floor(y), radius, kind)
end
local function everywhere(kind) return sam_find_entities(here().width / 2, here().height / 2, here().width + here().height, kind) end
-- The exits the mod made: a portal of the kind the level editor places, within reach.
local function exits() return near(2, "portal") end
local using = nil
local function use(uid)
	using = uid   -- pressed again every two seconds until the party has gone
	local me = sam_get_player_uid(0)
	local px, py = sam_get_position(me)
	local x, y = sam_get_position(uid)
	sam_set_damage_immune(me, true)
	sam_set_facing(0, math.atan(y - py, x - px))
	sam_press_input(0, "Use", 70)
end

local function town(visit)
	local me, enemies, shops = sam_get_player_uid(0), 0, 0
	for _, uid in ipairs(everywhere("monster")) do
		if sam_is_enemy(uid, me) or sam_is_enemy(me, uid) then enemies = enemies + 1 end
		if sam_get_monster_type(uid) == "shopkeeper" then shops = shops + 1 end
	end
	check(visit .. ": this is the town, on the floor's number", here().map == "hamlet" and here().floor == 2, here().map .. " " .. here().floor)
	check(visit .. ": there are shops and no enemies", shops > 3 and enemies == 0, shops .. " shops, " .. enemies .. " enemies")
	check(visit .. ": nobody digs and nobody gets hungry", sam_get_map_flags().no_digging and sam_get_map_flags().no_hunger)
	check(visit .. ": two ways back", #exits() == 2, #exits())
end

local steps = {
	function()   -- floor 1, then the runner goes on to floor 2 by itself
		check("floor 2 has a way to town beside the player", here().floor == 2 and #exits() == 1, here().floor .. " " .. #exits())
		floor2 = sam_get_map_seed()
		use(exits()[1])
	end,
	function()
		town("first visit")
		items = #everywhere("item")
		check("first visit: things lie about", items > 0, items)
		use(exits()[1])
	end,
	function()
		check("the way back leads to the same floor 2", here().floor == 2 and here().map == "" and sam_get_map_seed() == floor2, here().floor .. " " .. sam_get_map_seed())
		use(exits()[1])
	end,
	function()
		town("second visit")
		check("second visit: and nothing lies about", #everywhere("item") == 0, #everywhere("item"))
		local mods = {}   -- the town's own way out is the one the mod did not make: go and stand by it
		for _, uid in ipairs(exits()) do mods[uid] = true end
		for _, uid in ipairs(everywhere("portal")) do if not mods[uid] then own = uid end end
		if not own then return end
		local x, y = sam_get_position(own)
		for _, uid in ipairs(sam_find_entities(x, y, 1.5, "monster")) do sam_remove_entity(uid) end   -- a townsperson stands right in front of it
		sam_set_timer("townhubtest", 10, function()
			for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { -1, 0 }, { 0, -1 } }) do
				if sam_can_stand(sam_get_player_uid(0), x + d[1], y + d[2]) then return sam_set_position(sam_get_player_uid(0), x + d[1], y + d[2]) end
			end
		end)
	end,
	function()
		check("standing at the town's own way out", here().map == "hamlet" and #exits() == 1 and exits()[1] == own, own)
		if own then use(own) end
	end,
	function()
		check("it leads back to floor 2 too, not further down", here().floor == 2 and here().map == "" and sam_get_map_seed() == floor2, here().floor .. " " .. here().map)
		sam_log(string.format("TOWN HUB RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end,
}

function on_event(e)
	if e.name == "game.on_level_entered" and e.floor == 2 then
		step, tick, using = step + 1, 0, nil
	end
end
function on_tick()
	if step == 0 or step > #steps then return end
	tick = tick + 1
	if tick == 60 then steps[step]() elseif using and tick % 100 == 60 then use(using) end
	if step == 4 and tick == 160 then step, tick = 5, 0 end   -- no trip between these two
	if tick > 600 then check("the trip after step " .. step .. " happens", false); sam_test_done(pass, fail); step = 0 end
end
