-- Speech Bubble Test: sam_show_speech_bubble, unattended.
--
--   tools/run_mod_test.sh SpeechBubbleTest        ->  PASS, exit code 0
--
-- The call answers true only when Barony's own bubble is up over the creature, so the checks can
-- trust the answer. What it looks like, and a second machine, are checked by hand.

local pass, fail = 0, 0
local function check(name, got, want)
	if got == want then pass = pass + 1 else fail = fail + 1 end
	sam_log((got == want and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(got) .. ")")
end

-- A missing function is a failed check, not a script error, so the test also runs on an older S.A.M.
local function show(player, uid, text)
	if not sam_show_speech_bubble then return "no such function" end
	return sam_show_speech_bubble(player, uid, text)
end

local function spawnNear(name)
	local px, py = sam_get_position(sam_get_player_uid(0))
	for _, d in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 1, 1 }, { -1, -1 } }) do
		local uid = sam_spawn_monster(px + d[1], py + d[2], name)
		if uid then return uid end
	end
end

local ticksLeft, step, human, gone = nil, 0, nil, nil

local steps = {
	function()
		human, gone = spawnNear("human"), spawnNear("rat")
		if gone then sam_remove_entity(gone) end
		return 10
	end,
	function()
		check("a bubble is shown", show(0, human, "Good day."), true)
		check("it can be shown again at once", show(0, human, "Excuse me."), true)
		check("a %s in the text is harmless", show(0, human, "100% %s %n %d"), true)
		check("a long text is shown", show(0, human, string.rep("word ", 400)), true)
		check("a creature that is gone is refused", show(0, gone or 0, "Good day."), false)
		check("uid 0 is refused", show(0, 0, "Good day."), false)
		check("an empty text is refused", show(0, human, ""), false)
		check("a missing text is an error", (pcall(show, 0, human)), false)
		check("an empty player slot is refused", show(3, human, "Good day."), false)
		check("a player that cannot exist is refused", show(9, human, "Good day."), false)
		check("a negative player is refused", show(-1, human, "Good day."), false)
		return 100   -- the bubbles are drawn meanwhile: a crash there fails the run
	end,
	function()
		sam_log(string.format("SPEECH BUBBLE RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end,
}

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and not ticksLeft then ticksLeft = 50 end
end

function on_tick()
	if not ticksLeft then return end
	ticksLeft = ticksLeft - 1
	if ticksLeft > 0 then return end
	step = step + 1
	if steps[step] then ticksLeft = steps[step]() end
end
