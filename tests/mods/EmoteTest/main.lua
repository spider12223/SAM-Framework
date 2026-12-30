-- EmoteTest: a race's "emote_sounds", the noise its player makes on a Use that hits nothing. The game takes
-- that noise from the body (a salamander growls, a dryad creaks, a skeleton rattles) and the human body
-- makes none. Run once per race:
--
--   tools/run_mod_test.sh EmoteTest --race emotetest:purrkin --class rogue --keep-log /tmp/et.log
--   tools/run_mod_test.sh EmoteTest --race emotetest:rattlekin --class rogue --keep-log /tmp/et.log
--   tools/run_mod_test.sh EmoteTest --race emotetest:hushed --class rogue --keep-log /tmp/et.log
--   bash tests/EmoteTest/check_log.sh /tmp/et.log    (after each)
--
-- The player looks at the ceiling, where there is nothing to use, and taps Use. sam_stop_sound answers how
-- many copies of a sound it stopped on this machine, so it says whether one of the race's sounds is playing.
--   purrkin (human body, purr and hiss): a Use plays one; a second Use at once plays nothing (the game waits
--     five seconds between noises); after the wait, one plays again.
--   rattlekin (skeleton body, purr): a Use plays it; a second Use 1.5 seconds later plays nothing, although the
--     skeleton's own noise may repeat every second: a race's own sound always waits five; then it plays again.
--   hushed (goblin body, one sound no mod registers): a Use plays none of the mod's sounds. That it is not the
--     goblin's grunt either is check_log.sh's: sam_test.cpp logs the engine's answer as "silent".
-- On an exe without emote_sounds (3.12.2 and before) nothing of the race's plays, and the log line is missing.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local played = { purr = 0, hiss = 0 }
local function stopEmote()
	local p = sam_stop_sound("emotetest:purr") or 0
	local h = sam_stop_sound("emotetest:hiss") or 0
	played.purr = played.purr + p
	played.hiss = played.hiss + h
	return p + h
end

local function later(ticks, fn) sam_set_timer("emotetest_" .. tostring(fn), ticks, fn) end

local race
local function finish()
	sam_release_input(0)
	sam_log(string.format("EMOTE RESULT: %d passed, %d FAILED (race %s, purr %d, hiss %d)", pass, fail,
		tostring(race), played.purr, played.hiss))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

-- Tap Use, then see what is playing 8 ticks later.
local function tapUse(then_)
	sam_press_input(0, "Use", 2)
	later(8, function() then_(stopEmote()) end)
end

local SCENARIOS = {
	["emotetest:purrkin"] = function()
		tapUse(function(n)
			check("a Use on nothing plays one of the race's emote sounds", n >= 1, n .. " playing")
			tapUse(function(n2)
				check("a second Use at once plays nothing (the game waits five seconds)", n2 == 0, n2 .. " playing")
				later(260, function()
					tapUse(function(n3)
						check("after the wait, a Use plays one again", n3 >= 1, n3 .. " playing")
						finish()
					end)
				end)
			end)
		end)
	end,
	["emotetest:rattlekin"] = function()
		tapUse(function(n)
			check("on a skeleton body, a Use on nothing plays the race's sound", n >= 1, n .. " playing")
			later(75, function()
				tapUse(function(n2)
					check("1.5 seconds later a Use plays nothing: the race's sound waits five seconds, not the skeleton's one",
						n2 == 0, n2 .. " playing")
					later(200, function()
						tapUse(function(n3)
							check("after five seconds, a Use plays it again", n3 >= 1, n3 .. " playing")
							finish()
						end)
					end)
				end)
			end)
		end)
	end,
	["emotetest:hushed"] = function()
		tapUse(function(n)
			check("a race whose only emote sound is unregistered plays none of the mod's sounds", n == 0, n .. " playing")
			finish()
		end)
	end,
}

local function run()
	race = sam_get_race(0)
	local scenario = SCENARIOS[race]
	if not scenario then
		check("the run plays one of the test's races (--race emotetest:purrkin, rattlekin or hushed)", false, race)
		finish()
		return
	end
	-- Look up, so Use finds nothing: a wall torch or an item in front would be USED instead, and a Use that
	-- hits something makes no noise.
	sam_hold_input(0, "Look Up")
	later(40, function()
		sam_release_input(0, "Look Up")
		scenario()
	end)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then later(50, run) end
end
