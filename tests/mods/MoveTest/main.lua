-- MoveTest: a script moving the player through the game's own controls.
--
--   tools/run_mod_test.sh MoveTest,MoveTestJS --timeout 240
--
-- 1. FACING. sam_set_facing turns the player; sam_get_facing reads the same angle back, wrapped into
--    0..2pi. NaN is refused.
-- 2. WALKING. The player is turned toward the most open direction and "Move Forward" is held for two
--    seconds. The player must end up at least a tile further along that direction, and the legs must
--    swing while walking (the walk animation: sam_get_limb's leg pitch), which a teleport never does.
-- 3. RELEASE. After sam_release_input the player stops: no further tile change in half a second.
-- 4. TURNING. "Turn Right" held at full strength turns yaw up; at half strength it turns less.
-- 5. A TAP. sam_press_input holds "Use" for a few ticks and lets go by itself (sam_is_action_held).
-- 6. USE. A ruby is put on the floor in front of the player, who looks down and taps Use: the ruby must
--    end up in the backpack. That is the game's own pick-up, reached only through the Use action.
-- 7. REFUSALS. An action a script may not hold, and a player who is not on this machine.
-- 8. JAVASCRIPT. The companion sets facing, holds "Turn Left" (yaw must go DOWN), is refused the same
--    things, and releases.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local TWO_PI = 2 * math.pi
local function angDiff(a, b)   -- signed b - a in (-pi, pi]
	local d = (b - a) % TWO_PI
	if d > math.pi then d = d - TWO_PI end
	return d
end

local me, px, py
local dir = { 1, 0 }
local js = {}
local stepT, step = 0, nil
local walk = {}

local function finish()
	if type(sam_release_input) == "function" then sam_release_input(0) end
	sam_log(string.format("MOVETEST RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function openRun(dx, dy)
	local n = 0
	for i = 1, 4 do
		if sam_is_spawnable(px + dx * i, py + dy * i) then n = n + 1 else break end
	end
	return n
end

local function start()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)
	local have = type(sam_hold_input) == "function" and type(sam_set_facing) == "function"
		and type(sam_press_input) == "function" and type(sam_release_input) == "function"
	check("the four scripted-input functions exist", have, have)
	if not have then finish(); return end

	-- 1. facing
	check("set_facing 1.0 succeeds", sam_set_facing(0, 1.0) == true, "")
	local f = sam_get_facing(0)
	check("get_facing reads 1.0 back", f and math.abs(f - 1.0) < 0.001, f)
	sam_set_facing(0, 7.0)
	f = sam_get_facing(0)
	check("an angle past 2pi is wrapped (7.0 -> 0.717)", f and math.abs(f - (7.0 - TWO_PI)) < 0.001, f)
	check("NaN is refused", sam_set_facing(0, 0 / 0) == false, "")

	-- 7. refusals
	check("an action a script may not hold is refused", sam_hold_input(0, "Pause Game") == false, "")
	check("a player not on this machine is refused", sam_hold_input(3, "Use") == false, "")

	-- 2. pick the most open direction and walk
	local best, bestRun = { 1, 0 }, -1
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		local r = openRun(d[1], d[2])
		if r > bestRun then best, bestRun = d, r end
	end
	dir = best
	check("an open stretch of floor to walk on (2+ tiles)", bestRun >= 2, bestRun)
	sam_set_facing(0, math.atan(dir[2], dir[1]))
	walk.x0, walk.y0 = px, py
	walk.minPitch, walk.maxPitch = 99, -99
	local leg = sam_get_limb(me, "right_leg")
	walk.standPitch = leg and leg.pitch or nil
	check("hold Move Forward", sam_hold_input(0, "Move Forward") == true, "")
	step, stepT = "walking", 100
end

local function onStep()
	if step == "walking" then
		local leg = sam_get_limb(me, "right_leg")
		if leg and leg.pitch then
			walk.minPitch = math.min(walk.minPitch, leg.pitch)
			walk.maxPitch = math.max(walk.maxPitch, leg.pitch)
		end
		if stepT > 0 then return end
		local x, y = sam_get_position(me)
		local along = (x - walk.x0) * dir[1] + (y - walk.y0) * dir[2]
		check("WALK: holding Move Forward for 2 seconds moved the player 1+ tile forward", along >= 1,
			string.format("%d tiles along (%d,%d)", along, dir[1], dir[2]))
		local swing = walk.maxPitch - walk.minPitch
		check("WALK: the legs swung (the walk animation ran)", swing > 0.2, string.format("leg pitch range %.2f", swing))
		check("RELEASE: sam_release_input returns true", sam_release_input(0, "Move Forward") == true, "")
		step, stepT = "settling", 10
	elseif step == "settling" then
		if stepT > 0 then return end
		walk.x1, walk.y1 = sam_get_position(me)   -- the last of the momentum has run out
		step, stepT = "stopped", 25
	elseif step == "stopped" then
		if stepT > 0 then return end
		local x, y = sam_get_position(me)
		check("RELEASE: the player stopped (no tile change in half a second)", x == walk.x1 and y == walk.y1,
			string.format("(%d,%d) -> (%d,%d)", walk.x1, walk.y1, x, y))
		sam_set_facing(0, 1.0)
		walk.f0 = sam_get_facing(0)
		sam_hold_input(0, "Turn Right", 1)
		step, stepT = "turnFull", 25
	elseif step == "turnFull" then
		if stepT > 0 then return end
		local f = sam_get_facing(0)
		walk.full = angDiff(walk.f0, f)
		sam_release_input(0, "Turn Right")
		check("TURN: Turn Right held for half a second turns the yaw up", walk.full > 0.2, string.format("%.3f rad", walk.full))
		sam_set_facing(0, 1.0)
		walk.f0 = sam_get_facing(0)
		sam_hold_input(0, "Turn Right", 0.5)
		step, stepT = "turnHalf", 25
	elseif step == "turnHalf" then
		if stepT > 0 then return end
		local half = angDiff(walk.f0, sam_get_facing(0))
		sam_release_input(0)
		check("TURN: at strength 0.5 it turns about half as far", walk.full > 0 and half > 0.3 * walk.full and half < 0.7 * walk.full,
			string.format("%.3f vs %.3f", half, walk.full))
		check("TAP: sam_press_input Use", sam_press_input(0, "Use", 10) == true, "")
		step, stepT = "tapHeld", 3
	elseif step == "tapHeld" then
		if stepT > 0 then return end
		check("TAP: Use counts as held while the tap lasts", sam_is_action_held(0, "Use") == true, "")
		step, stepT = "tapGone", 30
	elseif step == "tapGone" then
		if stepT > 0 then return end
		check("TAP: and lets go by itself", sam_is_action_held(0, "Use") == false, "")
		-- 6. a ruby on the floor in front, looking down at it, then one Use
		px, py = sam_get_position(me)
		local tx, ty
		for _, d in ipairs({ dir, { -dir[1], -dir[2] }, { dir[2], dir[1] }, { -dir[2], -dir[1] } }) do
			if sam_is_spawnable(px + d[1], py + d[2]) then tx, ty = px + d[1], py + d[2]; dir = d; break end
		end
		walk.rubies = sam_get_inventory_count(0, "GEM_RUBY") or 0
		walk.ruby = tx and sam_spawn_item(tx, ty, "GEM_RUBY") or nil
		check("USE: a ruby on the floor in front of the player", walk.ruby ~= nil, tostring(tx) .. "," .. tostring(ty))
		sam_set_facing(0, math.atan(dir[2], dir[1]))
		sam_hold_input(0, "Look Down", 1)
		step, stepT = "lookDown", 20
	elseif step == "lookDown" then
		if stepT > 0 then return end
		sam_release_input(0, "Look Down")
		sam_press_input(0, "Use", 3)
		step, stepT = "used", 40
	elseif step == "used" then
		if stepT > 0 then return end
		local now = sam_get_inventory_count(0, "GEM_RUBY") or 0
		check("USE: a tapped Use picked the ruby up", now == walk.rubies + 1, walk.rubies .. " -> " .. now)
		-- 8. JavaScript
		js = {}
		sam_fire_hook("movetest:ask_js_start", {})   -- JS sets facing 2.0 and holds Turn Left, in this call
		walk.f0 = sam_get_facing(0)
		step, stepT = "jsTurning", 25
	elseif step == "jsTurning" then
		if stepT > 0 then return end
		local d = angDiff(walk.f0 or 0, sam_get_facing(0))
		sam_fire_hook("movetest:ask_js_release", {})
		local a = js.started
		check("JS: the functions exist", a and a.has == 1, a and a.has)
		check("JS: set_facing 2.0 reads back 2.0", a and a.face == 2000, a and a.face)
		check("JS: Pause Game is refused", a and a.badAction == 0, a and a.badAction)
		check("JS: NaN facing is refused", a and a.badFace == 0, a and a.badFace)
		check("JS: hold Turn Left", a and a.hold == 1, a and a.hold)
		check("JS: Turn Left turned the yaw DOWN", d < -0.2, string.format("%.3f rad", d))
		local r = js.released
		check("JS: release all returns true", r and r.ok == 1, r and r.ok)
		check("JS: release with undefined action is 'all' too", r and r.none == 1, r and r.none)
		step = nil
		finish()
	end
end

local startIn = nil
function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then startIn = 50 end
	if e.name == "movetest:js_started" then
		js.started = { has = e.has, face = e.face, badAction = e.badAction, badFace = e.badFace, hold = e.hold }
	elseif e.name == "movetest:js_released" then
		js.released = { ok = e.ok, none = e.none }
	end
end

function on_tick(e)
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
