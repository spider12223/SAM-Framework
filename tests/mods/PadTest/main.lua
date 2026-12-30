-- Pad Test: a modal panel and a controller (one SDL makes up, so the game cannot tell it from a real one).
--   tools/run_mod_test.sh PadTest --probe hands
sam_register_behavior("bench", function() end)

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local seen, heard = nil, {}
local function pads(...) seen = nil; for _, s in ipairs({ ... }) do sam_log("HANDS pad " .. s) end; sam_log("HANDS look") end
local function saw(key) return seen and seen:match("%f[^\n\0]" .. key .. "=([^\n]*)") end
local function at(id) return (saw("focus") or ""):match("~([^~]*)$") == id end
local function count(name, widget)
	local n = 0
	for _, e in ipairs(heard) do if e.name == name and (not widget or e.widget == widget or e.value == widget) then n = n + 1 end end
	return n
end
local function rows()
	sam_ui_list_clear("m", "list")
	for i = 1, 3 do sam_ui_list_add("m", "list", "r" .. i, "Row " .. i) end
end

local dir, bench
local stage, wait = 0, nil
local stages = {
	{ function()
		local me = sam_get_player_uid(0)
		sam_set_damage_immune(me, true)
		local px, py = sam_get_position(me)
		for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
			if not dir and sam_can_stand(me, px + d[1], py + d[2]) then dir = d end
		end
		bench = sam_spawn_entity(px + dir[1], py + dir[2], "padtest:bench", "273")
		sam_set_usable(bench, "Work at the bench")
		sam_set_facing(0, math.atan(dir[2], dir[1]))
		pads("on")
	end, 60 },
	{ function() check("no panel, nothing has the focus", saw("focus") == "" and saw("cursor") == "game", saw("focus")); pads("a") end, 40 },
	{ function()
		check("A is Use in the game", count("player.on_use_entity") == 1, count("player.on_use_entity"))
		--   one two three
		--       off            list on the right, below a gap
		--       four
		sam_ui_open("m", 200, 150, 600, 300, "Pad", true)
		sam_ui_button("m", "one", 20, 40, 80, 30, "One")
		sam_ui_button("m", "two", 120, 40, 80, 30, "Two")
		sam_ui_button_style("m", "two", { tip = "The second one" })
		sam_ui_item_button("m", "three", 220, 35, 40, 40, nil)
		sam_ui_button("m", "off", 120, 90, 80, 30, "Off")
		sam_ui_button_style("m", "off", { disabled = true })
		sam_ui_button("m", "four", 120, 140, 80, 30, "Four")
		sam_ui_list("m", "list", 320, 120, 200, 120)
		rows()
		seen = nil; sam_log("HANDS look")
	end, 40 },
	{ function() check("a panel opens with the focus on its first button", at("one") and saw("cursor") == "free", saw("focus")); pads("right") end, 40 },
	{ function() check("right", at("two"), saw("focus")); check("with the words beside it", saw("sam_ui_tip") == "The second one", saw("sam_ui_tip")); pads("down") end, 40 },
	{ function() check("down, past the greyed-out one", at("four"), saw("focus")); check("and the words are gone", saw("sam_ui_tip") == "", saw("sam_ui_tip")); pads("left") end, 40 },
	{ function() check("left, to the nearest there is", at("one"), saw("focus")); pads("left") end, 40 },
	{ function() check("nothing further left: it stays", at("one"), saw("focus")); pads("right", "right") end, 50 },
	{ function() check("an item button takes the focus too", at("three"), saw("focus")); heard = {}; pads("a") end, 40 },
	{ function()
		check("A presses it, once", count("ui.on_click") == 1 and count("ui.on_click", "three") == 1, count("ui.on_click"))
		check("and the game behind the panel hears nothing", count("player.on_use_entity") == 0, count("player.on_use_entity"))
		pads("right")
	end, 40 },
	{ function() check("into the list, on its first row", at("list") and saw("focus_row") == "Row 1", saw("focus_row")); pads("down") end, 40 },
	{ function() check("down a row", at("list") and saw("focus_row") == "Row 2", saw("focus_row")); heard = {}; pads("a") end, 40 },
	{ function()
		check("A chooses the row, once", count("ui.on_select") == 1 and count("ui.on_select", "r2") == 1, count("ui.on_select"))
		check("the list was made anew and the focus kept its row", at("list") and saw("focus_row") == "Row 2", saw("focus_row"))
		pads("down", "down")
	end, 50 },
	{ function() check("the last row is the end", at("list") and saw("focus_row") == "Row 3", saw("focus_row")); pads("up", "up", "up") end, 60 },
	{ function() check("up, out of the list", not at("list") and (saw("focus") or "") ~= "", saw("focus")); heard = {}; pads("b") end, 40 },
	{ function()
		check("B is Escape: ui.on_cancel, once", count("ui.on_cancel") == 1, count("ui.on_cancel"))
		check("the panel is the mod's to close", sam_ui_is_open("m"))
		sam_ui_button("m", "one", 20, 40, 80, 30, "Uno")
		pads("left", "left", "left")
	end, 60 },
	{ function() check("back at the first", at("one"), saw("focus")); heard = {}; sam_log("HANDS pad hold a") end, 60 },
	{ function()
		check("this one closes the panel", count("ui.on_click", "one") == 1 and not sam_ui_is_open("m"), count("ui.on_click", "one"))
		check("and a held A does not go on into the game", count("player.on_use_entity") == 0, count("player.on_use_entity"))
		pads("let go a")
	end, 40 },
	{ function() check("the game has its controls back", saw("cursor") == "game" and saw("focus") == "", saw("cursor")); heard = {}; pads("a") end, 40 },
	{ function()
		check("and A is Use again", count("player.on_use_entity") == 1, count("player.on_use_entity"))
		sam_log(string.format("PAD RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end },
}

function on_event(e)
	if e.name == "on_packet" and e.tag == "look" then seen = e.payload; return end
	if e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 60; return end
	heard[#heard + 1] = e
	if e.name == "ui.on_select" then rows() end
	if e.name == "ui.on_click" and e.widget == "one" then sam_ui_close("m") end
end

function on_tick()
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
