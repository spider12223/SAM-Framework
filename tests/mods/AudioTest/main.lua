-- AudioTest: proves mod sounds and music reach the engine, not just the registry.
--
-- WHAT A SCRIPT CAN MEASURE, AND WHAT IT CANNOT.
-- Music is measurable: sam_get_music() reads the track the engine's music channel is actually
-- playing, so "the forced track is playing", "it let go", "the floor plays its own track" and "a
-- monster's theme took over" are all checked against what is ON THE CHANNEL, not what was asked.
-- A looping sound is measurable too: sam_stop_sound() counts the channels it really stopped.
--
-- A replacement is not: nothing reports which file a vanilla sound resolved to. Those are checked
-- by ear (the mod description says what to listen for) and by sam_log.txt, which names every
-- replacement it made. This file says so rather than asserting something it cannot see.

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

local function joined(list)
	local t = {}
	for _, v in ipairs(list or {}) do t[#t + 1] = tostring(v) end
	return table.concat(t, ", ")
end

-- The floors mod.json gives "floorsong". Kept in step by hand.
local SONG_FLOORS = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true }

local state = {}
local p2, p3, p4, p5, p6, p7

-- Timers survive the stairs and `state` does not: each timer remembers the run that set it.
local function later(id, ticks, fn)
	local run = state
	sam_set_timer(id, ticks, function() if state == run then fn() end end)
end

local function spotNear(px, py, rmin, rmax)
	for r = rmin, rmax do
		for dx = -r, r do
			for dy = -r, r do
				if (math.abs(dx) == r or math.abs(dy) == r) and sam_is_spawnable(px + dx, py + dy) then
					return px + dx, py + dy
				end
			end
		end
	end
	return nil, nil
end

