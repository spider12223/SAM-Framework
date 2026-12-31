-- Carry Online Test: the host gives the JOINER a bigger bag and more rings, and both use one stash.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 CarryOnlineTest -- --probe carry
--   tests/mods/CarryOnlineTest/check_log.sh <the joiner's log>   what the joiner's own windows showed
-- The joiner's script answers "ask" with what its machine says, and does what "do" tells it.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local function rings(player, name)
	local n, on = 0, 0
	for _, it in ipairs(sam_get_inventory(player) or {}) do
		if it.name == name then n = n + 1; if it.equipped then on = on + 1 end end
	end
	return n, on
end
-- Rows, extra rings, and the rings of strength: how many, how many worn.
local function state(player)
	local n, on = rings(player, "ring_strength")
	return sam_get_backpack_rows(player) .. " " .. sam_get_extra_rings(player) .. " " .. n .. " " .. on
end
local function inside(chest)
	local out = {}
	for _, it in ipairs(sam_get_container_items(chest) or {}) do out[#out + 1] = it.name .. "*" .. it.count end
	table.sort(out)
	return table.concat(out, " ")
end
local function str() return sam_get_effective_stat(sam_get_player_uid(J), "STR") end

local answer, asked, equips, floors = nil, 0, 0, 0
local did   -- the last thing the joiner was told to do and did
local opened = {}   -- who opened which chest
local own, plain, a, b
-- Ask the joiner's machine until it says this and the host sees the same, or the stage's time is up.
local function both(want)
	return function()
		local w = type(want) == "function" and want() or want
		if answer == w and state(J) == w then return true end
		if asked <= 0 then asked = 50; sam_send_packet(J, "ask", "") end
		asked = asked - 1
	end
end
local function holds(chest, want) return function() return inside(chest()) == want end end
local function tell(line) sam_send_packet(J, "do", line) end

-- Two free tiles that both players can reach.
local function freeTiles()
	local px, py = sam_get_position(sam_get_player_uid(J)); px, py = math.floor(px), math.floor(py)
	local out = {}
	for _, o in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
		if sam_can_stand(sam_get_player_uid(J), px + o[1], py + o[2]) then out[#out + 1] = { px + o[1], py + o[2] } end
	end
	return out
end

local steps = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		own, plain = rings(J, "ring_strength"), str()
		check("the joiner gets a bigger bag and more rings", sam_set_backpack_rows(J, 3) == true and sam_set_extra_rings(J, 2) == true)
		check("the host's own stay as they were", sam_get_backpack_rows(0) == 0 and sam_get_extra_rings(0) == 0)
		for _ = 1, 2 do sam_grant_item(J, "RING_STRENGTH", 1) end
	end },
	{ function()
		check("the joiner's game has them", answer == "3 2 " .. own + 2 .. " " .. own, answer)
		for _, it in ipairs(sam_get_inventory(J)) do
			if it.name == "ring_strength" and not it.equipped then check("the host puts one on the joiner", sam_equip_item(it.uid) == true, it.uid) end
		end
	end, both(function() return "3 2 " .. own + 2 .. " " .. own end) },
	{ function()
		check("both machines see them worn", answer == "3 2 " .. own + 2 .. " " .. own + 2 and state(J) == answer, answer)
		check("the host counts their strength", str() == plain + 4, plain .. " -> " .. str())
		check("and heard of each", equips == 2, equips)
		tell("CARRY show worn")
		local free = freeTiles()
		check("there is room for two chests", #free >= 2, #free)
		a = sam_spawn_chest(free[1][1], free[1][2]); b = sam_spawn_chest(free[2][1], free[2][2])
		check("a stash in both", sam_set_chest_stash(a, true, "both") == true and sam_set_chest_stash(b, true, "both") == true)
		sam_add_item_to_container(a, "FOOD_APPLE", 3)
	end, both(function() return "3 2 " .. own + 2 .. " " .. own + 2 end), 100 },
	{ function() sam_log("CARRY open " .. a .. " 1") end, nil, 100 },
	{ function()
		check("the joiner opened it", opened[J] == a, opened[J])
		tell("CARRY show opened")
		sam_log("CARRY open " .. b .. " 0")   -- in use: the host must not see into it
		sam_grant_item(J, "IRON_HELM")
	end, nil, 100 },
	{ function()
		sam_log("CARRY show the host")
		tell("CARRY put iron_helm")
	end, nil, 50 },
	{ function()
		check("what the joiner puts in is there", inside(b) == "apple*3 iron helm*1", inside(b))
		check("the host's chest may show another one meanwhile", sam_set_chest_stash(b, true, "second") == true)
		sam_add_item_to_container(b, "IRON_SWORD")
		check("the joiner's chest shows another page", sam_set_chest_stash(b, true, "third") == true and sam_set_chest_stash(a, true, "second") == true)
	end, holds(function() return b end, "apple*3 iron helm*1"), 100 },
	{ function() tell("CARRY when 1 show the second page"); tell("CARRY when 1 take") end, nil, 100 },
	{ function()
		check("what the joiner takes out is gone", inside(a) == "", inside(a))
		tell("CARRY when 0 show taken")
	end, holds(function() return a end, "") },
	{ function()
		floors = 0
		sam_travel_to_level(2)
	end, function() return did == "CARRY when 0 show taken" end },
	{ function()
		check("after the stairs both see the same", answer == "3 2 " .. own + 2 .. " " .. own + 2 and state(J) == answer, answer .. " | " .. state(J))
		check("and the strength", str() == plain + 4, str())
		tell("CARRY show next floor")
		check("no more extra rings", sam_set_extra_rings(J, 0) == true and sam_set_backpack_rows(J, 0) == true)
	end, function() return floors > 0 and both("3 2 " .. own + 2 .. " " .. own + 2)() end, 100 },
	{ function()
		check("they come off", answer == "0 0 " .. own + 2 .. " " .. own and state(J) == answer, answer .. " | " .. state(J))
		check("the strength goes", str() == plain, str())
		tell("CARRY show the end")
	end, both(function() return "0 0 " .. own + 2 .. " " .. own end) },
	{ function() sam_send_packet(J, "over", "") end, nil, 100 },
	{ function() sam_test_done(pass, fail) end, nil, 50 },
}

-- A step: what it does, what it waits for first (30 seconds at most), how many ticks it waits after that.
local at, waited, rest = 0, 0, nil
function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then if e.tag == "answer" then answer = tostring(e.payload) elseif e.tag == "did" then did = e.payload end
		elseif e.tag == "ask" then sam_send_packet(0, "answer", state(J))
		elseif e.tag == "do" then sam_log(e.payload); sam_send_packet(0, "did", e.payload)
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and at == 0 then at, rest = 1, 100
	elseif e.name == "player.on_chest_opened" then opened[e.player] = e.chest_uid
	elseif e.name == "game.on_level_entered" and e.player == J then floors = floors + 1
	elseif e.name == "player.on_equip" and e.player == J and e.slot == "ring" and at > 1 then equips = equips + 1 end
end

function on_tick()
	local s = steps[at]
	if not s then return end
	if not rest then
		waited = waited + 1
		if s[2] and not s[2]() and waited < 1500 then return end
		rest = s[3] or 25
	end
	rest = rest - 1
	if rest > 0 then return end
	at, waited, rest = at + 1, 0, nil
	s[1]()
end
