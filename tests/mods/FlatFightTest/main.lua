-- sam_show_attack, sam_set_monster_tactics attacks = false, iron doors, sam_tiles_connected barred, rooms at doorways,
-- and the picture options seen and once. Run: --floor 21 --seed 7, where hell keeps the player behind gates and has iron doors.

local pass, fail = 0, 0
local function check(name, ok, seen)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. (seen ~= nil and ("   [" .. tostring(seen) .. "]") or ""))
end
local function me() return sam_get_player_uid(0) end
local function tile(u) local x, y = sam_get_position_precise(u); return math.floor(x / 16), math.floor(y / 16) end
local function arm(u) local l = sam_get_limb(u, "right_arm"); return l and (l.pitch or 0) or nil end

local tick, foe, hp, least, most, imp = 0, nil, nil, 1e9, -1e9, nil
local steps = {}
local function at(t, fn) steps[t] = fn end
local function watch() local a = arm(me()); if a then least, most = math.min(least, a), math.max(most, a) end end

at(20, function()
	sam_set_stat(0, "MAXHP", 500); sam_heal(me(), 500)
	for _, u in ipairs(sam_find_entities(24, 24, 60, "monster")) do sam_remove_entity(u) end
	check("a uid that is nothing cannot attack", sam_show_attack(4000000) == false)
	check("a word that is no move is refused", sam_show_attack(me(), "dance") == false)
	local x, y = tile(me())
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		if not foe and sam_can_stand(me(), x + d[1], y + d[2]) then foe = sam_spawn_monster(x + d[1], y + d[2], "goblin"); sam_set_facing(0, math.atan(d[2], d[1])) end
	end
	check("an enemy stands next to the player", foe ~= nil)
	check("it is told to hold back", sam_set_monster_tactics(foe, { attacks = false }))
	check("a word for yes or no is refused", sam_set_monster_tactics(foe, { attacks = "no" }) == false)
	sam_set_monster_stat(foe, "MAXHP", 300); sam_set_monster_stat(foe, "HP", 300)
	sam_set_monster_target_uid(foe, me())
	hp = sam_get_hp(me())
end)
at(30, function() least, most = 1e9, -1e9; check("the player's swing begins", sam_show_attack(me(), "chop")) end)
for t = 31, 60 do at(t, watch) end
at(61, function()
	check("CONSEQUENCE the arm moved", most - least > 0.3, string.format("%.2f", most - least))
	check("CONSEQUENCE and nobody was hurt by it", sam_get_hp(foe) == 300, sam_get_hp(foe))
	check("a creature's swing begins too", sam_show_attack(foe))
end)
at(400, function()
	check("CONSEQUENCE the one that holds back never hit in 380 ticks", sam_get_hp(me()) >= hp, sam_get_hp(me()) .. " of " .. hp)
	check("it may attack again", sam_set_monster_tactics(foe, nil))
	sam_set_monster_target_uid(foe, me()); hp = sam_get_hp(me())
end)
at(800, function()
	check("CONSEQUENCE and then it does", sam_get_hp(me()) < hp, sam_get_hp(me()) .. " of " .. hp)
	sam_remove_entity(foe)

	-- doors of iron
	local doors, wood = sam_find_entities(24, 24, 60, "iron_door"), sam_find_entities(24, 24, 60, "door")
	check("there are iron doors here", #doors > 0, #doors .. " of iron, " .. #wood .. " of wood")
	for _, a in ipairs(doors) do for _, b in ipairs(wood) do if a == b then check("no door is of both kinds", false) end end end
	local d = doors[1]
	check("one says what it is", sam_get_entity_type(d) == "iron_door", sam_get_entity_type(d))
	local x, y = tile(d)
	check("a doorway is in no room", sam_get_room(x + 0.5, y + 0.5) == nil)
	local across = (sam_get_tile(x - 1, y) or {}).walkable and { x - 1, y, x + 1, y } or { x, y - 1, x, y + 1 }
	local r = sam_get_room(across[1] + 0.5, across[2] + 0.5)
	local listed, far = false, false
	for _, o in ipairs(r.doors) do if o.uid == d then listed = true end end
	for _, t in ipairs(r.floor) do if t.x == across[3] and t.y == across[4] then far = true end end
	check("the room beside it lists it and ends there", listed and not far, r.tiles .. " tiles")
	check("it can be locked", sam_set_door_locked(d, true))
	for _, o in ipairs(doors) do sam_set_door_locked(o, true); sam_set_door(o, false) end
end)
at(860, function()
	local doors = sam_find_entities(24, 24, 60, "iron_door"); local d = doors[1]; local x, y = tile(d)
	local a = (sam_get_tile(x - 1, y) or {}).walkable and { x - 1, y, x + 1, y } or { x, y - 1, x, y + 1 }
	check("the ground on both sides is joined", sam_tiles_connected(a[1], a[2], a[3], a[4]))
	check("CONSEQUENCE but a locked iron door is in the way", not sam_tiles_connected(a[1], a[2], a[3], a[4], false, true))
	for _, o in ipairs(doors) do sam_set_door_locked(o, false); sam_set_door(o, true) end
	local px, py = tile(me()); local ex = sam_find_entities(24, 24, 60, "ladder")[1] or sam_find_entities(24, 24, 60, "portal")[1]
	local qx, qy = tile(ex)
	check("so are the gates hell begins with", sam_tiles_connected(px, py, qx, qy) and not sam_tiles_connected(px, py, qx, qy, false, true))
	for _, g in ipairs(sam_find_entities(24, 24, 60, "gate")) do sam_power_entity(g, true) end
	check("a picture only where the player sees it", sam_world_image("a", "shape:circle", px + 0.5, py + 0.5, { radius = 1, seen = true }))
	check("and one that plays once", sam_world_image("b", "shape:circle", px + 0.5, py + 0.5, { radius = 1, once = true }))
	check("seen takes yes or no only", not sam_world_image("c", "shape:circle", px + 0.5, py + 0.5, { radius = 1, seen = "maybe" }))
end)
at(960, function()
	local doors = sam_find_entities(24, 24, 60, "iron_door"); local d = doors[1]; local x, y = tile(d)
	local a = (sam_get_tile(x - 1, y) or {}).walkable and { x - 1, y, x + 1, y } or { x, y - 1, x, y + 1 }
	check("CONSEQUENCE unlocked and open, it is not", sam_tiles_connected(a[1], a[2], a[3], a[4], false, true))
	sam_test_done(pass, fail)
end)

function on_tick()
	if sam_get_floor() ~= 21 then return end
	tick = tick + 1
	if steps[tick] then steps[tick]() end
end