--------------------------------------------------------------------------------
local function phase1(player)
	sam_log("======== audio checks: pass 1, what loaded ========")
	local me = sam_get_player_uid(player)
	local px, py = sam_get_position(me)
	state.player, state.me, state.px, state.py = player, me, px, py

	local sounds = sam_list_sounds()
	check("a file in sounds/ is a sound with no JSON at all", has(sounds, "audiotest:beep"), joined(sounds))
	check("a real .ogg from the folder loaded too", has(sounds, "audiotest:rise"), "sounds/rise.ogg")
	check("a mod.json sound with two variant files is one sound", has(sounds, "audiotest:chime"), "chime")
	check("a replacement is not listed as a sound of its own",
		not has(sounds, "audiotest:pickupitem") and not has(sounds, "audiotest:swingweapon"), "PickupItem, SwingWeapon")
	-- chime_a and chime_b are chime's variants and whoosh is the swing replacement's audio. The first
	-- run registered each of them AGAIN as a sound of its own, because they sit in the sounds/ folder.
	check("REGRESSION a folder file mod.json already uses is not also a sound of its own",
		not has(sounds, "audiotest:chime_a") and not has(sounds, "audiotest:chime_b") and not has(sounds, "audiotest:whoosh"),
		joined(sounds))

	local music = sam_list_music()
	check("a file in music/ is a track with no JSON at all", has(music, "audiotest:boss"), joined(music))
	check("mod.json's floor track is a track, not a duplicate of the folder file",
		has(music, "audiotest:floorsong") and #music == 3, #music .. " track(s)")
	check("a music replacement is not listed as a track", not has(music, "audiotest:shop"), "shop")

	check("sam_play_sound plays a folder sound by its bare name", sam_play_sound("beep") == true, "beep")
	check("sam_play_sound plays a mod.json sound by its full id", sam_play_sound("audiotest:chime") == true, "chime")
	check("BOUNDARY an unknown sound is refused, not played as silence", sam_play_sound("audiotest:nope") == false, "nope")
	if px ~= nil then
		check("sam_play_sound_at takes a sound name", sam_play_sound_at("chime", px, py) == true, "chime")
		check("BOUNDARY sam_play_sound_at refuses an unknown name", sam_play_sound_at("nope", px, py) == false, "nope")
	end

	-- A looping sound used to run until the floor changed. The count is channels really stopped.
	sam_play_sound("rain")
	local stopped = sam_stop_sound("rain")
	check("CONSEQUENCE sam_stop_sound stopped the looping sound that was playing", stopped >= 1, tostring(stopped) .. " channel(s)")
	check("and a second stop finds nothing left to stop", sam_stop_sound("rain") == 0, tostring(sam_stop_sound("rain")))
	check("BOUNDARY stopping an unknown sound answers 0", sam_stop_sound("nope") == 0, "nope")

	sam_log("---- pass 2 in three seconds, once the floor's music has started ----")
	later("audiotest_p2", 150, function() p2() end)
end

-- What the floor plays, then a script taking over.
p2 = function()
	sam_log("======== audio checks: pass 2, the floor and a forced track ========")
	local now = sam_get_music()
	sam_log("....  this floor is playing: " .. tostring(now) .. " (floor " .. tostring(sam_get_floor()) .. ")")
	if SONG_FLOORS[sam_get_floor()] then
		check("FLOOR this floor plays the mod's floor track instead of its own", now == "audiotest:floorsong", tostring(now))
	else
		note("this floor is not one the floor track names, so it was not checked")
	end

	-- The JS half, cross-checked.
	if sam_get_player_data(0, "audiotest_js_ran") == "yes" then
		check("PARITY js listed the same sounds and tracks and refused the same unknowns",
			sam_get_player_data(0, "audiotest_js_ok") == "yes", tostring(sam_get_player_data(0, "audiotest_js_ok")))
	else
		note("the JS half did not run, so its parity check did not happen")
	end

	check("sam_play_music starts a mod track for everyone", sam_play_music("boss", 0.5) == true, "boss")
	check("BOUNDARY an unknown track is refused", sam_play_music("nope") == false, "nope")
	later("audiotest_p3", 100, function() p3() end)
end

p3 = function()
	check("CONSEQUENCE the forced track is what the music channel is playing", sam_get_music() == "audiotest:boss", tostring(sam_get_music()))
	check("sam_stop_music hands the music back", sam_stop_music() == true, "stopped")
	check("and a second stop has nothing to hand back", sam_stop_music() == false, "nothing")
	check("a track of the game itself plays by its name", sam_play_music("game:minotaur", 0) == true, "game:minotaur")
	check("BOUNDARY a game track there is not is refused", sam_play_music("game:nope") == false, "game:nope")
	local mine = true
	for _, id in ipairs(sam_list_music()) do if id:sub(1, 5) == "game:" then mine = false end end
	check("and the list still holds only what mods declare", mine, #sam_list_music() .. " tracks")
	later("audiotest_p3b", 60, function()
		check("CONSEQUENCE the game's track is what plays, by the game's own name", sam_get_music() == "minotaur00", tostring(sam_get_music()))
		check("and it is handed back like any other", sam_stop_music() == true, "stopped")
		later("audiotest_p4", 200, function() p4() end)
	end)
end

-- Released: the game's own choice again. Then a monster's theme.
p4 = function()
	local now = sam_get_music()
	check("CONSEQUENCE after the release the forced track is gone", now ~= "audiotest:boss", tostring(now))
	if SONG_FLOORS[sam_get_floor()] then
		check("and the floor's own track came back", now == "audiotest:floorsong", tostring(now))
	end
	local x, y = spotNear(state.px, state.py, 3, 7)
	local rat = x and sam_spawn_monster(x, y, "audiotest:dire_rat") or nil
	check("a mod monster with its own sounds and a theme was spawned", rat ~= nil, tostring(rat))
	if rat == nil then later("audiotest_p6", 10, function() p6() end) return end
	state.rat = rat
	sam_log("....  listen: when the Dire Rat notices you it chimes instead of squeaking")
	later("audiotest_p5", 150, function() p5() end)
end

p5 = function()
	check("THEME a monster with \"music\" takes the music while it lives", sam_get_music() == "audiotest:boss", tostring(sam_get_music()))
	sam_log("....  listen: the Dire Rat dies with a beep instead of its own death sound")
	sam_kill_monster(state.rat)
	later("audiotest_p6", 200, function() p6() end)
end

-- The theme lets go; then a track that does not loop hands the music back by itself.
p6 = function()
	if state.rat ~= nil then
		check("THEME and lets go when it dies", sam_get_music() ~= "audiotest:boss", tostring(sam_get_music()))
	end
	check("a track that does not loop can be played as a sting", sam_play_music("sting", 0, false) == true, "sting")
	later("audiotest_p7", 60, function() p7() end)
end

p7 = function()
	check("the sting is playing", sam_get_music() == "audiotest:sting", tostring(sam_get_music()))
	later("audiotest_p8", 200, function()
		check("STING a track that does not loop hands the music back when it ends",
			sam_get_music() ~= "audiotest:sting", tostring(sam_get_music()))
		sam_log("================================================")
		sam_log(string.format("AUDIO RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
		for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
		sam_log("================================================")
		sam_log("Now listen: swing a weapon (a falling whoosh), pick up an item (a high blip), cast a spell"
			.. " (a chime), and walk into a shop (a bright three-note loop). sam_log.txt names every"
			.. " replacement that loaded: 'Casting' must say 4 sounds, because a name that is both a group"
			.. " and one sound in it means the whole group.")
		-- An unattended run (barony.exe -samtest=AudioTest) ends here, with the exit code taken
		-- from `fail`. In an ordinary game this does nothing at all and returns false, which is
		-- why it is safe to leave in a mod people play.
		sam_test_done(pass, fail)
	end)
end

--------------------------------------------------------------------------------
function on_event(e)
	if e.name == "game.on_level_entered" and e.floor ~= nil then
		local key = "audiotest_ran_" .. tostring(e.floor)
		if sam_get_player_data(0, key) == "1" then return end
		sam_set_player_data(0, key, "1")
		pass, fail, skip, failures = 0, 0, 0, {}
		state = {}
		sam_set_player_data(0, "audiotest_js_ran", "")
		phase1(e.player or 0)
	end
end
