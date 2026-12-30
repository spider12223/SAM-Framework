-- SpeedTest: proves sam_set_game_speed changes how many game ticks a real second buys, and that
-- the event, the temporary window and the refusals behave as documented.
--
-- HOW IT MEASURES. The sandbox has no os.clock; the one wall clock a script can read is
-- sam_get_real_time(), in whole seconds. So every measurement starts and ends on the tick where
-- that value changes (a second boundary) and counts sam_get_time_played() -- the engine's own
-- tick counter -- between two boundaries N seconds apart. The quantisation is then one tick at
-- each end rather than one second: 1/200 s at 4x, 1/25 s at 0.5x, 1/5 s at 0.1x.
--
-- TOLERANCES. Expected ticks per real second is 50 x multiplier. The four-second windows at 1x,
-- 4x and 0.5x are asserted within 15%: the two-tick quantisation is under 2%, the rest is
-- head-room for a frame hitch, which DROPS ticks above the catch-up cap rather than deferring
-- them (game.cpp handleEvents), so a busy machine measures low, never high. The 0.1x window is
-- two seconds so the unattended run stays short; at 5 ticks a second the boundary quantisation
-- alone is 20%, so it is asserted within 40% -- still nowhere near 0.5x (25/s) or 1x (50/s).
--
-- No player input. Runs from game.on_game_start, so `tools/run_mod_test.sh SpeedTest` needs no
-- --floor. About twenty-five real seconds end to end; the watchdog is on the wall clock, so the
-- slow phase does not stretch it.

local pass, fail = 0, 0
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

-- |x - want| <= tol * want
local function near(x, want, tol)
	return type(x) == "number" and math.abs(x - want) <= tol * want
end

local function fmt(x) return string.format("%.2f", x) end

local events = {}          -- every game.on_speed_changed, in order
local started = false
local running = false
local lastSec = nil
local phase = nil          -- the step waiting on the clock, or nil

local function describe(ev)
	return string.format("%d%% -> %d%% temporary=%d", ev.old_percent, ev.new_percent, ev.temporary)
end

-- Count ticks between the next second boundary and the one `seconds` later.
local function measure(seconds, onDone)
	phase = { kind = "measure", seconds = seconds, onDone = onDone }
end

-- Carry on `seconds` boundaries from now.
local function wait(seconds, onDone)
	phase = { kind = "wait", seconds = seconds, onDone = onDone }
end

local function expectEvent(name, ev, oldP, newP, temp)
	check(name, ev ~= nil and ev.old_percent == oldP and ev.new_percent == newP and ev.temporary == temp,
		ev and describe(ev) or "no event")
end

local s2, s3, s4, s5, s6, s7
local turn                 -- the camera check in slow motion: { want, ticks, late, worst }
local rate1, rateHalf

