-- Item Button Test: sam_ui_item_button and sam_ui_item_button_style, unattended.
--
--   tools/run_mod_test.sh ItemButtonTest   ->  PASS, exit code 0
--
--   1. player 0 is given a potion and a silver quiver of 3; a modal panel "p" opens;
--   2. item buttons from a uid, from an inventory row and from a uid that names nothing (an empty slot);
--      the refusals; a style set and cleared; the same id again updates in place;
--   3. down one floor: the panel is still open and the item button is still there.
--
-- How it looks (the icon, the count, the outline, the corner picture) and real clicks are
-- checked by hand: an unattended run cannot see the screen or move the mouse.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local function finish()
	sam_log(string.format("ITEM BUTTON RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local stage, ticksLeft = 0, nil
local waitLevel = false

local function rowOf(name)
	local want = sam_item_id(name)
	for _, it in ipairs(sam_get_inventory(0) or {}) do
		if it.type == want then return it end
	end
end

local function buttons()
	check("a potion granted", sam_grant_item(0, "POTION_BOOZE") == true)
	check("a quiver of 3 granted", sam_grant_item(0, "QUIVER_SILVER", 0, 4, 3) == true)
	local potion, arrowRow = rowOf("POTION_BOOZE"), rowOf("QUIVER_SILVER")
	check("both in the backpack", potion ~= nil and arrowRow ~= nil)
	-- the row carries what picks an icon variant, so a button made from it matches one made from the uid
	check("a sam_get_inventory row carries appearance", potion ~= nil and type(potion.appearance) == "number"
		and arrowRow ~= nil and type(arrowRow.appearance) == "number", potion and potion.appearance)
	local potionUid = potion and potion.uid or 0
	check("panel opens", sam_ui_open("p", 100, 100, 300, 120, "Items", true) == true)

	check("an item button from a uid", sam_ui_item_button("p", "a", 10, 10, 40, 40, potionUid) == true)
	check("an item button from a row", sam_ui_item_button("p", "b", 60, 10, 40, 40, arrowRow) == true)
	check("a uid that names nothing draws an empty slot", sam_ui_item_button("p", "c", 110, 10, 40, 40, 999999999) == true)
	check("a panel that is not open", sam_ui_item_button("nope", "a", 0, 0, 40, 40, potionUid) == false)
	check("style: outline and corner image", sam_ui_item_button_style("p", "a", 0x3B6EA5FF, "lock.png") == true)
	check("style cleared", sam_ui_item_button_style("p", "a", nil, nil) == true)
	check("style on a widget that is not an item button", sam_ui_item_button_style("p", "zzz", 0xFFFFFFFF, nil) == false)
	sam_ui_button("p", "plain", 160, 10, 60, 20, "plain")
	check("style on a plain button is refused", sam_ui_item_button_style("p", "plain", 0xFFFFFFFF, nil) == false)
	check("the same id again updates in place", sam_ui_item_button("p", "a", 10, 10, 40, 40, arrowRow) == true)
	check("an empty table is an empty slot", sam_ui_item_button("p", "d", 210, 10, 40, 40, {}) == true)
	check("style before the floor change", sam_ui_item_button_style("p", "a", 0x3B6EA5FF, "lock.png") == true)
end

local function floorChange()
	waitLevel = true
	check("travel down", sam_travel_to_level(1) == true)
end

local function afterFloor()
	check("the panel is still open after the floor change", sam_ui_is_open("p") == true)
	check("the item button is still there after the floor change",
		sam_ui_item_button_style("p", "a", 0x3B6EA5FF, "lock.png") == true)
	finish()
end

-- { stage function, ticks to wait after it }
local stages = { { buttons, 30 }, { floorChange }, { afterFloor } }

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and stage == 0 then
		stage, ticksLeft = 1, 50
	elseif e.name == "game.on_level_entered" and e.player == 0 and waitLevel then
		waitLevel, ticksLeft = false, 50
	end
end

local ticksRun = 0
function on_tick()
	ticksRun = ticksRun + 1
	if stage == 0 or not stages[stage] or waitLevel then return end
	if ticksRun > 3000 then
		check("the test finished in time", false, "stuck at stage " .. stage)
		stages = {}
		finish()
		return
	end
	if ticksLeft ~= nil then
		ticksLeft = ticksLeft - 1
		if ticksLeft > 0 then return end
		ticksLeft = nil
	end
	local s = stages[stage]
	stage = stage + 1
	s[1]()
	ticksLeft = s[2]
end
