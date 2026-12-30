-- Teleport Online Test: the host moves the joiner again and again while a mod keeps talking. They must arrive soon.
-- loss=20: Barony sent only the two newest unanswered messages again, and a repeat got no second receipt. Hundreds of messages
-- that had arrived long ago stood in the way of the ones that had not, and a lost teleport came up to eleven seconds late.
local J, ROUNDS = 1, 12
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end
local function near(x, y, spot) return x and math.abs(x - spot[1]) <= 1 and math.abs(y - spot[2]) <= 1 end

local spots, said, round, wait, here, there, missed = {}, nil, 0, nil, 0, 0, ""
local function find_spots()   -- the joiner's own place, and the farthest one in a straight clear line from it
	local uid = sam_get_player_uid(J)
	local x, y = sam_get_position(uid)
	local best = 0
	spots[1] = { x, y }
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		for far = 1, 20 do
			local tx, ty = x + d[1] * far, y + d[2] * far
			if not (sam_is_spawnable(tx, ty) and sam_can_stand(uid, tx, ty)) then break end
			if far > best then best, spots[2] = far, { tx, ty } end
		end
	end
	check("two places in a clear line", best >= 4, spots[2], spots[2] and x .. "," .. y .. " and " .. spots[2][1] .. "," .. spots[2][2])
end

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "where" then local x, y = sam_get_position(sam_get_player_uid(J)); sam_send_packet(0, "at", x .. " " .. y)
		elseif e.tag == "at" then said = e.payload
		elseif e.tag == "over" then sam_test_done(1, 0) end
	elseif e.name == "game.on_game_start" and sam_is_host() and not wait then wait = 300 end
end

function on_tick()
	if not wait then return end
	if round > 0 then sam_send_packet(J, "talk", tostring(wait)) end
	wait = wait - 1
	if wait > 0 then return end
	if round == 0 then
		find_spots()
		sam_set_damage_immune(sam_get_player_uid(J), true)
	elseif said then
		local spot = spots[round % 2 + 1]
		local x, y = sam_get_position(sam_get_player_uid(J))
		local jx, jy = said:match("(%d+) (%d+)")
		if near(x, y, spot) then here = here + 1 end
		if near(tonumber(jx), tonumber(jy), spot) then there = there + 1 else missed = missed .. " " .. round .. ":" .. said:gsub(" ", ",") end
	else
		wait = 10; return   -- the answer is still on its way
	end
	said, round = nil, round + 1
	if round > ROUNDS or not spots[2] then
		check("the joiner is where the host put them, says the host", here == ROUNDS, here .. " of " .. ROUNDS)
		check("and says the joiner's own game", there == ROUNDS, there .. " of " .. ROUNDS .. missed)
		sam_send_packet(J, "over", "")
		wait = nil; sam_set_timer("done", 100, function() sam_test_done(pass, fail) end); return   -- the joiner must hear it first
	end
	local spot = spots[round % 2 + 1]
	if not sam_set_position(sam_get_player_uid(J), spot[1], spot[2]) then sam_log("  refused in round " .. round) end
	wait = 200
	sam_set_timer("ask", 60, function() sam_send_packet(J, "where", "") end)
end
