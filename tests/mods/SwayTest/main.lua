-- SwayTest: a race's extra limb "sway", read back with sam_get_limb's extra_1..extra_13.
--
-- The race (races/swayer.json) hangs five salamander tails on a human body:
--   extra_1  "sway": "side"      must TURN (yaw against the body changes) and not tilt
--   extra_2  "sway": true        the salamander tail's motion: tilts (pitch changes), does not turn
--   extra_3  no sway             still
--   extra_4  "sway": "tilt"      same as true
--   extra_5  "sway": "sideways"  not a sway value: reported in sam_log.txt and kept still
-- The player stands still, where a swaying limb still moves slowly (0.01 radians of phase a tick),
-- so three seconds of samples are enough to see each one swing or not.
--
-- Run: tools/run_mod_test.sh SwayTest --race swaytest:swayer --class rogue

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then pass = pass + 1; sam_log("PASS  " .. name)
	else fail = fail + 1; sam_log("FAIL  " .. name .. "   (" .. tostring(detail) .. ")") end
end

local SAMPLES = 150
local me, phase, wait, n = nil, nil, 0, 0
local range = {}   -- range[part] = { yawMin, yawMax, pitchMin, pitchMax, rollMin, rollMax }

-- The turn of a limb against the body's own (the torso turns with the player), in [-pi, pi].
local function relYaw(limbYaw, bodyYaw)
	local d = limbYaw - bodyYaw
	while d > math.pi do d = d - 2 * math.pi end
	while d < -math.pi do d = d + 2 * math.pi end
	return d
end

local function sample()
	local torso = sam_get_limb(me, "torso")
	if not torso then return end
	for i = 1, 5 do
		local part = "extra_" .. i
		local l = sam_get_limb(me, part)
		if l then
			local y = relYaw(l.yaw, torso.yaw)
			local r = range[part]
			if not r then
				range[part] = { y, y, l.pitch, l.pitch, l.roll, l.roll }
			else
				r[1] = math.min(r[1], y); r[2] = math.max(r[2], y)
				r[3] = math.min(r[3], l.pitch); r[4] = math.max(r[4], l.pitch)
				r[5] = math.min(r[5], l.roll); r[6] = math.max(r[6], l.roll)
			end
		end
	end
	n = n + 1
end

local function spread(part, which)
	local r = range[part]
	if not r then return nil end
	if which == "yaw" then return r[2] - r[1] end
	if which == "pitch" then return r[4] - r[3] end
	return r[6] - r[5]
end

local function fmt(part)
	local r = range[part]
	if not r then return part .. ": never read" end
	return string.format("%s: turn %.3f, tilt %.3f, twist %.3f over %d samples", part,
		r[2] - r[1], r[4] - r[3], r[6] - r[5], n)
end

local MOVES, STILL = 0.2, 0.01

local function evaluate()
	for i = 1, 5 do sam_log("  " .. fmt("extra_" .. i)) end

	-- "side": the turn swings, the tilt and twist do not.
	check("sway \"side\" turns the limb left and right", (spread("extra_1", "yaw") or 0) > MOVES, fmt("extra_1"))
	check("and does not tilt it", (spread("extra_1", "pitch") or 1) < STILL, fmt("extra_1"))
	check("or twist it", (spread("extra_1", "roll") or 1) < STILL, fmt("extra_1"))

	-- true: the salamander tail's motion is unchanged (it tilts, it does not turn).
	check("sway true still tilts the limb (the salamander tail's motion)", (spread("extra_2", "pitch") or 0) > MOVES, fmt("extra_2"))
	check("and does not turn it", (spread("extra_2", "yaw") or 1) < STILL, fmt("extra_2"))

	check("no sway: the limb stays still", (spread("extra_3", "yaw") or 1) < STILL
		and (spread("extra_3", "pitch") or 1) < STILL and (spread("extra_3", "roll") or 1) < STILL, fmt("extra_3"))

	check("sway \"tilt\" moves like true", (spread("extra_4", "pitch") or 0) > MOVES
		and (spread("extra_4", "yaw") or 1) < STILL, fmt("extra_4"))

	check("an unknown sway value keeps the limb still", (spread("extra_5", "yaw") or 1) < STILL
		and (spread("extra_5", "pitch") or 1) < STILL, fmt("extra_5"))

	-- sam_get_limb's extra parts.
	check("extra_6 is nil: the race fills only five", sam_get_limb(me, "extra_6") == nil, "extra_6")
	check("extra_0 is nil", sam_get_limb(me, "extra_0") == nil, "extra_0")
	check("extra_14 is nil (there are 13 spare slots)", sam_get_limb(me, "extra_14") == nil, "extra_14")
	local l1 = sam_get_limb(me, "extra_1")
	check("extra_1 reports the tail model it wears", l1 ~= nil and type(l1.sprite) == "number" and l1.sprite > 0,
		l1 and tostring(l1.sprite) or "nil")

	-- A creature has no race, so no extra limbs.
	local x, y = sam_get_position(me)
	local goblin = sam_spawn_monster(x + 2, y, "goblin")
	if goblin then
		check("a creature's extra_1 is nil", sam_get_limb(goblin, "extra_1") == nil, tostring(goblin))
		sam_remove_entity(goblin)
	else
		sam_log("SKIP  creature check: no room to spawn a goblin")
	end

	sam_log("SWAY RESULT: " .. pass .. " passed, " .. fail .. " FAILED")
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
