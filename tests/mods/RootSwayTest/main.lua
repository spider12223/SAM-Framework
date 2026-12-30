-- RootSwayTest: an extra limb's "root" and "sway": "side" about it.
--
-- The race (races/rooted.json) hangs six sticks on a human body, all at scale 0.5:
--   extra_1  quarterstaff, root "top", sway "side"     hangs; its bottom end must swing left and right
--   extra_2  quarterstaff, root "bottom", sway "side"  stands; its top end must swing left and right
--   extra_3  crossbow bolt, root "front", sway "side"  sticks out behind; its back end must swing
--   extra_4  quarterstaff, root "top", focal x 1       focal is the root's plus the limb's own
--   extra_5  quarterstaff, root "middle"               not a root: reported, and no root applied
--   extra_6  crossbow bolt, sway "side", no root       3.9.1's swing: it turns, nothing else moves
--   extra_7  salamander tail, root "top"               its top layer is ONE voxel, forward of the middle
--   extra_8  salamander tail, root "front"             its front layer is two voxels, one above the middle
--
-- A root is the average position of the voxels on that side's outermost layer, not the middle of the whole
-- side: the salamander tail's top layer is the single voxel where the tail meets the body, so
-- root "top" must land on it (focal x -1.25, the same x as the base game's own focal for this tail).
--
-- Expected numbers were worked out from the model files, not from S.A.M: QuarterStaff.vox is
-- 1x1x24 with every voxel filled, so its box runs z -13..11 in model units (files.cpp shifts z by
-- one); arrow_crossbow_FP.vox is 20x1x1, x -10..10, z -1.5..-0.5. Focal = minus the root point,
-- halved (a model unit is half a world unit) and scaled.
--
-- Where each point of a stick is drawn is rebuilt here from sam_get_limb the way glDrawVoxel
-- (opengl.cpp) draws it: place at x/y/z, turn by Ry(-yaw) Rz(-pitch) Rx(roll), move by focal,
-- scale. Points are compared in the body's own frame (forward, right, down from the player), so a
-- player who turns does not count as a limb swinging.
--
-- Run: tools/run_mod_test.sh RootSwayTest --race rootsway:rooted --class rogue

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then pass = pass + 1; sam_log("PASS  " .. name)
	else fail = fail + 1; sam_log("FAIL  " .. name .. "   (" .. tostring(detail) .. ")") end
end

-- Model points (model units: x forward, y right, z down).
local STAFF_TOP, STAFF_BOTTOM = { 0, 0, -13 }, { 0, 0, 11 }
local BOLT_FRONT, BOLT_BACK = { 10, 0, -1 }, { -10, 0, -1 }

local function rotY(t) local c, s = math.cos(t), math.sin(t) return { { c, 0, s }, { 0, 1, 0 }, { -s, 0, c } } end
local function rotZ(t) local c, s = math.cos(t), math.sin(t) return { { c, -s, 0 }, { s, c, 0 }, { 0, 0, 1 } } end
local function rotX(t) local c, s = math.cos(t), math.sin(t) return { { 1, 0, 0 }, { 0, c, -s }, { 0, s, c } } end
local function mul(a, b)
	local r = {}
	for i = 1, 3 do
		r[i] = {}
		for j = 1, 3 do r[i][j] = a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j] end
	end
	return r
end

-- Where model point q of limb l is drawn, in the world (x, y, z with z down).
local function drawnAt(l, q)
	local R = mul(mul(rotY(-l.yaw), rotZ(-l.pitch)), rotX(l.roll))
	-- GL frame: x east, y up, z south. Model (x, y, z) -> GL (x, -z, y); focal likewise, doubled.
	local v = { 2 * l.focalx + l.scalex * q[1], -2 * l.focalz - l.scaley * q[3], 2 * l.focaly + l.scalez * q[2] }
	local g = {}
	for i = 1, 3 do g[i] = R[i][1] * v[1] + R[i][2] * v[2] + R[i][3] * v[3] end
	local gx, gy, gz = 2 * l.x + g[1], -2 * l.z - 1 + g[2], 2 * l.y + g[3]
	return gx / 2, gz / 2, -(gy + 1) / 2
