-- MomentumTest: sam_stop_momentum(player [, ticks]).
--
--   tools/run_mod_test.sh MomentumTest,MomentumTestJS --timeout 240
--
-- A modder's leap moved the player with sam_move_entity, and the walking momentum left over from before the
-- leap pushed them off its path. The checks read the engine's own velocity (sam_get_velocity) and the exact
-- position (sam_get_position_precise, in world pixels; converted to tiles here):
--   1. CONTROL. Walk, let go of the key: two ticks later the player still has momentum, and slides on. This is
--      what the function is for, and it shows the test can see it.
--   2. STOP. Walk, let go and call sam_stop_momentum: two ticks later there is no momentum, and no slide.
--   3. HOLD. sam_stop_momentum(0, 75) with Move Forward held: 40 ticks later nobody has moved and the velocity
--      never left 0; sam_move_entity still moves the player half a tile; and the held key first moves the
--      player again 75 ticks after the call (74 to 78 allowed for where the call falls in a tick).
--   4. EARLY. A hold of 3000 ticks, then a call with no ticks: the key walks at once. A negative count stops
--      nothing past the call: the key walks at once.
--   5. SHOVES. sam_apply_force moves a player with no hold; during a hold it does nothing, and a shove made
--      just before a stop in the same tick is wiped by it.
--   6. REFUSALS and JAVASCRIPT. A player not on this machine is refused; the JavaScript twin starts a hold of
--      60 ticks (the key first moves the player again 60 ticks after, 59 to 63 allowed) and is refused the
--      same player.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local me, yaw
local dir = { 1, 0 }
local step, stepT
local rec = {}
local js
local clock = 0   -- on_tick count, to time a hold from its call

local function speed()
	local vx, vy = sam_get_velocity(me)
	if not vx then return -1 end
	return math.sqrt(vx * vx + vy * vy)
end
local function pos()   -- in tiles: sam_get_position_precise answers in world pixels, 16 to a tile
	local x, y = sam_get_position_precise(me)
	return x / 16, y / 16
end
local function since(x0, y0)
	local x, y = pos()
	return math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2)
end

