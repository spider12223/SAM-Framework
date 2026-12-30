-- Plays examples/TopDown: points at one of two enemies and holds the Attack key. Only that one may be hurt.
-- Run: TopDownTest,TopDown --probe hands --floor 3 --seed 5
local pass, fail = 0, 0
local function check(name, ok, seen)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. (seen ~= nil and ("   [" .. tostring(seen) .. "]") or ""))
end
local function hands(s) sam_log("HANDS " .. s) end
local function me() return sam_get_player_uid(0) end
local tick, ahead, behind, bx, by = 0, nil, nil, nil, nil

local function wide_place()   -- floor all around, so both have somewhere to stand
	local l = sam_get_level_info()
	for x = 5, l.width - 6 do for y = 5, l.height - 6 do
		local n = 0
		for i = -2, 2 do for j = -2, 2 do local t = sam_get_tile(x + i, y + j); if t and t.walkable and not t.water and not t.lava and sam_can_stand(me(), x + i, y + j) then n = n + 1 end end end
		if n == 25 then return x, y end
	end end
end
local function dummy(x)
	local u = sam_spawn_monster(x, by, "goblin")
	sam_set_monster_tactics(u, { attacks = false, keep_distance = 0 }); sam_set_monster_stat(u, "MAXHP", 900); sam_set_monster_stat(u, "HP", 900); sam_apply_monster_effect(u, "EFF_PARALYZED", 3000)
	return u
end

function on_tick()
	if sam_get_floor() ~= 3 then return end
	tick = tick + 1
	if tick == 40 then
		check("the example turned the game flat", sam_get_camera(0).mode == "flat", sam_get_camera(0).mode)
		check("and gave the player a pointer", sam_get_pointer(0) ~= nil)
		for _, u in ipairs(sam_find_entities(20, 20, 60, "monster")) do sam_remove_entity(u) end
		bx, by = wide_place()
		sam_set_position(me(), bx, by); sam_set_damage_immune(me(), true)
	elseif tick == 60 then ahead, behind = dummy(bx + 1), dummy(bx - 1)
	elseif tick == 70 or tick == 75 or tick == 85 then hands("aim " .. bx + 1.5 .. " " .. by + 0.5)   -- the game drops the first mouse movement after a start
	elseif tick == 100 then
		check("the pointer is over the one ahead", math.abs(sam_get_pointer(0).x - bx - 1.5) < 0.5, string.format("%.2f", sam_get_pointer(0).x - bx))
		check("nobody is hurt yet", sam_get_hp(ahead) == 900 and sam_get_hp(behind) == 900)
		hands("now hold")
	elseif tick == 230 then
		hands("now release")
		check("CONSEQUENCE the swing hurts who is in front", sam_get_hp(ahead) < 900, sam_get_hp(ahead))
		check("CONSEQUENCE and not who is behind", sam_get_hp(behind) == 900, sam_get_hp(behind))
		bx = sam_get_hp(ahead)
	elseif tick == 280 then
		check("CONSEQUENCE with the key up it stops", sam_get_hp(ahead) == bx, sam_get_hp(ahead))
		sam_test_done(pass, fail)
	end
end
