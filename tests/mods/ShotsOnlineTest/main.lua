-- Shots Online Test: do the host's shots look the same on the JOINER's machine, and are the joiner's shots the joiner's?
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 ShotsOnlineTest -- --probe hands
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local X, Y, R = nil, nil, 6
local MODEL = "1787"
local now, answer, asked, died = 0, nil, false, {}
local s, a, far, near, samples

local function room()
	local l = sam_get_level_info()
	X, Y = l.width // 2, l.height // 2
	local under = sam_get_tile(sam_get_position(sam_get_player_uid(0)))
	for _, uid in ipairs(sam_find_entities(X, Y, 40, "monster")) do sam_remove_entity(uid) end
	for x = X - R - 1, X + R + 1 do for y = Y - R - 1, Y + R + 1 do
		local edge = math.abs(x - X) > R or math.abs(y - Y) > R
		sam_set_tile(x, y, 0, under.floor); sam_set_tile(x, y, 2, under.ceiling)
		sam_set_tile(x, y, 1, edge and under.floor or 0)
	end end
end
local function at(uid) local x, y = sam_get_position_precise(uid); if x then return x / 16, y / 16 end end
local function ask(uid) answer, asked = nil, true; sam_send_packet(J, "where", tostring(uid)) end   -- "x y glows", or "none"

local stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		room()
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true); sam_set_position(sam_get_player_uid(p), X - 5 + p * 10, Y - 5) end
	end, 150 },
	{ function() s = sam_spawn_projectile(X, Y, 0.6, 1.5, 0, 1000, MODEL, 0, { bounces = 999 }); samples, near, far = 0, 0, 0; sam_set_glow(s, { light = "magic_red", sparks = 4 }) end, 100 },
	-- twenty looks at a bouncing shot, compared in on_tick
	{ function() ask(s) end, 1, repeats = 20, each = function()
		local x, y = at(s); local jx, jy = answer:match("^(%S+) (%S+)")
		samples = samples + 1
		if x and tonumber(jx) then local d = math.sqrt((x - jx) ^ 2 + (y - jy) ^ 2); if d < 1.5 then near = near + 1 end; far = math.max(far, d) end
	end },
	{ function() check("the joiner's shot is where the host's is", near >= 18, string.format("%d of %d, at most %.2f tiles off", near, samples, far)); ask(s) end, 20 },
	{ function() check("it glows there", answer and answer:match("(%d+)$") == "1", answer); sam_set_glow(s, nil) end, 100 },
	{ function() ask(s) end, 20 },
	{ function() check("and stops glowing", answer and answer:match("(%d+)$") == "0", answer); sam_set_glow(s, { light = "magic_red" }) end, 100 },
	{ function() sam_remove_entity(s) end, 150 },
	{ function() ask(s) end, 20 },
	{ function()
		check("a shot that is gone takes its light along", answer == "none 0", answer)
		a = sam_spawn_monster(X, Y, "rat"); sam_apply_monster_effect(a, "PARALYZED", 2000)
	end, 50 },
	{ function() local x, y = sam_get_position(a); sam_spawn_projectile(X - 4, Y, math.atan(y - Y, x - X + 4), 6, 500, 300, MODEL, 0, { owner = sam_get_player_uid(J), homing = 0.2 }) end, 100 },
	{ function() check("the joiner's shot, the joiner's kill", died[a] == sam_get_player_uid(J), died[a]) end, 1 },
	{ function() s = sam_spawn_projectile(X, Y, 0, 4, 0, 1000, MODEL, 0, { orbit = 2, pierce = 999, owner = sam_get_player_uid(J) }) end, 100 },
	{ function() ask(s) end, 20 },
	{ function()
		local px, py = at(sam_get_player_uid(J)); local jx, jy = tostring(answer):match("^(%S+) (%S+)")
		local d = tonumber(jx) and tonumber(jy) and math.sqrt((px - jx) ^ 2 + (py - jy) ^ 2) or -1
		check("a shot circling the joiner circles them on their own screen", d > 1 and d < 3, d)
		sam_log(string.format("SHOTS ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end, 1 },
}

local stage, wait, times = 0, nil, 0
local looking   -- the joiner's half: what the host asked about
function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then answer = e.tag == "there" and e.payload or answer
		elseif e.tag == "where" then
			looking = tonumber(e.payload); sam_log("HANDS look")   -- the probe knows how many glows there are
		elseif e.tag == "look" and looking then
			local x, y = at(looking); looking = nil
			sam_send_packet(0, "there", (x and string.format("%.3f %.3f", x, y) or "none") .. " " .. (e.payload:match("glows=(%d+)") or "?"))
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 60
	elseif e.name == "on_monster_died" then died[e.monster_uid] = e.killer_uid end
end

function on_tick()
	now = now + 1
	local st = stages[stage]
	if not wait or not st then return end
	wait = wait - 1
	if asked and answer then
		asked, wait = false, 0
		local before = stages[stage - 1]
		if before and before.each then before.each(); times = times + 1; if times < before.repeats then stage = stage - 1; st = before end end
	end
	if wait > (asked and -500 or 0) then return end   -- a lost packet comes late, ten seconds at most
	asked, stage, wait = false, stage + 1, st[2]
	st[1]()
end
