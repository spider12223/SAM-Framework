-- Item Data Online Test: the host writes on the JOINER's items; both machines read the same.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 ItemDataOnlineTest
-- The joiner answers "ask" with what its own game reads on its own cloaks.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local function cloaks(player)
	local out = {}
	for _, it in ipairs(sam_get_inventory(player) or {}) do if it.name == "cloak" then out[#out + 1] = it end end
	return out
end
local function read(player)   -- "7,nil" and so on, in order
	local out = {}
	for _, it in ipairs(cloaks(player)) do out[#out + 1] = tostring(sam_get_item_data(it.uid, "kills")) end
	table.sort(out)
	return table.concat(out, ",")
end
local answer, ally, stage, wait = nil, nil, 0, nil
local apples, counting, asking = nil, 0, 0
local function ask() answer = nil; sam_send_packet(J, "ask", "") end
local function marked()
	for _, it in ipairs(cloaks(J)) do if sam_get_item_data(it.uid, "kills") then return it.uid end end
end

local stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		sam_grant_item(J, "CLOAK"); sam_grant_item(J, "CLOAK")
	end, 100 },
	{ function()
		local c = cloaks(J)
		check("the joiner has two cloaks", #c == 2, #c)
		if #c < 2 then return end
		-- twice in one tick, before the joiner's game can have heard of the first
		check("the host writes on one", sam_set_item_data(c[1].uid, "kills", 6) == true)
		check("and counts on at once", sam_set_item_data(c[1].uid, "kills", (sam_get_item_data(c[1].uid, "kills") or 0) + 1) == true and sam_get_item_data(c[1].uid, "kills") == 7, sam_get_item_data(c[1].uid, "kills"))
	end, 2 },
	{ function() check("a moment later the host still knows", read(J) == "7,nil", read(J)); end, 100 },
	{ function() check("the host reads it on the joiner's cloak", read(J) == "7,nil", read(J)); ask() end, 60 },
	{ function()
		check("the joiner's game reads the same", answer == "7,nil", answer)
		local px, py = sam_get_position(sam_get_player_uid(J))
		for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do ally = ally or sam_spawn_monster(px + d[1], py + d[2], "human") end
		check("the joiner has an ally", ally ~= nil and sam_make_follower(J, ally) == true, ally)
	end, 60 },
	{ function()
		local r = sam_give_item_to_ally(J, ally, marked() or 1, 0)
		check("the ally is given it", r.ok == true, r.reason)
	end, 100 },
	{ function()
		local uid
		local inv = sam_monster_get_inventory(ally)
		for _, list in ipairs({ inv.pockets, inv.worn }) do
			for _, it in pairs(list) do if sam_get_item_data(it.uid, "kills") == 7 then uid = it.uid end end
		end
		check("on the ally it still knows", uid ~= nil, uid)
		if not uid then return end
		sam_set_item_data(uid, "kills", 8)
		sam_monster_unequip_to_inventory(ally, "cloak")
		ally = { ally, uid }
	end, 40 },
	{ function()
		local r = type(ally) == "table" and sam_take_item_from_ally(J, ally[1], ally[2], 0) or {}
		check("the joiner takes it back", r.ok == true, r.reason)
	end, 100 },
	{ function() check("back in the joiner's backpack, for the host", read(J) == "8,nil", read(J)); ask() end, 60 },
	{ function() check("and for the joiner", answer == "8,nil", answer); sam_travel_to_level(1) end },
	{ function() check("next floor: the host reads it", read(J) == "8,nil", read(J)); ask() end, 60 },
	{ function()
		check("next floor: the joiner reads it", answer == "8,nil", answer)
		sam_grant_item(J, "FOOD_APPLE", 0, 4, 5)
	end, 60 },
	-- Last, because on a bad connection it makes the channel start over. A pile gets a new number at every
	-- write, and the joiner's backpack keeps changing, so reports with an older number keep arriving.
	{ function()
		for _, it in ipairs(sam_get_inventory(J)) do if it.name == "food_apple" then apples = it.uid end end
		check("the joiner has apples", apples ~= nil, apples)
		counting = apples and 60 or 0
	end, 160 },
	{ function()
		check("sixty quick writes on a pile all count", apples and sam_get_item_data(apples, "kills") == 60, apples and sam_get_item_data(apples, "kills"))
		answer = nil
		asking = 15   -- once a second until the joiner's game has caught up
	end, 800 },
	{ function()
		check("the joiner's game catches up", answer == "60", answer)
		local kept = false
		for _, it in ipairs(sam_get_inventory(J) or {}) do kept = kept or it.uid == apples end
		for _, it in ipairs(sam_get_inventory(J) or {}) do if it.name == "food_apple" then apples = it.uid end end
		sam_log("the uid the host knew it by " .. (kept and "still works" or "changed when the channel started over"))
		check("and the host has not gone back", apples and sam_get_item_data(apples, "kills") == 60, apples and sam_get_item_data(apples, "kills"))
		sam_log(string.format("ITEM DATA ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then sam_send_packet(0, "answer", read(J))
		elseif e.tag == "apples" and not sam_is_host() then
			for _, it in ipairs(sam_get_inventory(J)) do
				if it.name == "food_apple" then sam_send_packet(0, "answer", tostring(sam_get_item_data(it.uid, "kills"))) end
			end
		elseif e.tag == "over" and not sam_is_host() then sam_test_done(1, 0)   -- the verdict is the host's
		elseif sam_is_host() and e.tag == "answer" then answer = tostring(e.payload) end
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 200
	elseif e.name == "game.on_level_entered" and e.player == J and stage > 10 then wait = 150
	end
end

function on_tick()
	if stage == 0 or not wait or not stages[stage] then return end
	if asking > 0 and wait % 50 == 0 then
		if answer == "60" then asking = 0; wait = 2 else asking = asking - 1; sam_send_packet(J, "apples", "") end
	end
	if counting > 0 then
		counting = counting - 1
		if counting % 3 == 0 then sam_grant_item(J, "TOOL_TORCH") end
		sam_set_item_data(apples, "kills", (sam_get_item_data(apples, "kills") or 0) + 1)
	end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