local function finish()
	sam_release_input(0)
	if type(sam_stop_momentum) == "function" then sam_stop_momentum(0) end
	sam_log(string.format("MOMENTUM RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function openRun(px, py, dx, dy)
	local n = 0
	for i = 1, 4 do
		if sam_is_spawnable(px + dx * i, py + dy * i) then n = n + 1 else break end
	end
	return n
end

local function face(back)
	sam_set_facing(0, back and (yaw + math.pi) or yaw)
end

-- Walk with the key held for `ticks`, then go to `nextStep`.
local function walkFor(back, ticks, nextStep)
	face(back)
	rec.x0, rec.y0 = pos()
	sam_hold_input(0, "Move Forward")
	step, stepT = nextStep, ticks
end

local function start()
	me = sam_get_player_uid(0)
	local have = type(sam_stop_momentum) == "function"
	check("sam_stop_momentum exists", have, have)
	if not have then finish(); return end
	check("REFUSAL: a player not on this machine is refused", sam_stop_momentum(3) == false, "")

	-- The longest open stretch of floor, so walking there and back has room.
	local px, py = sam_get_position(me)
	local bestRun = -1
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		local r = openRun(px, py, d[1], d[2])
		if r > bestRun then dir, bestRun = d, r end
	end
	check("an open stretch of floor to walk on (2+ tiles)", bestRun >= 2, bestRun)
	yaw = math.atan(dir[2], dir[1])
	walkFor(false, 15, "control_walk")
end

local function onStep()
	if step == "control_walk" then
		if stepT > 0 then return end
		rec.walking = speed()
		rec.walked = since(rec.x0, rec.y0)   -- how far 15 ticks of walking go; later checks scale by it
		check("CONTROL: holding Move Forward walks the player", rec.walked > 0.1, string.format("%.3f tiles in 15 ticks", rec.walked))
		sam_release_input(0, "Move Forward")
		rec.x0, rec.y0 = pos()
		step, stepT = "control_coast", 2
	elseif step == "control_coast" then
		if stepT > 0 then return end
		local v = speed()
		check("CONTROL: walking momentum lasts two ticks after the key is let go", rec.walking > 0.1 and v > 0.05,
			string.format("%.3f while walking, %.3f two ticks later", rec.walking, v))
		step, stepT = "control_slide", 10
	elseif step == "control_slide" then
		if stepT > 0 then return end
		rec.slide = since(rec.x0, rec.y0)
		check("CONTROL: and the player slides on after letting go", rec.slide > 0.03, string.format("%.3f tiles in 12 ticks", rec.slide))
		walkFor(true, 15, "stop_walk")   -- back the way we came
	elseif step == "stop_walk" then
		if stepT > 0 then return end
		rec.walking = speed()
		sam_release_input(0, "Move Forward")
		check("STOP: sam_stop_momentum returns true", sam_stop_momentum(0) == true, "")
		rec.x0, rec.y0 = pos()
		step, stepT = "stop_check", 2
	elseif step == "stop_check" then
		if stepT > 0 then return end
		local v = speed()
		check("STOP: no momentum two ticks after sam_stop_momentum", rec.walking > 0.1 and v >= 0 and v < 0.001,
			string.format("%.3f while walking, %.4f two ticks later", rec.walking, v))
		step, stepT = "stop_slide", 10
	elseif step == "stop_slide" then
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("STOP: the player did not slide on", d < 0.01, string.format("%.4f tiles in 12 ticks (%.3f without the call)", d, rec.slide))
		face(false)
		check("HOLD: sam_stop_momentum(0, 75) returns true", sam_stop_momentum(0, 75) == true, "")
		rec.holdAt = clock
		sam_hold_input(0, "Move Forward")
		rec.x0, rec.y0 = pos()
		rec.maxv = 0
		step, stepT = "hold_walk", 40
	elseif step == "hold_walk" then
		rec.maxv = math.max(rec.maxv, speed())
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("HOLD: Move Forward held for 40 ticks moved nobody", d < 0.01, string.format("%.4f tiles", d))
		check("HOLD: the velocity never left 0", rec.maxv < 0.001, string.format("at most %.4f", rec.maxv))
		local mx, my = pos()
		local moved = sam_move_entity(me, dir[1] * 0.5, dir[2] * 0.5)
		local d2 = since(mx, my)
		check("HOLD: sam_move_entity still moves a stopped player", moved and moved > 0.45 and math.abs(d2 - moved) < 0.02,
			string.format("asked 0.5, moved %s, position changed %.3f", tostring(moved), d2))
		rec.x0, rec.y0 = pos()
		rec.firstMove = nil
		step, stepT = "after", 50   -- the hold ends 35 ticks from now; the key stays held
	elseif step == "after" then
		if not rec.firstMove and since(rec.x0, rec.y0) > 0.005 then rec.firstMove = clock - rec.holdAt end
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("AFTER: the held key first moves the player 75 ticks after the call", rec.firstMove
			and rec.firstMove >= 74 and rec.firstMove <= 78, "tick " .. tostring(rec.firstMove))
		check("AFTER: and walks on from there", d > 0.5 * rec.walked * (90 - (rec.firstMove or 90)) / 15,
			string.format("%.3f tiles (%.3f in 15 ticks of plain walking)", d, rec.walked))
		sam_release_input(0, "Move Forward")
		step, stepT = "early_rest", 20
	elseif step == "early_rest" then
		if stepT > 0 then return end
		sam_stop_momentum(0, 3000)
		check("EARLY: a call with no ticks returns true", sam_stop_momentum(0) == true, "")
		walkFor(true, 15, "early")
	elseif step == "early" then
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("EARLY: it ended the 3000-tick hold, so the key walks at once", d > 0.5 * rec.walked,
			string.format("%.3f tiles in 15 ticks (%.3f in plain walking)", d, rec.walked))
		sam_release_input(0, "Move Forward")
		step, stepT = "negative_rest", 20
	elseif step == "negative_rest" then
		if stepT > 0 then return end
		check("NEGATIVE: sam_stop_momentum(0, -5) returns true", sam_stop_momentum(0, -5) == true, "")
		walkFor(false, 15, "negative")
	elseif step == "negative" then
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("NEGATIVE: a negative count holds nobody, so the key walks at once", d > 0.5 * rec.walked,
			string.format("%.3f tiles in 15 ticks", d))
		sam_release_input(0, "Move Forward")
		step, stepT = "shove_rest", 25
	elseif step == "shove_rest" then
		if stepT > 0 then return end
		rec.x0, rec.y0 = pos()
		sam_apply_force(me, 2, yaw + math.pi)
		step, stepT = "shove", 15
	elseif step == "shove" then
		if stepT > 0 then return end
		rec.shove = since(rec.x0, rec.y0)
		check("SHOVE: with no hold, sam_apply_force moves the player", rec.shove > 0.1, string.format("%.3f tiles", rec.shove))
		step, stepT = "shove_held_rest", 25
	elseif step == "shove_held_rest" then
		if stepT > 0 then return end
		sam_stop_momentum(0, 40)
		rec.x0, rec.y0 = pos()
		step, stepT = "shove_held_push", 1
	elseif step == "shove_held_push" then
		if stepT > 0 then return end
		sam_apply_force(me, 2, yaw)
		step, stepT = "shove_held", 15
	elseif step == "shove_held" then
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("SHOVE: during a hold, sam_apply_force moves nobody", d < 0.005, string.format("%.4f tiles (%.3f with no hold)", d, rec.shove))
		sam_stop_momentum(0)   -- end that hold
		step, stepT = "shove_wiped_rest", 25
	elseif step == "shove_wiped_rest" then
		if stepT > 0 then return end
		rec.x0, rec.y0 = pos()
		sam_apply_force(me, 2, yaw)
		sam_stop_momentum(0)
		step, stepT = "shove_wiped", 15
	elseif step == "shove_wiped" then
		if stepT > 0 then return end
		local d = since(rec.x0, rec.y0)
		check("SHOVE: a shove made just before a stop in the same tick is wiped", d < 0.005, string.format("%.4f tiles", d))
		step, stepT = "js_rest", 25
	elseif step == "js_rest" then
		if stepT > 0 then return end
		face(false)
		js = nil
		sam_fire_hook("momentumtest:ask_js", { ticks = 60 })
		check("JS: the companion answers (MomentumTestJS is loaded)", js ~= nil, js and "yes" or "no answer")
		if not js then finish(); return end
		check("JS: sam_stop_momentum(0, 60) returns true", js.hold == 1, js.hold)
		check("JS: a player not on this machine is refused", js.refused == 0, js.refused)
		rec.holdAt = clock
		sam_hold_input(0, "Move Forward")
		rec.x0, rec.y0 = pos()
		rec.firstMove = nil
		step, stepT = "js_walk", 70
	elseif step == "js_walk" then
		if not rec.firstMove and since(rec.x0, rec.y0) > 0.005 then rec.firstMove = clock - rec.holdAt end
		if stepT > 0 then return end
		check("JS: the JavaScript hold keeps the held key from moving the player until 60 ticks after the call",
			rec.firstMove and rec.firstMove >= 59 and rec.firstMove <= 63, "tick " .. tostring(rec.firstMove))
		finish()
	end
end

local startIn = nil
function on_event(e)
	if e.name == "momentumtest:js_answer" then js = { hold = e.hold, refused = e.refused } end
	if e.name == "game.on_game_start" and e.player == 0 then startIn = 50 end
end

function on_tick(e)
	clock = clock + 1
	if startIn then
		startIn = startIn - 1
		if startIn == 0 then startIn = nil; start() end
		return
	end
	if step then
		stepT = stepT - 1
		onStep()
	end
end
