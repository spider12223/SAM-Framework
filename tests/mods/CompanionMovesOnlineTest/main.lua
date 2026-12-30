-- Companion Moves Online Test: the companion follows the JOINER, and every answer comes from the joiner's own game.
--   online CompanionMovesOnlineTest -- --probe screen
-- The joiner's copy of this script looks at the companion's limbs when asked ("look", every tick) and says what it saw ("saw").
local J, SHIELD_YAW, PARRY_ROLL = 1, math.pi / 5, -math.pi / 4
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

-- the joiner
local watched, parry, shield, rest = nil, 0, 0, 0
local function turn(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function watch()
	local body, arm, left = sam_get_limb(watched, "torso"), sam_get_limb(watched, "right_arm"), sam_get_limb(watched, "left_arm")
	if not (body and arm and left) then return end
	if math.abs(arm.roll - PARRY_ROLL) < 0.05 then parry = parry + 1 end
	if math.abs(turn(left.yaw - body.yaw) - SHIELD_YAW) < 0.1 then shield = shield + 1 else rest = rest + 1 end
end

-- the host
local looking = false
local ash, saw, screen, wait, step, ask, px, py = nil, nil, {}, nil, 0, nil, 0, 0
local function beside(n)   -- n tiles in a straight open line from the companion
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local free = 0
		while free < n and sam_can_stand(ash, px + d[1] * (free + 1), py + d[2] * (free + 1)) do free = free + 1 end
		if free == n then return px + d[1] * n, py + d[2] * n end
	end
end
local function bots()
	local n, uid = 0, nil
	for k, v in pairs(screen) do if k:find("^ally:") and v:find("^" .. J .. "|dummybot|") then n, uid = n + 1, tonumber(k:sub(6)) end end
	return n, uid
end
local steps = {
	function()
		ash = sam_party_spawn(J, { name = "Ash", class = "warrior" })
		check("the joiner's companion spawns", ash ~= nil, ash)
		return 50
	end,
	function()
		for _, m in ipairs(sam_find_entities(math.floor((sam_get_position(ash))), math.floor((select(2, sam_get_position(ash)))), 30, "monster")) do if m ~= ash then sam_remove_entity(m) end end
		sam_set_damage_immune(sam_get_player_uid(J), true)
		sam_monster_equip(ash, "weapon", "RAPIER")
		sam_monster_equip(ash, "shield", "STEEL_SHIELD")
		sam_monster_equip(ash, "breastplate", "IRON_BREASTPIECE")
		sam_set_monster_nametag(ash, { color = 0xFFFFFFFF, glint = 0xFFD700FF, everyone = true })
		looking = true
		return 60
	end,
	function() ask = true return 5 end,
	function()
		check("before: arm and shield rest", saw.parry == 0 and saw.shield == 0 and saw.rest > 5, saw.text)
		check("the parry starts", sam_monster_parry(ash) == true)
		return 70
	end,
	function() ask = true return 5 end,
	function()
		check("the joiner sees the arm parry and come down again", saw.parry >= 15 and saw.parry <= 45, saw.text)
		check("the shield goes up", sam_monster_defend(ash, 150) == true)
		return 100
	end,
	function() ask = true return 5 end,
	function()
		check("the joiner sees the shield up", saw.shield >= 50, saw.text)
		return 100
	end,
	function() ask = true return 5 end,
	function() return 40 end,
	function() ask = true return 5 end,
	function()
		check("and down again", saw.shield == 0 and saw.rest > 10, saw.text)
		check("the joiner sees the name with its glint", (screen["tag:" .. ash] or ""):find("^Ash|FFFFFFFF|0|[-%d.]+|FFD700FF$") ~= nil, screen["tag:" .. ash])
		sam_apply_monster_effect(ash, "PARALYZED", 9000)
		px, py = sam_get_position(ash)
		px, py = math.floor(px), math.floor(py)
		local x, y = beside(1)
		local got = sam_monster_throw_item(ash, sam_add_item_to_container(ash, "TOOL_DUMMYBOT", 3, 4, 0), x and { x = x, y = y } or nil)
		check("the companion throws a bot", got.ok, got.reason)
		return 150
	end,
	function()
		local n, uid = bots()
		check("the joiner's game has the bot as its own", n == 1 and sam_get_follower_leader(uid) == J, n .. " " .. tostring(uid))
		local x, y = beside(1)
		local item
		for _, it in ipairs(sam_monster_get_inventory(ash).pockets) do if it.name:find("ummy") or it.count == 2 then item = it.uid end end
		check("a second one", item and sam_monster_throw_item(ash, item).ok == true, item)
		return 150
	end,
	function()
		check("the joiner's game has both", bots() == 2, (bots()))
		local item
		for _, it in ipairs(sam_monster_get_inventory(ash).pockets) do if it.type == sam_item_id("TOOL_DUMMYBOT") then item = it.uid end end
		local got = item and sam_monster_throw_item(ash, item) or {}
		check("the third is over the joiner's limit", got.reason == "bot_limit", got.reason)
		sam_set_monster_nametag(ash, { color = 0xFFFFFFFF })
		return 60
	end,
	function()
		check("a new style takes the glint away", (screen["tag:" .. ash] or ""):find("^Ash|FFFFFFFF|0|[-%d.]+$") ~= nil, screen["tag:" .. ash])
		sam_send_packet(J, "over", "")
		return 100
	end,
	function() sam_test_done(pass, fail) end,
}

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "look" then watched = tonumber(e.payload) watch()
		elseif e.tag == "tell" then sam_send_packet(0, "saw", parry .. " " .. shield .. " " .. rest); parry, shield, rest = 0, 0, 0
		elseif e.tag == "over" then sam_test_done(1, 0)
		elseif e.tag == "saw" then
			local p, s, r = e.payload:match("(%d+) (%d+) (%d+)")
			saw = { parry = tonumber(p), shield = tonumber(s), rest = tonumber(r), text = "parry " .. p .. ", shield " .. s .. ", rest " .. r }
		elseif e.tag == "screen" and sam_is_host() then
			local k, v = tostring(e.payload):match("^%d+:([^=]+)=(.*)$")
			if k then screen[k] = v ~= "gone" and v or nil end
		end
	elseif e.name == "game.on_game_start" and sam_is_host() and not wait and step == 0 then wait = 200 end
end
function on_tick()
	if looking then sam_send_packet(J, "look", tostring(ash)) end   -- a joiner's script has no on_tick
	if ask then
		if ask == true then saw = nil; sam_send_packet(J, "tell", ""); ask = "asked" end
		if not saw then return end
		ask = nil
	end
	if not wait then return end
	wait = wait - 1
	if wait <= 0 then wait = nil; step = step + 1; wait = steps[step]() end
end