local function finish()
	sam_log("================================================")
	sam_log(string.format("SPEED RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_log("================================================")
	running = false
	-- An unattended run (barony.exe -samtest=SpeedTest) ends here, with the exit code taken from
	-- `fail`. In an ordinary game this does nothing at all and returns false.
	sam_test_done(pass, fail)
end

local function begin()
	sam_log("======== speed checks: the fresh run, idempotence and refusals ========")
	-- doNewGame resets the speed before on_game_start fires, so a fresh run reading 1 here is
	-- the reset observed. A doEndgame -> doNewGame cycle needs a second run, which an unattended
	-- single run cannot do; it is covered by the same reset function.
	check("a fresh run starts at 1x (the doNewGame reset)", sam_get_game_speed() == 1, sam_get_game_speed())
	local n = #events
	check("setting the value already set is accepted", sam_set_game_speed(1) == true, "set 1 at 1x")
	check("and fires no event (idempotent)", #events == n, (#events - n) .. " event(s)")
	for _, bad in ipairs({ 0, -1, 0.05, 8.5, 9, 1 / 0, -1 / 0, 0 / 0 }) do
		local ok = sam_set_game_speed(bad)
		check("BOUNDARY " .. tostring(bad) .. " is refused", ok == false, tostring(ok))
	end
	check("and the refusals left the multiplier alone", sam_get_game_speed() == 1, sam_get_game_speed())
	check("and fired nothing", #events == n, (#events - n) .. " event(s)")
	sam_log("....  fps before: " .. fmt(sam_get_fps()))
	sam_log("---- measuring 1x for four real seconds ----")
	running = true
	measure(4, s2)
end

s2 = function(rate, dt, ds)
	rate1 = rate
	check("1x runs about 50 game ticks a real second", near(rate, 50, 0.15), fmt(rate) .. "/s over " .. ds .. " s")
	local n = #events
	check("sam_set_game_speed(4) is accepted", sam_set_game_speed(4) == true, "4")
	check("and the getter answers 4", sam_get_game_speed() == 4, sam_get_game_speed())
	expectEvent("EVENT 1x -> 4x fired with old 100, new 400, not temporary", events[n + 1], 100, 400, 0)
	check("and exactly once", #events == n + 1, (#events - n) .. " event(s)")
	sam_log("---- measuring 4x for four real seconds ----")
	measure(4, s3)
end

s3 = function(rate, dt, ds)
	check("4x runs about 200 game ticks a real second", near(rate, 200, 0.15), fmt(rate) .. "/s over " .. ds .. " s")
	check("and about four times what 1x measured", near(rate / rate1, 4, 0.15), fmt(rate / rate1) .. "x")
	local n = #events
	check("sam_set_game_speed(0.5) is accepted", sam_set_game_speed(0.5) == true, "0.5")
	expectEvent("EVENT 4x -> 0.5x", events[n + 1], 400, 50, 0)
	sam_log("---- measuring 0.5x for four real seconds ----")
	measure(4, s4)
end

s4 = function(rate, dt, ds)
	rateHalf = rate
	check("0.5x runs about 25 game ticks a real second", near(rate, 25, 0.15), fmt(rate) .. "/s over " .. ds .. " s")
	check("and about half of what 1x measured", near(rate / rate1, 0.5, 0.15), fmt(rate / rate1) .. "x")
	sam_log("======== a temporary window, and one opened inside it ========")
	local n = #events
	check("a window of 100 ticks at 2x is accepted", sam_set_game_speed(2, 100) == true, "2 for 100 ticks")
	check("and the getter answers 2 at once", sam_get_game_speed() == 2, sam_get_game_speed())
	expectEvent("EVENT 0.5x -> 2x is marked temporary", events[n + 1], 50, 200, 1)
	check("a second window inside the first is accepted", sam_set_game_speed(3, 50) == true, "3 for 50 ticks")
	expectEvent("EVENT 2x -> 3x is marked temporary too", events[n + 2], 200, 300, 1)
	-- 50 ticks at 3x is a third of a real second; two boundaries is at least one full second.
	wait(2, s5)
end

s5 = function()
	check("CONSEQUENCE the window ended by itself and went back to the ORIGINAL base, 0.5x, not to 2x",
		sam_get_game_speed() == 0.5, sam_get_game_speed())
	expectEvent("EVENT the restore fired 3x -> 0.5x and is NOT temporary", events[#events], 300, 50, 0)
	local n = #events
	check("BOUNDARY a refusal at 0.5x leaves it at 0.5x",
		sam_set_game_speed(0) == false and sam_get_game_speed() == 0.5, sam_get_game_speed())
	check("and fires nothing", #events == n, (#events - n) .. " event(s)")
	check("sam_set_game_speed(0.1) is accepted", sam_set_game_speed(0.1) == true, "0.1")
	expectEvent("EVENT 0.5x -> 0.1x", events[n + 1], 50, 10, 0)
	sam_log("---- measuring 0.1x for two real seconds (kept short on purpose) ----")
	measure(2, s6)
end

s6 = function(rate, dt, ds)
	check("0.1x runs about 5 game ticks a real second", near(rate, 5, 0.40), fmt(rate) .. "/s over " .. ds .. " s")
	check("and well under half of what 0.5x measured", rate < rateHalf / 2, fmt(rate) .. " < " .. fmt(rateHalf / 2))
	sam_log("---- turning half a radian at 0.1x: the camera has to follow and settle, not swing ----")
	local cam = sam_get_camera(0)
	local want = (cam.yaw + 0.5) % (2 * math.pi)
	check("the player turns", sam_set_facing(0, want) == true, fmt(want))
	turn = { want = want, ticks = 0, late = 0, worst = 0 }
end

-- The engine tells the camera once a tick how fast to go, and moves it on real time in between. At
-- 0.1x that push lasted ten times too long: every tick overshot five times, and the view shook.
s7 = function()
	check("CAMERA it never swings further away than it started", turn.worst <= 0.55, fmt(turn.worst) .. " rad at worst")
	check("CAMERA it has settled on the new direction", turn.late <= 0.05, fmt(turn.late) .. " rad off in the last ticks")
	turn = nil
	local n = #events
	check("back to 1x is accepted", sam_set_game_speed(1) == true, "1")
	check("and the getter answers 1", sam_get_game_speed() == 1, sam_get_game_speed())
	expectEvent("EVENT 0.1x -> 1x", events[n + 1], 10, 100, 0)
	check("setting 1x again fires nothing", sam_set_game_speed(1) == true and #events == n + 1, (#events - n) .. " event(s)")
	sam_log("....  fps after: " .. fmt(sam_get_fps()) .. " (rendering is on the wall clock; informational, not asserted)")
	finish()
end

-- The clock. Every step above waits for second boundaries seen from here.
function on_tick(e)
	if not running then return end
	if turn then
		local off = math.abs((sam_get_camera(0).yaw - turn.want + math.pi) % (2 * math.pi) - math.pi)
		turn.ticks = turn.ticks + 1
		turn.worst = math.max(turn.worst, off)
		if turn.ticks > 9 then turn.late = math.max(turn.late, off) end
		if turn.ticks == 15 then s7() end
		return
	end
	local s = sam_get_real_time()
	local boundary = lastSec ~= nil and s ~= lastSec
	lastSec = s
	if phase == nil or not boundary then return end
	if phase.s0 == nil then
		phase.s0 = s
		phase.t0 = sam_get_time_played()
		return
	end
	if s - phase.s0 < phase.seconds then return end
	local p = phase
	phase = nil
	if p.kind == "measure" then
		local dt = sam_get_time_played() - p.t0
		local ds = s - p.s0
		p.onDone(dt / ds, dt, ds)
	else
		p.onDone()
	end
end

function on_event(e)
	if e.name == "game.on_speed_changed" then
		events[#events + 1] = { old_percent = e.old_percent, new_percent = e.new_percent, temporary = e.temporary }
		sam_log("....  game.on_speed_changed: " .. describe(events[#events]))
	elseif e.name == "game.on_game_start" and not started then
		started = true
		begin()
	end
end
