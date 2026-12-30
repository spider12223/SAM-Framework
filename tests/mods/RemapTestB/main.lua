-- A save must keep meaning what it meant when the set of mods changes. Three runs, one save:
--   1  Remap Test A and B are on: A's class starts with a charm of A, the worn blade of B and another
--      charm; take the spell and the effect of both; save on the way to floor 2.
--   2  only B is on: B's things are the same things (their numbers moved), A's are kept aside.
--      Saves again, on the way to floor 3.
--   3  both are on again: A's things are back.
local pass, fail, tick, step, phase = 0, 0, 0, 0, nil

local function check(name, ok, got)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log(string.format("%s  %s   (%s)", ok and "PASS" or "FAIL", name, tostring(got)))
end
local function find(name)   -- the first stack of an item, and how many of it there are
	local first, count = nil, 0
	for _, it in ipairs(sam_get_inventory(0)) do
		if it.name == name then first, count = first or it, count + it.count end
	end
	return first or {}, count
end
local function finish()
	sam_log(string.format("REMAP RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end
local function mine()   -- what must hold in every run
	local blade, n = find("zzremap:proof_blade")
	check("B's blade is still one blade, worn", n == 1 and blade.equipped and blade.beatitude == 2, n)
	local onBar = 0
	for _, h in ipairs(sam_get_hotbar(0)) do if h.uid == blade.uid then onBar = onBar + 1 end end
	check("and still on the hotbar", onBar == 1, onBar)
	check("B's spell is still known", sam_player_knows_spell(0, "zzremap:bolt"))
	check("B's effect still runs", sam_has_effect(0, "zzremap:mark") and sam_get_effect_duration(0, "zzremap:mark") > 40000, sam_get_effect_duration(0, "zzremap:mark"))
	local count = {}
	for _, s in ipairs(sam_get_spells(0)) do count[s] = (count[s] or 0) + 1 end
	check("and only once", count["zzremap:bolt"] == 1, count["zzremap:bolt"])
end

local runs = {
	{
		function()
			for _, ns in ipairs({ "aaremap", "zzremap" }) do
				sam_grant_spell(0, ns .. ":bolt")
				sam_apply_effect(0, ns .. ":mark", 90000)
			end
		end,
		function()
			mine()
			local _, n = find("aaremap:doomed_charm")
			check("A's charms are here", n == 2, n)
			check("playing A's class", sam_get_class(0) == "aaremap:squire", sam_get_class(0))
			check("playing A's race", sam_get_race(0) == "aaremap:beast", sam_get_race(0))
			sam_world_save("phase", 1)
			sam_travel_to_level(2)
		end,
	},
	{
		function()
			mine()
			local _, n = find("aaremap:doomed_charm")
			check("A's charms are gone for now", n == 0, n)
			for _, it in ipairs(sam_get_inventory(0)) do check("and nothing took their place", it.name ~= "" and it.name ~= nil, it.name) end
			check("A's class is a stand-in", sam_get_class(0) == "sam:missing_class", sam_get_class(0))
			check("A's race is a human", sam_get_race(0) == "human", sam_get_race(0))
			sam_world_save("phase", 2)
			sam_travel_to_level(3)
		end,
	},
	{
		function()
			mine()
			local charm, n = find("aaremap:doomed_charm")
			check("A's charms are back", n == 2, n)
			check("with their blessing and condition", (charm.beatitude == -1 and charm.status == 3) or (charm.beatitude == 3 and charm.status == 2), tostring(charm.beatitude) .. " " .. tostring(charm.status))
			check("A's spell is back", sam_player_knows_spell(0, "aaremap:bolt"))
			check("A's effect is back", sam_has_effect(0, "aaremap:mark"))
			check("A's class is back", sam_get_class(0) == "aaremap:squire", sam_get_class(0))
			check("A's race is back", sam_get_race(0) == "aaremap:beast", sam_get_race(0))
			finish()
		end,
	},
}

function on_tick()
	tick = tick + 1
	if tick % 60 ~= 0 then return end
	phase = phase or (tonumber(sam_world_load("phase")) or 0) + 1
	step = step + 1
	local steps = runs[phase]
	if steps and steps[step] then steps[step]() end
	if phase < 3 and step > #steps and sam_get_floor() == phase + 1 then finish() end   -- the save was written on the way here
end
