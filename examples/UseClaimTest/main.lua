-- Use Claim Test: a claimed use on your own companion fires player.on_use_entity, unattended.
--
--   tools/run_mod_test.sh UseClaimTest --modifiers shift,none,shift   ->  PASS, exit code 0
--
-- --modifiers stands in for the held keys: each claimed-use decision on player 0's own follower takes the next
-- entry (shift, then nothing, then shift). A use on a monster that is not yours never reads the list.
--
--   1. the claim and its refusals (top level, as a real mod would claim);
--   2. a human B follows player 0, one tile ahead; player 0 faces it and presses Use: the event fires with Shift;
--      and fires it exactly once (counted over the 50 ticks after the press);
--   3. Use on B again, no modifier this time: nothing fires;
--   4. B is moved aside and a wild goblin W stands one tile ahead; Use with Shift: nothing fires.

local claimed = sam_claim_use("own_follower", "shift")

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local b, w
local got = nil
local gotCount = 0   -- events since the last Use press
local stage, ticksLeft = 0, nil

local function show(e)
	if not e then return "nothing" end
	return string.format("player=%s uid=%s target=%s shift=%s ctrl=%s alt=%s",
		tostring(e.player), tostring(e.uid), tostring(e.target), tostring(e.shift), tostring(e.ctrl), tostring(e.alt))
end

-- spawn `name` one tile from player 0 and turn player 0 to face it
local function spawnAhead(name)
	local px, py = sam_get_position(sam_get_player_uid(0))
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		local uid = sam_spawn_monster(px + d[1], py + d[2], name)
		if uid then return uid end
	end
end
local function face(uid)
	local px, py = sam_get_position(sam_get_player_uid(0))
	local x, y = sam_get_position(uid)
	if not x then return false end
	return sam_set_facing(0, math.atan(y - py, x - px))
end

local function claims()
	check("the claim is accepted", claimed == true, claimed)
	check("claiming twice is fine", sam_claim_use("own_follower", "shift") == true)
	check("an unknown target is refused", sam_claim_use("door", "shift") == false)
	check("an unknown modifier is refused", sam_claim_use("own_follower", "meta") == false)
	b = spawnAhead("human")
	check("B spawns one tile away and follows player 0", b ~= nil and sam_make_follower(0, b) == true, b)
end

local function useB()
	got = nil
	gotCount = 0
	sam_log("B " .. tostring(b) .. " leader " .. tostring(b and sam_get_follower_leader(b)))
	face(b)
	sam_press_input(0, "Use")
end

local function afterShiftUse()
	check("Shift + use on your companion fires the event", got and got.player == 0 and got.uid == b
		and got.target == "own_follower" and got.shift == 1 and got.ctrl == 0 and got.alt == 0, show(got))
	check("Shift + use fires the event exactly once", gotCount == 1, gotCount .. " events in 50 ticks")
	useB()
end

local function afterPlainUse()
	check("use with no modifier fires nothing", got == nil, show(got))
	got = nil
	sam_move_entity(b, 0, 3)
	sam_move_entity(b, 3, 0)
	w = spawnAhead("goblin")
	check("a wild goblin spawns one tile away", w ~= nil and sam_get_follower_leader(w) == nil, w)
	if w then face(w) end
	sam_press_input(0, "Use")
end

local function afterWildUse()
	check("Shift + use on a monster that is not yours fires nothing", got == nil, show(got))
	if w then sam_kill_monster(w) end
	sam_log(string.format("USE CLAIM RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

-- { stage function, ticks to wait after it }
local stages = { { claims, 50 }, { useB, 50 }, { afterShiftUse, 50 }, { afterPlainUse, 50 }, { afterWildUse } }

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and stage == 0 then
		stage, ticksLeft = 1, 50
	elseif e.name == "player.on_use_entity" then
		gotCount = gotCount + 1
		got = { player = e.player, uid = e.uid, target = e.target, shift = e.shift, ctrl = e.ctrl, alt = e.alt }
	end
end

local ticksRun = 0
function on_tick()
	ticksRun = ticksRun + 1
	if stage == 0 or not stages[stage] then return end
	if ticksRun > 3000 then
		check("the test finished in time", false, "stuck at stage " .. stage)
		stages = {}
		sam_log(string.format("USE CLAIM RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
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
