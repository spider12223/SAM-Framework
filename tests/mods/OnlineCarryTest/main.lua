-- Online Carry Test: both players of a real two-player game fall, and a companion carries the run on.
--
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57165 OnlineCarryTest
--
-- The joiner's side is what the JOINER'S own script answers about its own player, never the host's copy.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local phase, tick, ash, ended, floor0, entered = nil, 0, nil, false, nil, false
local answer = {}
local function ask() answer = {}; sam_send_packet(J, "ask", "") end
local function saw() return "hp " .. tostring(answer.hp) .. ", ghost " .. tostring(answer.ghost) .. ", floor " .. tostring(answer.floor) end
local function finish()
	sam_log(string.format("ONLINE CARRY RESULT: %d passed, %d FAILED", pass, fail))
	sam_send_packet(J, "over", "")
	phase, tick = "bye", 0
end

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then
			local me = sam_local_player()
			sam_send_packet(0, "answer", string.format("hp=%s;ghost=%s;floor=%s", tostring(sam_get_stat(me, "HP")), tostring(sam_is_ghost(me)), tostring(sam_get_floor())))
		elseif e.tag == "over" and not sam_is_host() then
			sam_test_done(1, 0)
		elseif e.tag == "answer" and sam_is_host() then
			for k, v in tostring(e.payload):gmatch("([^;=]+)=([^;]*)") do answer[k] = v end
		end
	elseif not sam_is_host() then
		return
	elseif e.name == "game.on_game_start" and phase == nil then
		phase, tick = "start", 0
	elseif e.name == "game.on_game_end" then
		ended = true
	elseif e.name == "game.on_level_entered" and phase == "walk" then
		entered, tick = true, 0
	end
end

function on_tick()
	if phase == nil then return end
	tick = tick + 1
	if phase == "start" and tick == 150 then
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		ash = sam_party_spawn(J, { name = "Ash", class = "warrior", carry_on = true })
		check("the joiner's companion spawns", ash ~= nil, ash)
		if not ash then return finish() end
		sam_set_damage_immune(ash, true)
		floor0 = sam_get_floor()
		-- somewhere it can walk to the exit from, with the doors on the way open
		local ex, ey = sam_get_exit_position()
		for _, d in ipairs(sam_find_entities(ex, ey, 40, "door") or {}) do sam_set_door(d, true) end
		local put
		for r = 5, 3, -1 do for dx = -r, r do for dy = -r, r do
			if not put and math.max(math.abs(dx), math.abs(dy)) == r and sam_can_stand(ash, ex + dx, ey + dy) then put = sam_set_position(ash, ex + dx, ey + dy) end
		end end end
		check("it stands a few tiles from the exit", put == true, put)
		ask()
	elseif phase == "start" and tick == 250 then
		check("before: the joiner is alive", tonumber(answer.hp or 0) > 0, saw())
		sam_set_stat(0, "HP", 0)
		sam_set_stat(J, "HP", 0)
		phase, tick = "walk", 0
	elseif phase == "walk" and not entered and tick == 60 then
		ask()
	elseif phase == "walk" and not entered and tick == 110 then
		check("both players are down, on both machines", sam_get_stat(0, "HP") <= 0 and tonumber(answer.hp or 1) <= 0, "host hp " .. tostring(sam_get_stat(0, "HP")) .. ", joiner " .. saw())
		check("and the run goes on", ended == false, ended)
	elseif phase == "walk" and not entered and tick == 60 * 50 then
		check("the companion takes the party down within a minute", false, "floor " .. tostring(sam_get_floor()) .. ", ended " .. tostring(ended))
		finish()
	elseif phase == "walk" and entered and tick >= 150 then
		-- with lost messages the joiner arrives late: ask every second, 15 seconds at most
		local there = tonumber(answer.hp or 0) > 0 and answer.ghost == "false" and tonumber(answer.floor) == sam_get_floor()
		if not there and tick < 900 then
			if tick % 50 == 0 then ask() end
			return
		end
		check("the companion took the party down", sam_get_floor() == floor0 + 1 and ended == false, sam_get_floor())
		check("the host stands again", sam_get_stat(0, "HP") > 0, sam_get_stat(0, "HP"))
		check("the joiner stands again, on its own machine, on the same floor", tonumber(answer.hp or 0) > 0 and answer.ghost == "false" and tonumber(answer.floor) == sam_get_floor(), saw())
		local led
		for _, m in ipairs(sam_party_list() or {}) do if m.name == "Ash" then led = m.leader end end
		check("and still leads Ash", led == J, led)
		finish()
	elseif phase == "bye" and tick == 50 then
		sam_test_done(pass, fail)
	end
end