end

local me, phase, wait, n = nil, nil, 0, 0
local SAMPLES = 200
local track = {}   -- track[key] = { min = {f, r, d}, max = {f, r, d} }
local angles = {}  -- angles[part] = { yawMin, yawMax, pitchMin, pitchMax, rollMin, rollMax }

local function note(key, f, r, d)
	local t = track[key]
	if not t then track[key] = { min = { f, r, d }, max = { f, r, d } }; return end
	local v = { f, r, d }
	for i = 1, 3 do
		t.min[i] = math.min(t.min[i], v[i]); t.max[i] = math.max(t.max[i], v[i])
	end
end

-- Spread of a tracked point along one body axis: 1 forward, 2 right, 3 down.
local function spread(key, axis)
	local t = track[key]
	if not t then return nil end
	return t.max[axis] - t.min[axis]
end
local function travel(key)
	local t = track[key]
	if not t then return nil end
	return math.sqrt(spread(key, 1) ^ 2 + spread(key, 2) ^ 2 + spread(key, 3) ^ 2)
end

local function sample()
	local torso = sam_get_limb(me, "torso")
	local px, py, pz = sam_get_position_precise(me)
	if not torso or not px then return end
	-- The body's facing as the limbs were placed this tick (the torso turns with the player).
	local c, s = math.cos(torso.yaw), math.sin(torso.yaw)
	local function body(wx, wy, wz)
		local dx, dy = wx - px, wy - py
		return dx * c + dy * s, -dx * s + dy * c, wz - pz
	end
	local points = {
		{ 1, "root", STAFF_TOP }, { 1, "far", STAFF_BOTTOM },
		{ 2, "root", STAFF_BOTTOM }, { 2, "far", STAFF_TOP },
		{ 3, "root", BOLT_FRONT }, { 3, "far", BOLT_BACK },
		{ 6, "far", BOLT_BACK },
	}
	for _, p in ipairs(points) do
		local l = sam_get_limb(me, "extra_" .. p[1])
		if l then note(p[1] .. p[2], body(drawnAt(l, p[3]))) end
	end
	for i = 1, 6 do
		local l = sam_get_limb(me, "extra_" .. i)
		if l then
			local d = l.yaw - torso.yaw
			while d > math.pi do d = d - 2 * math.pi end
			while d < -math.pi do d = d + 2 * math.pi end
			local a = angles[i]
			if not a then angles[i] = { d, d, l.pitch, l.pitch, l.roll, l.roll }
			else
				a[1] = math.min(a[1], d); a[2] = math.max(a[2], d)
				a[3] = math.min(a[3], l.pitch); a[4] = math.max(a[4], l.pitch)
				a[5] = math.min(a[5], l.roll); a[6] = math.max(a[6], l.roll)
			end
		end
	end
	n = n + 1
end

local function fmt(key)
	local t = track[key]
	if not t then return key .. ": never read" end
	return string.format("%s: forward %.3f..%.3f, right %.3f..%.3f, down %.3f..%.3f over %d samples", key,
		t.min[1], t.max[1], t.min[2], t.max[2], t.min[3], t.max[3], n)
end

local function near(a, b) return a ~= nil and b ~= nil and math.abs(a - b) < 0.01 end
local function focalIs(part, fx, fy, fz)
	local l = sam_get_limb(me, part)
	if not l then return false, part .. " not read" end
	return near(l.focalx, fx) and near(l.focaly, fy) and near(l.focalz, fz),
		string.format("%s focal %.3f, %.3f, %.3f; expected %.3f, %.3f, %.3f", part, l.focalx, l.focaly, l.focalz, fx, fy, fz)
end

local STILL, SWINGS = 0.02, 0.5

