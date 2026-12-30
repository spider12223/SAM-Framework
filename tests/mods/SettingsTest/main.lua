-- SettingsTest: proves a mod's actions and settings reach the registry behind the game's own
-- Settings screens, from a script, with nobody at the keyboard.
--
-- WHAT A SCRIPT CAN MEASURE, AND WHAT IT CANNOT.
-- Registration, validation, the value in force, the change event and the seeded key binding
-- are all readable back through the API, so every one of those is asserted below. Two things
-- are not: the rows on the Bindings page and the MOD SETTINGS section of the General tab are
-- checked by eye (open Settings > Controls > Bindings and Settings > General while this mod is
-- loaded and a game is running), and PERSISTENCE ACROSS A RESTART CANNOT BE SHOWN IN ONE RUN.
-- A value is read from the mod's file when the setting is registered, so the run that writes
-- it and the run that reads it back are different runs. This mod leaves the slider at 2.5 on
-- purpose when it finishes; the NEXT run finds 2.5 instead of the default 0.5 at registration
-- and reports "PERSIST".
--
-- HOW THE FIRST RUN IS TOLD APART FROM A BROKEN SAVE. A value that never came back looks
-- exactly like a machine nothing was saved on: both read the default. So when a run finishes
-- it also writes a marker with sam_save_data, beside the settings file in the mod's own data
-- folder. The next run reads the marker first: marker present and 2.5 came back is PASS,
-- marker present and anything else is FAIL (the value was saved and did not come back), and
-- no marker is the first run on this machine, which expects the default and defers the
-- PERSIST check to the next run with a SKIP note. Wiping the whole data folder removes both
-- files together, and that is a first run again, which is right; losing only settings.sam is
-- exactly what the marker is there to catch. Before the marker both branches PASSED, so a
-- build whose settings file was never written would have passed this test forever.
--
-- Everything runs from game.on_game_start: nothing here needs a floor, a monster or a key.
-- The registrations therefore happen once a game is running (a real mod registers at top
-- level, so its rows exist in the main menu's Settings as well).

local pass, fail, skip = 0, 0, 0
local failures = {}

local function check(name, ok, saw)
	if ok then
		pass = pass + 1
		sam_log("PASS  " .. name .. "   (" .. tostring(saw) .. ")")
	else
		fail = fail + 1
		failures[#failures + 1] = name
		sam_log("FAIL  " .. name .. "   (" .. tostring(saw) .. ")")
	end
end

local function note(why)
	skip = skip + 1
	sam_log("SKIP  " .. why)
end

local function has(list, want)
	for _, v in ipairs(list or {}) do if v == want then return true end end
	return false
end

local function near(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-9
end

local function findSetting(list, id)
	for _, s in ipairs(list or {}) do if s.id == id then return s end end
	return nil
end

-- The change events, as they arrive. Copied out of the event table: the table is the
-- dispatcher's, and a later event may reuse it.
local events = {}
local function lastEvent() return events[#events] end
local function eventsSeen() return #events end

--------------------------------------------------------------------------------
local function actions()
	sam_log("======== settings checks: pass 1, actions ========")
	check("sam_register_action accepts a keyboard default", sam_register_action("slot1", "Speed slot 1", "Keypad 0") == true, "slot1 / Keypad 0")
	check("IDEMPOTENT registering the same action again is true and changes nothing",
		sam_register_action("slot1", "Speed slot 1", "Keypad 0") == true, "slot1 again")
	check("BOUNDARY a key name the game does not know is refused (\"KP0\" is not SDL's spelling)",
		sam_register_action("bad", "Bad key", "KP0") == false, "KP0")
	check("and the spelling the Bindings page shows is accepted", sam_register_action("slot2", "Speed slot 2", "Keypad 1", "ButtonY") == true, "Keypad 1 + ButtonY")
	check("BOUNDARY an id with a space in it is refused (it would be a config.json key and a widget name)",
		sam_register_action("slot 3", "Bad id", "Keypad 2") == false, "'slot 3'")
	check("BOUNDARY a controller name in the keyboard slot is refused", sam_register_action("bad2", "Bad", "ButtonA") == false, "ButtonA as keyboard")
	check("BOUNDARY an unknown controller name is refused", sam_register_action("bad3", "Bad", "Keypad 2", "ButtonZ") == false, "ButtonZ")
	check("\"[unbound]\" is an accepted default", sam_register_action("slot4", "Speed slot 4", "[unbound]") == true, "[unbound]")

	-- The binding is read back by the FULL name, "<ns>:<id>", from the live Input table the
	-- registration seeded. It is the default unless this machine's config.json already holds a
	-- rebinding for it, in which case the player's key comes back -- which is the point of the
	-- feature, and the one way this check can differ from run to run.
	local b1 = sam_get_action_binding(0, "settingstest:slot1")
	check("sam_get_action_binding reports the seeded default for a mod action (your own key if you rebound it)",
		b1 == "Keypad 0", tostring(b1))
	local b2 = sam_get_action_binding(0, "settingstest:slot2")
	check("a second action has its own binding", b2 == "Keypad 1", tostring(b2))
	-- The engine keeps "[unbound]" as the input text of a row with nothing on it (vanilla's own
	-- unbound rows read the same way through Input::binding), so either answer is honest here.
	local b4 = sam_get_action_binding(0, "settingstest:slot4")
	check("an action registered unbound reads as unbound (nil or the engine's own \"[unbound]\")", b4 == nil or b4 == "[unbound]", tostring(b4))
	check("sam_is_action_held is false for a mod action nobody is pressing", sam_is_action_held(0, "settingstest:slot1") == false, "slot1 not held")
	check("BOUNDARY sam_get_action_binding of an action that was refused is nil", sam_get_action_binding(0, "settingstest:bad") == nil, "bad")
end

local function sliders()
	sam_log("======== settings checks: pass 2, a slider ========")
	local spec = { type = "slider", label = "Slot 1 speed", tip = "0.1x to 8x", min = 0.1, max = 8, step = 0.1, default = 0.5 }
	check("sam_register_setting accepts a slider with a range, a step and a default", sam_register_setting("slot1_speed", spec) == true, "slot1_speed")
	local countAfterFirst = #sam_list_settings()
	check("IDEMPOTENT registering the same setting again is true", sam_register_setting("slot1_speed", spec) == true, "again")
	check("and it is listed once, not twice", #sam_list_settings() == countAfterFirst, #sam_list_settings() .. " listed")

	-- Which run is this? The previous run leaves 2.5 behind on purpose AND a marker that says it
	-- did (see the top of the file). The marker is what makes this check able to fail.
	local first = sam_get_setting("slot1_speed")
	local prev = sam_load_data("settingstest_ran")
	if type(prev) == "table" and type(prev.left) == "number" then
		check("PERSIST the value the previous run saved (" .. tostring(prev.left) .. ") came back at registration instead of the default",
			near(first, prev.left), tostring(first))
	elseif near(first, 0.5) then
		check("sam_get_setting returns the default on a machine with nothing saved", true, tostring(first))
		note("first run on this machine: nothing was saved yet, so run it a second time to see the PERSIST check")
	else
		check("no marker from a previous run, so registration should answer the default (0.5); a run stopped before it finished leaves this behind, and the run after this one is clean",
			false, tostring(first))
	end
	-- From here every check starts from the default, whichever run this is.
	sam_set_setting("slot1_speed", 0.5)
	events = {}

	check("sam_set_setting in range is accepted", sam_set_setting("slot1_speed", 2.5) == true, "2.5")
	check("CONSEQUENCE sam_get_setting answers the new value", near(sam_get_setting("slot1_speed"), 2.5), tostring(sam_get_setting("slot1_speed")))
	local ev = lastEvent()
	check("EVENT mod.on_setting_changed fired once", eventsSeen() == 1 and ev ~= nil, eventsSeen() .. " event(s)")
	if ev then
		check("EVENT it names this mod and the setting", ev.mod == "settingstest" and ev.id == "slot1_speed", tostring(ev.mod) .. ":" .. tostring(ev.id))
		check("EVENT source is \"script\" for a change a script made", ev.source == "script", tostring(ev.source))
		check("EVENT old and new carry the values as text", tonumber(ev.old) == 0.5 and tonumber(ev.new) == 2.5, tostring(ev.old) .. " -> " .. tostring(ev.new))
		check("EVENT type names the setting's kind", ev.type == "slider", tostring(ev.type))
	end

	local seen = eventsSeen()
	check("BOUNDARY out of range is refused", sam_set_setting("slot1_speed", 9) == false, "9")
	check("and the value is unchanged", near(sam_get_setting("slot1_speed"), 2.5), tostring(sam_get_setting("slot1_speed")))
	check("and no event fired for the refusal", eventsSeen() == seen, eventsSeen() .. " event(s)")
	check("BOUNDARY below the minimum is refused too", sam_set_setting("slot1_speed", 0) == false, "0")
	check("BOUNDARY a string is refused for a slider", sam_set_setting("slot1_speed", "fast") == false, "\"fast\"")
	check("BOUNDARY a boolean is refused for a slider", sam_set_setting("slot1_speed", true) == false, "true")
	check("BOUNDARY no value at all is refused", sam_set_setting("slot1_speed") == false, "nil")
	check("setting the value already in force is true", sam_set_setting("slot1_speed", 2.5) == true, "2.5 again")
	check("and fires nothing", eventsSeen() == seen, eventsSeen() .. " event(s)")

	check("a value between steps is accepted", sam_set_setting("slot1_speed", 1.23) == true, "1.23")
	check("CONSEQUENCE and snapped onto the step the mod declared", near(sam_get_setting("slot1_speed"), 1.2), tostring(sam_get_setting("slot1_speed")))
	check("a whole number comes back as a whole number", sam_set_setting("slot1_speed", 3) == true and sam_get_setting("slot1_speed") == 3, tostring(sam_get_setting("slot1_speed")))

	local entry = findSetting(sam_list_settings(), "slot1_speed")
	check("sam_list_settings describes the slider", entry ~= nil and entry.type == "slider" and entry.label == "Slot 1 speed", entry and (entry.type .. " / " .. tostring(entry.label)) or "missing")
	if entry then
		check("with its range, step and default", near(entry.min, 0.1) and near(entry.max, 8) and near(entry.step, 0.1) and near(entry.default, 0.5),
			tostring(entry.min) .. ".." .. tostring(entry.max) .. " step " .. tostring(entry.step) .. " default " .. tostring(entry.default))
		check("and the value in force", entry.value == 3, tostring(entry.value))
		check("and no options, because it is not a dropdown", entry.options == nil, tostring(entry.options))
	end
end

local function toggles()
	sam_log("======== settings checks: pass 3, a toggle ========")
	check("a toggle registers with a boolean default", sam_register_setting("hud", { type = "toggle", label = "Show the speed on the HUD", default = true }) == true, "hud")
	sam_set_setting("hud", true)
	events = {}
	check("sam_get_setting answers a boolean", sam_get_setting("hud") == true, tostring(sam_get_setting("hud")))
	check("a toggle accepts false", sam_set_setting("hud", false) == true, "false")
	check("CONSEQUENCE and now reads false", sam_get_setting("hud") == false, tostring(sam_get_setting("hud")))
	local ev = lastEvent()
	check("EVENT old/new are \"true\"/\"false\" for a toggle", ev ~= nil and ev.old == "true" and ev.new == "false", ev and (ev.old .. " -> " .. ev.new) or "no event")
	check("BOUNDARY a number is refused for a toggle", sam_set_setting("hud", 1) == false, "1")
	check("BOUNDARY a string is refused for a toggle", sam_set_setting("hud", "yes") == false, "\"yes\"")
	check("and the value is unchanged", sam_get_setting("hud") == false, tostring(sam_get_setting("hud")))
	check("BOUNDARY a toggle declared with a number default is refused at registration",
		sam_register_setting("hud2", { type = "toggle", label = "Bad", default = 1 }) == false, "default = 1")
	check("BOUNDARY a toggle with no default is refused at registration",
		sam_register_setting("hud3", { type = "toggle", label = "Bad" }) == false, "no default")
	sam_set_setting("hud", true)
end

local function dropdowns()
	sam_log("======== settings checks: pass 4, a dropdown ========")
	check("a dropdown registers with options and a default among them",
		sam_register_setting("mode", { type = "dropdown", label = "Mode", options = { "walk", "run", "sprint" }, default = "run" }) == true, "mode")
	sam_set_setting("mode", "run")
	events = {}
	check("sam_get_setting answers the option", sam_get_setting("mode") == "run", tostring(sam_get_setting("mode")))
	check("BOUNDARY an option not in the list is refused", sam_set_setting("mode", "fly") == false, "\"fly\"")
	check("and the value is unchanged", sam_get_setting("mode") == "run", tostring(sam_get_setting("mode")))
	check("BOUNDARY the match is exact, not case-insensitive", sam_set_setting("mode", "RUN") == false, "\"RUN\"")
	check("an option in the list is accepted", sam_set_setting("mode", "sprint") == true, "\"sprint\"")
	check("CONSEQUENCE and now reads it", sam_get_setting("mode") == "sprint", tostring(sam_get_setting("mode")))
	check("BOUNDARY a number is refused for a dropdown", sam_set_setting("mode", 2) == false, "2")
	local entry = findSetting(sam_list_settings(), "mode")
	check("sam_list_settings lists the options in order",
		entry ~= nil and entry.options ~= nil and #entry.options == 3 and entry.options[1] == "walk" and entry.options[3] == "sprint",
		entry and entry.options and table.concat(entry.options, ", ") or "missing")
	check("BOUNDARY a dropdown whose default is not an option is refused at registration",
		sam_register_setting("mode2", { type = "dropdown", label = "Bad", options = { "a", "b" }, default = "c" }) == false, "default c of a, b")
	check("BOUNDARY a dropdown with no options is refused at registration",
		sam_register_setting("mode3", { type = "dropdown", label = "Bad", default = "a" }) == false, "no options")
	check("a dropdown with no default takes its first option",
		sam_register_setting("mode4", { type = "dropdown", label = "First wins", options = { "a", "b" } }) == true and sam_get_setting("mode4") == "a",
		tostring(sam_get_setting("mode4")))
	sam_set_setting("mode", "run")
end

local function numbersAndText()
	sam_log("======== settings checks: pass 5, a number and a text ========")
	check("a number registers with an optional range", sam_register_setting("cap", { type = "number", label = "Cap", min = 1, max = 100, default = 10 }) == true, "cap")
	sam_set_setting("cap", 10)
	check("BOUNDARY above its max is refused", sam_set_setting("cap", 150) == false, "150")
	check("in range is accepted", sam_set_setting("cap", 42) == true and sam_get_setting("cap") == 42, tostring(sam_get_setting("cap")))
	check("a number with no range accepts anything finite",
		sam_register_setting("free", { type = "number", label = "Free", default = 0 }) == true and sam_set_setting("free", -12345.5) == true, tostring(sam_get_setting("free")))
	check("BOUNDARY a number's default outside its own range is refused at registration",
		sam_register_setting("cap2", { type = "number", label = "Bad", min = 1, max = 10, default = 11 }) == false, "default 11 of 1..10")
	-- The limits the General tab can hold: the widget counts slider positions in float, and a
	-- handle walks them one at a time, so a range past 1e9 or more than a million steps is
	-- refused at registration rather than drawn as a slider nobody can move.
	check("BOUNDARY a slider whose range is beyond 1e9 is refused at registration",
		sam_register_setting("bad8", { type = "slider", label = "Bad", min = 0, max = 1e39, default = 1 }) == false, "max 1e39")
	check("BOUNDARY a slider with more than 1,000,000 steps is refused at registration",
		sam_register_setting("bad9", { type = "slider", label = "Bad", min = 0, max = 1e7, step = 1, default = 0 }) == false, "1e7 steps of 1")
	check("BOUNDARY a number with a NaN bound is refused at registration (NaN used to disable the bound silently)",
		sam_register_setting("bad10", { type = "number", label = "Bad", min = 0/0, default = 1 }) == false, "min NaN")

	check("a text registers, and may leave the default out", sam_register_setting("name", { type = "text", label = "Name" }) == true, "name")
	check("and starts empty", sam_get_setting("name") == "", "'" .. tostring(sam_get_setting("name")) .. "'")
	check("a text accepts a string", sam_set_setting("name", "world") == true and sam_get_setting("name") == "world", tostring(sam_get_setting("name")))
	check("BOUNDARY a text longer than the field holds (31) is refused", sam_set_setting("name", string.rep("x", 40)) == false, "40 x's")
	check("BOUNDARY a number is refused for a text", sam_set_setting("name", 5) == false, "5")
	sam_set_setting("cap", 10)
	sam_set_setting("name", "")
end

local function refusals()
	sam_log("======== settings checks: pass 6, bad declarations and unknown ids ========")
	check("BOUNDARY an unknown type is refused", sam_register_setting("bad1", { type = "knob", label = "Bad", default = 1 }) == false, "knob")
	check("BOUNDARY a table without a type is refused", sam_register_setting("bad2", { label = "Bad", default = 1 }) == false, "no type")
	check("BOUNDARY a slider without a range is refused", sam_register_setting("bad3", { type = "slider", label = "Bad", default = 1 }) == false, "no min/max")
	check("BOUNDARY a slider whose max is not above its min is refused", sam_register_setting("bad4", { type = "slider", label = "Bad", min = 5, max = 5, default = 5 }) == false, "5..5")
	check("BOUNDARY a slider whose default is outside its range is refused", sam_register_setting("bad5", { type = "slider", label = "Bad", min = 0, max = 1, default = 2 }) == false, "default 2 of 0..1")
	check("BOUNDARY a slider with a string default is refused", sam_register_setting("bad6", { type = "slider", label = "Bad", min = 0, max = 1, default = "half" }) == false, "\"half\"")
	check("BOUNDARY a second argument that is not a table is refused", sam_register_setting("bad7", "slider") == false, "\"slider\"")
	check("BOUNDARY an id with a space is refused", sam_register_setting("bad 8", { type = "toggle", label = "Bad", default = true }) == false, "'bad 8'")
	check("BOUNDARY an empty id is refused", sam_register_setting("", { type = "toggle", label = "Bad", default = true }) == false, "''")
	check("none of the refused declarations was listed", findSetting(sam_list_settings(), "bad1") == nil and findSetting(sam_list_settings(), "bad7") == nil, #sam_list_settings() .. " listed")
	check("sam_get_setting of an id that was never registered is nil", sam_get_setting("nope") == nil, tostring(sam_get_setting("nope")))
	check("sam_set_setting of an id that was never registered is false", sam_set_setting("nope", 1) == false, "nope")
	check("a label left out falls back to the id",
		sam_register_setting("nolabel", { type = "toggle", default = false }) == true and findSetting(sam_list_settings(), "nolabel").label == "nolabel",
		tostring(findSetting(sam_list_settings(), "nolabel") and findSetting(sam_list_settings(), "nolabel").label))
end

local function finish()
	-- Left at 2.5 on purpose, with a marker beside it: the next run reads the value back at
	-- registration and, because the marker says a run came before, goes red if it is not 2.5.
	-- The marker is written only once the value is really in force, so it never promises a
	-- value that was refused.
	if sam_set_setting("slot1_speed", 2.5) then
		if not sam_save_data("settingstest_ran", { left = 2.5 }) then
			sam_log("WARN  the run marker could not be written; the next run will count as a first run")
		end
	end
	sam_log("================================================")
	sam_log(string.format("SETTINGS RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_log("================================================")
	sam_log("Now look: Escape > Settings > Controls > Bindings has \"Speed slot 1\" (Keypad 0), \"Speed slot 2\""
		.. " (Keypad 1) and \"Speed slot 4\" under Settings Test, and Settings > General ends in MOD SETTINGS with"
		.. " a slider (2.5), a toggle (on), a dropdown (run), a number (10) and an empty text. Rebind a slot, move"
		.. " the slider, press Confirm, and the next run reports your key and your value; Discard changes nothing.")
	-- An unattended run (barony.exe -samtest=SettingsTest) ends here, with the exit code taken
	-- from `fail`. In an ordinary game this does nothing at all and returns false.
	sam_test_done(pass, fail)
end

--------------------------------------------------------------------------------
local ran = false

function on_event(e)
	if e.name == "mod.on_setting_changed" then
		events[#events + 1] = { mod = e.mod, id = e.id, type = e.type, old = e.old, new = e.new, source = e.source }
	elseif e.name == "game.on_game_start" and not ran then
		ran = true
		pass, fail, skip, failures, events = 0, 0, 0, {}, {}
		actions()
		sliders()
		toggles()
		dropdowns()
		numbersAndText()
		refusals()
		finish()
	end
end
