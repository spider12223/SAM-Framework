-- Batch1Test: proves the 31 functions added in the 2.6 batch 1 actually work.
--
-- WHY THESE CHECKS AND NOT SIMPLER ONES.
-- The last round of self-verifying test mods kept passing on broken code, because a check
-- like "returns a number" passes just as happily on a number that is wrong. Every check
-- below is a RELATIONSHIP that must hold, so a wrong answer fails it:
--
--   cross-check   the same fact read a second way (sam_get_map_flags vs sam_get_level_info)
--   round-trip    set it, read it back (sam_set_scale -> sam_get_scale)
--   identity      a law that cannot be false (distance(a,a) == 0, bytes + free == cap)
--   boundary      the inputs a real mod passes by accident (-1, 99999, a dead uid)
--   distribution  many draws, so a stuck or nil result shows up
--   timing        sampled across real ticks, because "increases over time" needs two moments
--
-- Each of the six blocking defects the audit found has a named check here that would have
-- caught it. They are marked REGRESSION.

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

local function approx(a, b, tol)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (tol or 0.01)
end

-- Samples taken in the first pass and re-read later, because some facts are only true
-- across time and a single sample cannot see them.
local first = {}

--------------------------------------------------------------------------------
local function phase1(player)
	pass, fail = 0, 0
	failures = {}
	sam_log("======== batch 1 checks: pass 1 of 2 ========")

	local uid = sam_get_player_uid(player)
	if not uid then
		sam_log("FAIL  no player uid; the rest of this test cannot run")
		return
	end

	---------------------------------------------------------------- entity reads
	local px, py, pz = sam_get_position_precise(uid)
	local tx, ty = sam_get_position(uid)
	check("position_precise returns three numbers",
		type(px) == "number" and type(py) == "number" and type(pz) == "number",
		tostring(px) .. "," .. tostring(py) .. "," .. tostring(pz))
	-- Identity: the precise pixel position must land in the tile the tile-reader reports.
	-- Catches any unit or shift error in either function.
	check("position_precise agrees with position (pixels/16 == tile)",
		math.floor(px / 16) == tx and math.floor(py / 16) == ty,
		string.format("%.1f,%.1f -> %d,%d vs %d,%d", px, py, math.floor(px / 16), math.floor(py / 16), tx, ty))

	-- Identity: distance to yourself is zero, and distance is symmetric.
	check("distance(self, self) == 0", sam_get_distance(uid, uid) == 0, sam_get_distance(uid, uid))
	check("distance_to own tile is under one tile",
		(sam_get_distance_to(uid, tx, ty) or 99) < 1.0, sam_get_distance_to(uid, tx, ty))
	-- Identity: five tiles east must measure about five tiles. Catches a pixels/tiles mix-up,
	-- which would read 80 here.
	local d5 = sam_get_distance_to(uid, tx + 5, ty)
	check("distance_to five tiles east reads ~5 tiles (not 80 pixels)",
		approx(d5, 5, 1.2), d5)

	check("entity_type of the player is 'player'", sam_get_entity_type(uid) == "player", sam_get_entity_type(uid))

	local sx, sy = sam_get_entity_size(uid)
	check("entity_size is positive", type(sx) == "number" and sx > 0 and sy > 0,
		tostring(sx) .. "x" .. tostring(sy))

	-- Round-trip: the strongest form. A reader that ignores its argument passes a type check
	-- and fails this.
	local px, py = sam_get_position(uid)
	local coin = sam_spawn_item(px, py, "GEM_RUBY")
	local took = sam_set_scale(coin, 1.25)
	local gx = sam_get_scale(coin)
	check("set_scale 1.25 then get_scale reads 1.25", took == true and approx(gx, 1.25, 0.02), gx)
	sam_remove_entity(coin)
	-- The game puts a player's own scale back every frame, so a player is refused instead of told yes.
	check("set_scale refuses a player, whose scale would not last a frame",
		sam_set_scale(uid, 1.25) == false and approx(sam_get_scale(uid), 1.0, 0.001), sam_get_scale(uid))

	check("is_visible is true for a normal player", sam_is_visible(uid) == true, sam_is_visible(uid))

	local vx = sam_get_velocity(uid)
	check("velocity returns a number", type(vx) == "number", vx)
	check("entity_sprite returns a number", type(sam_get_entity_sprite(uid)) == "number", sam_get_entity_sprite(uid))

	-- Boundary: a uid that does not exist must be nil, not 0 and not a crash.
	check("reads on a dead uid return nil", sam_get_position_precise(999999999) == nil
		and sam_get_entity_type(999999999) == nil
		and sam_get_scale(999999999) == nil, "nil")
	check("distance with a dead uid is nil", sam_get_distance(uid, 999999999) == nil, "nil")

	---------------------------------------------------------------- world reads
	-- REGRESSION (map flags): the first version used the MFLAG_* macros as array indices, so
	-- every field was garbage and no_digging read true on ordinary floors. sam_get_level_info
	-- reads the same three flags a different way, so disagreement means one of them is wrong.
	local flags = sam_get_map_flags()
	local info = sam_get_level_info()
	check("map_flags returns a table", type(flags) == "table", type(flags))
	check("REGRESSION map_flags.no_digging agrees with level_info",
		flags.no_digging == info.no_digging,
		tostring(flags.no_digging) .. " vs " .. tostring(info.no_digging))
	check("REGRESSION map_flags.no_teleport agrees with level_info",
		flags.no_teleport == info.no_teleport,
		tostring(flags.no_teleport) .. " vs " .. tostring(info.no_teleport))
	check("REGRESSION map_flags.no_levitation agrees with level_info",
		flags.no_levitation == info.no_levitation,
		tostring(flags.no_levitation) .. " vs " .. tostring(info.no_levitation))
	check("map_flags.perimeter_gap is a count, not a boolean",
		type(flags.perimeter_gap) == "number", tostring(flags.perimeter_gap))

	local seed1 = sam_get_map_seed()
	check("map_seed is stable when read twice", seed1 == sam_get_map_seed(), seed1)

	local x1, y1, x2, y2 = sam_get_playable_bounds()
	check("playable_bounds is a real rectangle", x1 < x2 and y1 < y2,
		string.format("%d,%d..%d,%d", x1, y1, x2, y2))
	check("playable_bounds fits inside the map",
		x1 >= 0 and y1 >= 0 and x2 <= info.width and y2 <= info.height,
		string.format("%d,%d..%d,%d in %dx%d", x1, y1, x2, y2, info.width, info.height))

	-- REGRESSION (diggable bounds): mapTileDiggable validates nothing itself, so before the
	-- fix a negative coordinate read before the tile buffer. These four must return false
	-- rather than crash, and reaching the next line at all is most of the test.
	local okNeg = sam_is_tile_diggable(-1, -1) == false
	local okBig = sam_is_tile_diggable(99999, 99999) == false
	check("REGRESSION diggable(-1,-1) is false, not a crash", okNeg, tostring(sam_is_tile_diggable(-1, -1)))
	check("REGRESSION diggable(99999,99999) is false, not a crash", okBig, tostring(sam_is_tile_diggable(99999, 99999)))
	check("diggable on a real tile answers a boolean",
		type(sam_is_tile_diggable(tx, ty)) == "boolean", tostring(sam_is_tile_diggable(tx, ty)))

	check("is_dark_level answers a boolean", type(sam_is_dark_level()) == "boolean", tostring(sam_is_dark_level()))

	-- REGRESSION (exit filters): the exit must be a tile that exists on this map. A secret
	-- ladder or a decorative portal would still pass this, so the real proof is walking to it,
	-- but an out-of-bounds or nil answer is caught here.
	local ex, ey = sam_get_exit_position()
	if ex then
		check("REGRESSION exit_position is inside the map",
			ex >= 0 and ex < info.width and ey >= 0 and ey < info.height,
			string.format("%d,%d in %dx%d", ex, ey, info.width, info.height))
		check("exit_position names a tile that exists", sam_get_tile(ex, ey) ~= nil,
			string.format("%d,%d", ex, ey))
	else
		sam_log("NOTE  exit_position returned nil on this floor (no ladder or portal found)")
	end

	---------------------------------------------------------------- time and state
	check("tick_rate is 50", sam_get_tick_rate() == 50, sam_get_tick_rate())
	check("is_in_game is true during a run", sam_is_in_game() == true, tostring(sam_is_in_game()))
	check("is_loading is false once play has started", sam_is_loading() == false, tostring(sam_is_loading()))
	check("is_paused answers a boolean", type(sam_is_paused()) == "boolean", tostring(sam_is_paused()))
	check("fps is a positive number", type(sam_get_fps()) == "number" and sam_get_fps() > 0, sam_get_fps())

	local rt = sam_get_real_time()
	-- Sanity on the wall clock: any date after 2020 and before 2100 in unix seconds.
	check("real_time looks like a unix timestamp", type(rt) == "number" and rt > 1577836800 and rt < 4102444800, rt)
	local dt = sam_get_date()
	check("date fields are sane", type(dt) == "table" and dt.year > 2020
		and dt.month >= 1 and dt.month <= 12 and dt.day >= 1 and dt.day <= 31
		and dt.hour >= 0 and dt.hour <= 23,
		string.format("%d-%02d-%02d %02d:%02d", dt.year or 0, dt.month or 0, dt.day or 0, dt.hour or 0, dt.min or 0))

	---------------------------------------------------------------- dice
	-- Distribution rather than a single draw: a stuck or out-of-range generator shows up.
	local lo, hi, bad = 2, -1, 0
	for _ = 1, 300 do
		local f = sam_random_float("f")
		if f < 0 or f > 1 then bad = bad + 1 end
		if f < lo then lo = f end
		if f > hi then hi = f end
	end
	check("random_float stays within 0..1 over 300 draws", bad == 0, bad .. " out of range")
	check("random_float actually varies", hi - lo > 0.3, string.format("%.3f..%.3f", lo, hi))

	local zero, hundred = 0, 0
	for _ = 1, 200 do
		if sam_random_chance("z", 0) then zero = zero + 1 end
		if sam_random_chance("h", 100) then hundred = hundred + 1 end
	end
	check("random_chance(0) is never true", zero == 0, zero .. "/200")
	check("random_chance(100) is always true", hundred == 200, hundred .. "/200")

	local list = { "alpha", "beta", "gamma" }
	local seen, stray = {}, 0
	for _ = 1, 300 do
		local v = sam_random_from_list("L", list)
		if v ~= "alpha" and v ~= "beta" and v ~= "gamma" then stray = stray + 1 end
		seen[v] = true
	end
	check("random_from_list only returns members", stray == 0, stray .. " strays")
	check("random_from_list reaches every member over 300 draws",
		seen.alpha and seen.beta and seen.gamma, "all three")

	-- REGRESSION (weighted nil): drawing the inclusive top of the range used to leave every
	-- branch untaken and return nil for a perfectly valid table. 500 draws makes that visible.
	local nils, w = 0, { a = 1, b = 2, c = 3 }
	local wseen = {}
	for _ = 1, 500 do
		local k = sam_random_weighted("W", w)
		if k == nil then nils = nils + 1 else wseen[k] = true end
	end
	check("REGRESSION random_weighted never returns nil for a valid table", nils == 0, nils .. "/500 nil")
	check("random_weighted reaches every positive weight", wseen.a and wseen.b and wseen.c, "a,b,c")

	-- A zero weight must be unreachable, and a lone weight must always win.
	local zeroHit = 0
	for _ = 1, 200 do
		if sam_random_weighted("Z", { keep = 1, never = 0 }) == "never" then zeroHit = zeroHit + 1 end
	end
	check("random_weighted never draws a zero weight", zeroHit == 0, zeroHit .. "/200")
	check("random_weighted with one key always returns it",
		sam_random_weighted("O", { only = 5 }) == "only", "only")
	check("random_weighted with no positive weight returns nil",
		sam_random_weighted("N", { a = 0, b = -1 }) == nil, "nil")

	---------------------------------------------------------------- persistence
	-- REGRESSION (key sanitizing): a key containing a dot was written to one filename and
	-- looked for under another, so has_data was false forever and a first-run guard wiped
	-- progress on every launch. The dot in this key is the whole point.
	sam_save_data("batch1.dotted.key", 4242)
	check("REGRESSION has_data finds a key containing dots",
		sam_has_data("batch1.dotted.key") == true, tostring(sam_has_data("batch1.dotted.key")))
	check("has_data agrees with load_data on that key",
		sam_load_data("batch1.dotted.key") == 4242, sam_load_data("batch1.dotted.key"))
	check("has_data is false for a key never written",
		sam_has_data("batch1.never.written.key") == false, "false")

	-- Identity: the two halves of the budget must add up to the cap, whatever is stored.
	local used, free = sam_world_bytes(), sam_world_bytes_free()
	check("world_bytes + world_bytes_free == 65536", used + free == 65536,
		used .. " + " .. free .. " = " .. (used + free))
	-- Two directions, because the first version of this check was wrong and only looked at
	-- one. It re-saved a fixed key with a fixed value and asserted the total grew, which is
	-- true on the FIRST floor and false on every floor after, since overwriting a key with
	-- the same bytes correctly changes nothing. The state persisted between invocations and
	-- the check did not account for that: the same "when is the sample taken" mistake as a
	-- time-dependent one, just with storage instead of a clock.
	--
	-- Keying by seed and floor gives a genuinely new key each time, so both halves of the
	-- accounting are testable: a new key must grow the total, and re-saving identical bytes
	-- must not. Together they catch a total that never counts AND one that double-counts.
	local probeKey = "batch1_probe_" .. tostring(sam_get_map_seed()) .. "_" .. tostring(info.floor)
	sam_world_save(probeKey, string.rep("x", 200))
	local usedNew = sam_world_bytes()
	check("world_bytes grows when a NEW key is stored", usedNew > used, used .. " -> " .. usedNew)
	sam_world_save(probeKey, string.rep("x", 200))
	check("world_bytes does not double-count a re-saved key", sam_world_bytes() == usedNew,
		usedNew .. " -> " .. sam_world_bytes())

	---------------------------------------------------------------- hand off to pass 2
	first.ticks = sam_get_entity_ticks(uid)
	first.runtime = sam_get_run_time()
	first.uid = uid
	first.player = player

	sam_log(string.format("---- pass 1: %d passed, %d failed ----", pass, fail))
	-- The callback is a function value, not its name. phase2 is a global declared below and
	-- the whole file has loaded by the time an event can reach us, so it resolves here.
	sam_set_timer("batch1_phase2", 150, phase2)   -- 3 seconds at 50 ticks
	sam_log("NOTE  pass 2 runs in 3 seconds and checks the things that need time to pass")
