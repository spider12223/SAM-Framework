-- Map Script Test: what a map maker writes in a Text Source reaches the mods.
--   tools/run_mod_test.sh MapScriptTest   ->  PASS, exit code 0     (the map: make_map.py)

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local seen, wait = {}, nil
local function all(script)
	local n, last = 0, nil
	for _, e in ipairs(seen) do if e.script == script then n, last = n + 1, e end end
	return n, last or {}
end

function on_event(e)
	if e.name == "game.on_game_start" and not wait then
		check("the trip starts", sam_travel_to_map("samscripts") == true)
	elseif e.name == "world.on_map_script" then
		seen[#seen + 1] = { script = e.script, args = e.args, x = e.x, y = e.y, uid = e.uid }
		-- a handler may remove the very thing the script is attached to
		if e.script == "mapscript:item" then sam_remove_entity(e.uid) end
	elseif e.name == "game.on_level_entered" and sam_get_level_info().map == "samscripts" then wait = 100
	end
end

function on_tick()
	if not wait then return end
	wait = wait - 1
	if wait ~= 0 then return end
	local n, e = all("mapscript:hello")
	check("a script with arguments runs once", n == 1, n)
	check("with its arguments and its tile", e.args == "3,goblin,a:b" and e.x == 3 and e.y == 3 and e.uid == nil, tostring(e.args) .. " at " .. tostring(e.x) .. "," .. tostring(e.y) .. " uid " .. tostring(e.uid))
	n, e = all("mapscript:plain")
	check("a script without arguments runs too", n == 1 and e.args == "", n)
	n, e = all("mapscript:item")
	check("an attached script runs once for each thing", n == 2 and e.uid ~= nil, n)
	check("each with its own uid", n == 2 and seen[1] ~= nil and (function() local u = {} for _, s in ipairs(seen) do if s.uid then u[s.uid] = true end end local c = 0 for _ in pairs(u) do c = c + 1 end return c end)() == 2)
	check("the rest of the line runs after the things are gone", (all("mapscript:after")) == 1, (all("mapscript:after")))
	check("a script nothing powered stays silent", (all("mapscript:power")) == 0)
	check("a Text Source without @script stays a message", (all("mapscript:notascript")) == 0)
	sam_log(string.format("MAP SCRIPT RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end