local function evaluate()
	for _, k in ipairs({ "1root", "1far", "2root", "2far", "3root", "3far", "6far" }) do sam_log("  " .. fmt(k)) end

	-- Focal from "root", against numbers worked out from the model files.
	check("root \"top\" hangs the staff from its top end (focal 0, 0, 3.25)", focalIs("extra_1", 0, 0, 3.25))
	check("root \"bottom\" stands it on its bottom end (focal 0, 0, -2.75)", focalIs("extra_2", 0, 0, -2.75))
	check("root \"front\" puts the bolt's front end on the turning point (focal -2.5, 0, 0.25)", focalIs("extra_3", -2.5, 0, 0.25))
	check("a limb's own focal is added to its root's (focal 1, 0, 3.25)", focalIs("extra_4", 1, 0, 3.25))
	check("an unknown root is not applied (focal 0, 0, 0)", focalIs("extra_5", 0, 0, 0))
	check("root \"top\" lands on the tail's one top voxel, not the middle of its width (focal -1.25, 0, 2)", focalIs("extra_7", -1.25, 0, 2))
	check("root \"front\" lands on the middle of the front layer's two voxels (focal -2, 0, 1)", focalIs("extra_8", -2, 0, 1))

	-- Hanging staff: the top end stays where it is; the bottom end swings to the sides, not forward.
	check("hanging: the root does not move", (travel("1root") or 1) < STILL, fmt("1root"))
	check("hanging: the bottom end swings left and right", (spread("1far", 2) or 0) > SWINGS, fmt("1far"))
	check("hanging: and not forward or back", (spread("1far", 1) or 1) < STILL, fmt("1far"))
	local t1 = track["1far"]; local r1 = track["1root"]
	check("hanging: the bottom end stays below the root", t1 and r1 and t1.min[3] > r1.max[3], fmt("1far"))

	-- Standing staff: the bottom end stays; the top end swings to the sides.
	check("standing: the root does not move", (travel("2root") or 1) < STILL, fmt("2root"))
	check("standing: the top end swings left and right", (spread("2far", 2) or 0) > SWINGS, fmt("2far"))
	check("standing: and not forward or back", (spread("2far", 1) or 1) < STILL, fmt("2far"))
	local t2 = track["2far"]; local r2 = track["2root"]
	check("standing: the top end stays above the root", t2 and r2 and t2.max[3] < r2.min[3], fmt("2far"))

	-- Bolt sticking out behind: the front end stays; the back end swings to the sides, level.
	check("behind: the root does not move", (travel("3root") or 1) < STILL, fmt("3root"))
	check("behind: the back end swings left and right", (spread("3far", 2) or 0) > SWINGS, fmt("3far"))
	check("behind: and stays level", (spread("3far", 3) or 1) < STILL, fmt("3far"))
	local t3 = track["3far"]
	check("behind: the back end stays behind the player", t3 and t3.max[1] < 0, fmt("3far"))

	-- No root, no focal: exactly 3.9.1's "side", a turn and nothing else.
	local a6 = angles[6]
	check("no root: \"side\" still only turns the limb (3.9.1)",
		a6 and (a6[2] - a6[1]) > 0.2 and (a6[4] - a6[3]) < 0.001 and (a6[6] - a6[5]) < 0.001,
		a6 and string.format("turn %.3f, tilt %.4f, twist %.4f", a6[2] - a6[1], a6[4] - a6[3], a6[6] - a6[5]) or "never read")
	-- A limb with a root and no sway keeps still.
	local a4 = angles[4]
	check("a rooted limb without sway keeps still",
		a4 and (a4[2] - a4[1]) < 0.001 and (a4[4] - a4[3]) < 0.001 and (a4[6] - a4[5]) < 0.001,
		a4 and string.format("turn %.4f, tilt %.4f, twist %.4f", a4[2] - a4[1], a4[4] - a4[3], a4[6] - a4[5]) or "never read")

	sam_log("ROOTSWAY RESULT: " .. pass .. " passed, " .. fail .. " FAILED")
	sam_test_done(pass, fail)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then phase = "settle"; wait = 30 end
end

function on_tick(e)
	if not phase then return end
	if phase == "settle" then
		wait = wait - 1
		if wait > 0 then return end
		me = sam_get_player_uid(0)
		phase = "sample"
		return
	end
	if phase == "sample" then
		sample()
		if n >= SAMPLES then phase = nil; evaluate() end
	end
end
