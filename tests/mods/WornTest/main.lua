-- Worn Test: an item's "while_worn" gives stats, effects and immunities, once for each one worn, and takes them back.
--   tests/tools/run_mod_test.sh WornTest --probe hands   ->  PASS, exit code 0
--   tests/tools/run_mod_test.sh WornTest --continue      the ring is still on after loading, and still comes off

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function finish()
	sam_log(string.format("WORN RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local me
local looked = {}
local base = {}
local function now(uid)
	return { STR = sam_get_effective_stat(uid, "STR"), AC = sam_get_ac(uid), MAXHP = sam_get_stat(0, "MAXHP"), MAXMP = sam_get_stat(0, "MAXMP") }
end
local function gave(name, str, hp, mp, ac)
	local n = now(me)
	check(name .. ": STR, MAXHP, MAXMP, AC", n.STR - base.STR == str and n.MAXHP - base.MAXHP == hp and n.MAXMP - base.MAXMP == mp and (not ac or n.AC - base.AC == ac),
		table.concat({ n.STR - base.STR, n.MAXHP - base.MAXHP, n.MAXMP - base.MAXMP, n.AC - base.AC }, " "))
end
local function floats(name, yes) check(name, sam_has_effect(0, "LEVITATING") == yes and sam_has_effect(0, "worntest:glow") == yes, tostring(sam_has_effect(0, "LEVITATING")) .. " " .. tostring(sam_has_effect(0, "worntest:glow"))) end
local function poison(name, takes)
	sam_remove_effect(0, "POISONED")
	check(name, sam_apply_effect(0, "POISONED", 100) == takes and sam_has_effect(0, "POISONED") == takes, sam_has_effect(0, "POISONED"))
	sam_remove_effect(0, "POISONED")
end
local function items(name) local out = {} for _, it in ipairs(sam_get_inventory(0)) do if it.name == name then out[#out + 1] = it.uid end end return out end
local rings, wearer

local first = {
	{ function()
		me = sam_get_player_uid(0)
		sam_set_damage_immune(me, true)
		sam_set_stat(0, "MAXMP", 40)
		for _, it in ipairs(sam_get_inventory(0)) do if it.equipped then sam_equip_item(it.uid, false) end end
		sam_grant_item(0, "worntest:ring"); sam_grant_item(0, "worntest:ring"); sam_grant_item(0, "worntest:hat"); sam_grant_item(0, "worntest:typo")
	end, 60 },
	{ function()
		base = now(me)
		base.PER = sam_get_effective_stat(me, "PER")
		rings = items("worntest:ring")
		check("two rings and a hat in the bag give nothing", #rings == 2 and not sam_has_effect(0, "LEVITATING"), #rings)
		poison("poison works", true)
		check("the ring goes on", sam_equip_item(rings[1]) == true)
	end, 30 },
	{ function()
		gave("one ring", 3, 20, -5)
		floats("both effects are on", true)
		poison("poison does not take", false)
		sam_set_extra_rings(0, 1)
		sam_equip_item(rings[2]); sam_equip_item(items("worntest:hat")[1])
	end, 60 },
	{ function()
		gave("two rings and the hat", 7, 40, -10, 4)
		sam_equip_item(rings[1], false)
	end, 60 },
	{ function()
		gave("one ring and the hat", 4, 20, -5, 4)
		floats("the effects stay for the other ring", true)
		sam_equip_item(rings[2], false)
	end, 60 },
	{ function()
		gave("only the hat", 1, 0, 0, 4)
		floats("the effects are gone", false)
		poison("the hat still stops poison", false)
		check("but nothing it does not name", sam_apply_effect(0, "SLOW", 50) == true)
		sam_equip_item(items("worntest:hat")[1], false)
	end, 60 },
	{ function()
		gave("nothing worn", 0, 0, 0, 0)
		poison("poison works again", true)
		-- someone else's effect is theirs
		sam_apply_effect(0, "LEVITATING", 3000)
		sam_equip_item(rings[1])
	end, 60 },
	{ function() sam_equip_item(rings[1], false) end, 60 },
	{ function()
		check("a longer effect from elsewhere outlives the ring", sam_has_effect(0, "LEVITATING") == true and not sam_has_effect(0, "worntest:glow"))
		sam_remove_effect(0, "LEVITATING")
		-- a word that is nothing is left out, the rest works
		sam_equip_item(items("worntest:typo")[1])
	end, 60 },
	{ function()
		check("mistakes are left out, the rest counts", sam_get_effective_stat(me, "PER") - base.PER == 2, sam_get_effective_stat(me, "PER"))
		sam_equip_item(items("worntest:typo")[1], false)
		-- turned into a creature, gear does nothing
		sam_equip_item(rings[1])
	end, 60 },
	{ function()
		gave("the ring again", 3, 20, -5)
		sam_transform(0, "spider")
	end, 60 },
	{ function()
		check("in another shape the ring does nothing", sam_has_effect(0, "worntest:glow") == false, sam_has_effect(0, "worntest:glow"))
		sam_end_transform(0)
	end, 60 },
	{ function()
		gave("back again", 3, 20, -5)
		-- a creature
		local x, y = sam_get_position(me)
		for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do if not wearer and sam_is_spawnable(x + d[1], y + d[2]) then wearer = sam_spawn_monster(x + d[1], y + d[2], "worntest:wearer") end end
		sam_set_damage_immune(wearer, true)
	end, 60 },
	{ function()
		local str = sam_get_effective_stat(wearer, "STR")
		check("a creature wears it too", str == 9 and sam_monster_has_effect(wearer, "LEVITATING") == true and sam_monster_has_effect(wearer, "worntest:glow") == true, str)
		check("and is immune", sam_apply_monster_effect(wearer, "POISONED", 100) == false)
		check("its MAXHP", sam_get_monster_stat(wearer, "MAXHP") == 120, sam_get_monster_stat(wearer, "MAXHP"))
		-- what the player reads
		sam_open_window("inventory", 0)
	end, 40 },
	{ function() for _, uid in ipairs({ rings[2], items("worntest:hat")[1] }) do sam_log("HANDS over item " .. uid); sam_log("HANDS wait"); sam_log("HANDS wait"); sam_log("HANDS look") end end, 200 },
	{ function()
		for _, line in ipairs({ "+3 STR", "+20 max HP", "-5 max MP", "+20% walking speed", "When equipped:", "[Glow]", "Immune to [" }) do check("the tooltip says " .. line, looked[1] and looked[1]:find(line, 1, true) ~= nil, looked[1]) end
		for i = 1, 2 do local _, n = (looked[i] or ""):gsub("When equipped:", ""); check("under one heading, " .. i, n == 1, looked[i]) end
		sam_open_window(nil, 0)
		sam_world_save("phase", 1); sam_world_save("str", base.STR); sam_world_save("hp", base.MAXHP); sam_world_save("mp", base.MAXMP); sam_world_save("ac", base.AC)
		sam_travel_to_level(1)
	end },
}
local after = {
	{ function()
		me = sam_get_player_uid(0)
		base = { STR = sam_world_load("str"), MAXHP = sam_world_load("hp"), MAXMP = sam_world_load("mp"), AC = sam_world_load("ac") }
		gave("still on", 3, 20, -5, 0)
		floats("the effects too", true)
		poison("and the immunity", false)
	end, 10 },
}
local off = { { function() for _, it in ipairs(sam_get_inventory(0)) do if it.name == "worntest:ring" and it.equipped then sam_equip_item(it.uid, false) end end end, 60 },
	{ function() gave("and comes off", 0, 0, 0, 0); floats("with its effects", false) end, 10 } }

local stages, stage, wait, continued
function on_event(e)
	if e.name == "on_packet" and e.tag == "look" then looked[#looked + 1] = e.payload
	elseif e.name == "game.on_game_start" and not stages then
		continued = sam_world_load("phase") == 1
		stages = continued and { after[1], off[1], off[2], { finish, 1 } } or first
		stage, wait = 1, 60
	elseif e.name == "game.on_level_entered" and stages == first and stage > #first then
		stages, stage, wait = { after[1], { finish, 1 } }, 1, 60
	end
end

function on_tick()
	if not stages or not stages[stage] then return end
	wait = (wait or 0) - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