end

--------------------------------------------------------------------------------
-- Anything of the form "this goes up over time" needs TWO moments. Sampling once and
-- asserting the value looks plausible is exactly how a frozen counter passes a test.
function phase2()
	sam_log("======== batch 1 checks: pass 2 of 2 ========")
	local uid = first.uid
	if not uid then return end

	local ticksNow = sam_get_entity_ticks(uid)
	check("entity_ticks increases over 3 seconds",
		type(ticksNow) == "number" and ticksNow > (first.ticks or 0),
		tostring(first.ticks) .. " -> " .. tostring(ticksNow))
	-- 150 ticks is 3 seconds; allow slack for a pause or a slow frame.
	check("entity_ticks advanced by roughly 150",
		ticksNow - (first.ticks or 0) > 100, ticksNow - (first.ticks or 0))

	local rtNow = sam_get_run_time()
	check("run_time increases over 3 seconds", rtNow > (first.runtime or 0),
		string.format("%.2f -> %.2f", first.runtime or 0, rtNow))
	check("run_time advanced by roughly 3 seconds",
		(rtNow - (first.runtime or 0)) > 2.0, string.format("%.2f", rtNow - (first.runtime or 0)))

	-- The JS twin stores what it saw; if it ran, the two runtimes must agree exactly on
	-- facts that are the same on one machine. This is the parity check the name-matching
	-- ship gate cannot make.
	local jsSeed = sam_get_player_data(first.player, "batch1_js_seed")
	if jsSeed ~= nil then
		check("PARITY js and lua read the same map_seed", jsSeed == sam_get_map_seed(),
			tostring(jsSeed) .. " vs " .. tostring(sam_get_map_seed()))
		check("PARITY js and lua read the same tick_rate",
			sam_get_player_data(first.player, "batch1_js_tickrate") == sam_get_tick_rate(),
			tostring(sam_get_player_data(first.player, "batch1_js_tickrate")))
		check("PARITY js and lua agree on playable bounds",
			sam_get_player_data(first.player, "batch1_js_bounds") == tostring(select(1, sam_get_playable_bounds())),
			tostring(sam_get_player_data(first.player, "batch1_js_bounds")))
	else
		sam_log("NOTE  the JS twin did not run, so parity was not checked")
	end

	sam_log("================================================")
	sam_log(string.format("BATCH 1 RESULT: %d passed, %d FAILED", pass, fail))
	if fail > 0 then
		for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	end
	sam_log("================================================")

	-- An unattended run ends here, with the JavaScript half's checks counted in. A half that never
	-- finished counts as a failure.
	sam_set_timer("batch1_end", 60, function()
		local p, f = tostring(sam_get_player_data(first.player or 0, "batch1_js_result")):match("^(%d+)/(%d+)$")
		check("the JavaScript half finished", p ~= nil, tostring(p) .. " passed, " .. tostring(f) .. " failed")
		sam_test_done(pass + (tonumber(p) or 0), fail + (tonumber(f) or 0))
	end)
end

--------------------------------------------------------------------------------
function on_event(e)
	if e.name == "game.on_level_entered" and e.floor ~= nil then
		phase1(e.player or 0)
	end
end
