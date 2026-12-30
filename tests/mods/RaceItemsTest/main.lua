-- RaceItemsTest: a race's "starting_items" (3.15.0).
--
--   bash tools/run_mod_test.sh RaceItemsTest --class wizard --race raceitemstest:packrat
--   bash tools/run_mod_test.sh RaceItemsTest --class wizard          (the control, a human)
--
-- As a Packrat wizard (a VANILLA class, so only the race can give these):
--   * 3 cheese in the backpack, a ruby on hotbar slot 7 (key 8);
--   * the leather helm is worn, and the wizard's own hat, which the class put on first, is in the
--     backpack (an equipped race item takes its slot);
--   * the class's kit is still there: the quarterstaff is wielded.
-- As a human wizard, the control: none of the race's items, and the hat stays on. Without it, cheese a
-- wizard happened to start with would pass the first run.
-- The run's character is made after -samtestrace has put the race on, so these come from initClass's own
-- call, as for a Packrat made at the menu (sam_log.txt: "Applied race loadout for [raceitemstest:packrat]").

local PACKRAT = "raceitemstest:packrat"
local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local function finish()
	sam_log(string.format("RACEITEMS RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

-- sam_get_inventory and sam_get_hotbar name a vanilla item by its internal name (food_cheese);
-- sam_get_equipped_item by its ItemType name (LEATHER_HELM).
local function look()
	local race = sam_get_race(0)
	local count, hatInBag, hatWorn, ruby = {}, false, false, false
	for _, it in ipairs(sam_get_inventory(0) or {}) do
		sam_log("  carried: " .. tostring(it.name) .. " x" .. tostring(it.count) .. (it.equipped and " (worn)" or ""))
		count[it.name] = (count[it.name] or 0) + (it.count or 0)
		if it.name == "hat_wizard" then
			if it.equipped then hatWorn = true else hatInBag = true end
		end
	end
	for _, h in ipairs(sam_get_hotbar(0) or {}) do
		sam_log("  hotbar " .. tostring(h.slot) .. ": " .. tostring(h.name))
		if h.slot == 7 and h.name == "gem_ruby" then ruby = true end
	end
	local helm = sam_get_equipped_item(0, "HELMET")
	local weapon = sam_get_equipped_item(0, "WEAPON")
	check("the class's kit is still given (the quarterstaff is wielded)", weapon == "QUARTERSTAFF", weapon)
	if race == PACKRAT then
		check("as a Packrat: 3 cheese from the race", (count.food_cheese or 0) == 3, count.food_cheese)
		check("as a Packrat: the race's leather helm is worn", helm == "LEATHER_HELM", helm)
		check("as a Packrat: the wizard's hat went to the backpack", hatInBag and not hatWorn, "bag " .. tostring(hatInBag) .. ", worn " .. tostring(hatWorn))
		check("as a Packrat: the ruby is on hotbar slot 7", ruby, (count.gem_ruby or 0) .. " rubies carried")
	else
		check("the control runs as a human", race == "human", race)
		check("as a human: no cheese", (count.food_cheese or 0) == 0, count.food_cheese)
		check("as a human: no ruby", (count.gem_ruby or 0) == 0, count.gem_ruby)
		check("as a human: the wizard's hat stays on", helm == "HAT_WIZARD" and hatWorn, helm)
	end
	finish()
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then sam_set_timer("raceitems_look", 100, look) end
end
