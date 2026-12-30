-- Form Test: turning into creatures (sam_transform) and whole-body looks (sam_set_player_body).
--   tests/tools/run_mod_test.sh FormTest --floor 1 --probe forms
--   tests/mods/FormTest/check_log.sh <log>   what the game itself drew at every step

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local changes, floors = {}, 0
-- Turn the player to the side with the most free floor, so that there is room to walk.
local function faceOpen()
	local x, y = sam_get_position(sam_get_player_uid(0))
	local best, dx, dy = -1, 1, 0
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		local n = 0
		while n < 4 and sam_is_spawnable(math.floor(x) + d[1] * (n + 1), math.floor(y) + d[2] * (n + 1)) do n = n + 1 end
		if n > best then best, dx, dy = n, d[1], d[2] end
	end
	sam_set_facing(0, math.atan(dy, dx))
end
local function last() return changes[#changes] or "none" end
local function shape() return tostring(sam_get_form(0)) end

local steps = {
	{ 60, function()
		check("nobody starts in a form", sam_get_form(0) == nil and #changes == 0, shape())
		check("there is nothing to end", sam_end_transform(0) == false)
		check("no player becomes a minotaur", sam_transform(0, "minotaur") == false)
		check("there is no player 3", sam_transform(3, "rat") == false)
		check("into a troll", sam_transform(0, "troll") == true)
		check("...at once", shape() == "troll", shape())
		check("...until it is ended", sam_get_effect_duration(0, "SHAPESHIFT") == -1, sam_get_effect_duration(0, "SHAPESHIFT"))
	end },
	{ 10, function()
		check("the event says so", #changes == 1 and last() == "troll from ", last())
		check("a rat, for two seconds", sam_transform(0, "rat", 100) == true and shape() == "rat", shape())
	end },
	{ 130, function()
		check("the rat's time ran out", sam_get_form(0) == nil, shape())
		check("three changes were seen", #changes == 3 and changes[2] == "rat from troll" and last() == " from rat", table.concat(changes, ", "))
		check("into a goblin", sam_transform(0, "goblin", 0) == true and shape() == "goblin", shape())
		check("...which is a polymorph", sam_has_effect(0, "POLYMORPH") and not sam_has_effect(0, "SHAPESHIFT"))
	end },
	{ 10, function()
		check("back to their own shape", sam_end_transform(0) == true and sam_get_form(0) == nil and not sam_has_effect(0, "POLYMORPH"), shape())
	end },
	{ 10, function()
		check("the event says that too", #changes == 5 and last() == " from goblin", last())
		check("no look of that name", sam_set_player_body(0, "formtest:nothing") == false)
		check("no body made of parts", sam_set_player_body(0, "formtest:puppet") == false)
		check("no hands of that name", sam_set_player_body(0, "formtest:beast", { hands = "formtest:nothing" }) == false)
		check("no misspelt option", sam_set_player_body(0, "formtest:beast", { hand = "formtest:paw" }) == false)
		check("no height that is not a number", sam_set_player_body(0, "formtest:beast", { lift = "high" }) == false)
		check("one model as the body", sam_set_player_body(0, "formtest:paw", { hands = "formtest:paw" }) == true)
	end },
	{ 15, function() check("without hands, off the floor", sam_set_player_body(0, "formtest:paw", { lift = 3 }) == true) end },
	{ 15, function()
		check("a monster of the mod as the body", sam_set_player_body(0, "formtest:beast") == true)
	end },
	{ 15, function() faceOpen(); sam_hold_input(0, "Move Forward") end },
	{ 40, function() sam_release_input(0, "Move Forward"); sam_hold_input(0, "Attack") end },
	{ 40, function() sam_release_input(0, "Attack") end },
	{ 25, function() sam_log("UNSEEN"); check("unseen", sam_apply_effect(0, "INVISIBLE", 100000) == true) end },
	{ 25, function() sam_log("SEEN"); sam_remove_effect(0, "INVISIBLE") end },
	{ 25, function() check("a form under the body", sam_transform(0, "spider") == true) end },
	{ 15, function() sam_end_transform(0); sam_set_body_scale(sam_get_player_uid(0), 2) end },
	{ 15, function() check("to the next floor", sam_travel_to_level(2) == true) end },
	{ 0, function() return floors > 0 end, 1500 },
	{ 40, function() sam_log("NEW FLOOR"); check("the body off again", sam_set_player_body(0, nil) == true) end },
	{ 20, function()
		sam_log(pass .. " passed and " .. fail .. " failed.")
		sam_test_done(pass, fail)
	end },
}

local at, wait = 1, steps[1][1]
function on_event(e)
	if e.name == "player.on_form_changed" then changes[#changes + 1] = e.form .. " from " .. e.previous end
	if e.name == "game.on_level_entered" and at > 3 then floors = floors + 1 end
end
function on_tick()
	if at > #steps or not sam_get_player_uid(0) then return end
	if wait > 0 then wait = wait - 1; return end
	local s = steps[at]
	local done = s[2]()
	if s[3] and not done then
		s[3] = s[3] - 1
		if s[3] > 0 then return end
		check("the wait ended", false, at)
	end
	at = at + 1
	wait = steps[at] and steps[at][1] or 0
end
