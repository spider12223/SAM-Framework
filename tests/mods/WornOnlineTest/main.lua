-- Worn Online Test: the JOINER wears an item with "while_worn", and both machines agree on what it gives, over the stairs too.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 WornOnlineTest
-- The host asks "ask" and the joiner answers with what its own machine says about itself.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local function state()
	return string.format("%d %d %d %s", sam_get_effective_stat(sam_get_player_uid(J), "STR"), sam_get_stat(J, "MAXHP"), sam_get_stat(J, "MAXMP"), tostring(sam_has_effect(J, "LEVITATING")))
end
local function ring() for _, it in ipairs(sam_get_inventory(J) or {}) do if it.name == "wornonline:ring" then return it end end end

local base, says, there
local function want(str, hp, mp, floats) return string.format("%d %d %d %s", base[1] + str, base[2] + hp, base[3] + mp, tostring(floats)) end
local function ask() says = nil; sam_send_packet(J, "ask", "") end
local function both(name, text) check(name, state() == text and says == text, state() .. " | " .. tostring(says) .. " | wanted " .. text) end
local function answered() return says ~= nil end

local stages = {
	{ function() sam_set_damage_immune(sam_get_player_uid(J), true); sam_set_stat(J, "MAXMP", 40); sam_grant_item(J, "wornonline:ring") end, 400, function() return ring() ~= nil end },
	{ function() for _, it in ipairs(sam_get_inventory(J)) do if it.equipped then sam_equip_item(it.uid, false) end end end, 100 },
	{ function() local s, h, m = state():match("(%-?%d+) (%-?%d+) (%-?%d+)"); base = { tonumber(s), tonumber(h), tonumber(m) }; ask() end, 300, answered },
	{ function()
		both("before", want(0, 0, 0, false))
		sam_equip_item(ring().uid)
	end, 400, function() return ring() and ring().equipped end },
	{ function() end, 100 },
	{ ask, 300, answered },
	{ function()
		both("worn", want(3, 20, -5, true))
		check("and no poison takes", sam_apply_effect(J, "POISONED", 100) == false)
		sam_travel_to_level(1)
	end, 1500, function() return there and sam_get_player_uid(J) end },
	{ function() sam_set_damage_immune(sam_get_player_uid(J), true) end, 150 },
	{ ask, 300, answered },
	{ function()
		both("on the next floor", want(3, 20, -5, true))
		sam_equip_item(ring().uid, false)
	end, 400, function() return ring() and not ring().equipped end },
	{ function() end, 100 },
	{ ask, 300, answered },
	{ function()
		both("taken off", want(0, 0, 0, false))
		sam_log(string.format("WORN ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

local stage, wait, ready = 0, nil, nil
function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "says" then says = e.payload
		elseif e.tag == "ask" then sam_send_packet(0, "says", state())
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif sam_is_host() and e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 100
	elseif sam_is_host() and e.name == "game.on_level_entered" and e.player == J and stage > 1 then there = true end
end

function on_tick()
	if not sam_is_host() or not wait then return end
	wait = wait - 1
	if wait > 0 and not (ready and ready()) then return end
	local s = stages[stage]
	if not s then return end
	stage = stage + 1
	s[1]()
	wait, ready = s[2] or 0, s[3]
end
