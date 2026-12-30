-- Companion Moves Test: what the contributor's own tests (MonsterParryTest, MonsterMovesTest, MonsterThrowTest) leave out.
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end
local KINDS = { "human", "shopkeeper", "goblin", "skeleton", "gnome", "kobold", "goatman", "insectoid", "automaton", "incubus",
	"succubus", "vampire", "shadow", "bugbear", "dryad", "myconid", "salamander", "gremlin" }
local ash, px, py, base, now, wait, step = nil, 0, 0, 0, 0, nil, 0
local quiver
local kind, uid, since, first = 0, nil, 0, nil     -- the kind that parries now

local function place()   -- free floor two tiles from the player
	for r = 2, 6 do for dx = -r, r do for dy = -r, r do
		if math.max(math.abs(dx), math.abs(dy)) == r and sam_is_spawnable(px + dx, py + dy) then return px + dx, py + dy end
	end end end
end
local function clearWild()
	for _, m in ipairs(sam_find_entities(px, py, 30, "monster")) do if m ~= ash then sam_remove_entity(m) end end
end
local function clearFloor()   -- a companion takes a shield up off the floor within a few ticks
	for _, i in ipairs(sam_find_entities(px, py, 30, "item")) do sam_remove_entity(i) end
end
local function nextKind()
	if uid then sam_remove_entity(uid) end
	kind, first, since = kind + 1, nil, 0
	if not KINDS[kind] then uid = nil return false end
	local x, y = place()
	uid = sam_spawn_monster(x, y, KINDS[kind])
	if not uid then check(KINDS[kind] .. " spawns", false) return nextKind() end
	sam_apply_monster_effect(uid, "PACIFY", 9000)      -- a swing of its own would end the pose too
	sam_monster_equip(uid, "weapon", "IRON_SWORD")
	return true
end

local steps = {
	function()
		px, py = sam_get_position(sam_get_player_uid(0))
		px, py = math.floor(px), math.floor(py)
		sam_set_damage_immune(sam_get_player_uid(0), true)
		ash = sam_party_spawn(0, { name = "Ash", class = "warrior" })
		return 50
	end,
	function()
		clearWild()
		sam_monster_equip(ash, "shield", "STEEL_SHIELD")
		clearFloor()
		return 25
	end,
	function()
		base = sam_get_ac(ash)
		check("the shield goes up", sam_monster_defend(ash, 500) == true)
		return 25
	end,
	function()
		check("it is up", sam_get_ac(ash) > base, base .. " to " .. sam_get_ac(ash))
		sam_monster_unequip(ash, "shield")
		clearFloor()
		return 5
	end,
	function()
		check("its arm is empty", sam_monster_get_inventory(ash).worn.shield == nil, sam_get_ac(ash))
		sam_monster_equip(ash, "shield", "STEEL_SHIELD")
		return 25
	end,
	function()
		check("the shield was lost: a new one is not raised by the old order", sam_get_ac(ash) == base, sam_get_ac(ash) .. ", down is " .. base)
		sam_monster_defend(ash, 0)
		return 10
	end,
	function()
		check("a new order raises the new one", sam_monster_defend(ash, 500) == true)
		return 25
	end,
	function()
		check("and it is up", sam_get_ac(ash) > base, sam_get_ac(ash))
		sam_monster_equip(ash, "shield", "QUIVER_SILVER", 0, 4, 10)
		return 25
	end,
	function()
		quiver = sam_get_ac(ash)
		sam_monster_defend(ash, 0)
		return 10
	end,
	function()
		check("a quiver is not held up like a shield", quiver == sam_get_ac(ash), quiver .. ", down is " .. sam_get_ac(ash))
		-- a broken bot: Barony does not let a player take one in hand
		local broken = sam_add_item_to_container(ash, "TOOL_DUMMYBOT", 1, 0, 0)
		local got = sam_monster_throw_item(ash, broken)
		check("a broken bot is not thrown", not got.ok and got.reason == "broken", tostring(got.ok) .. " " .. tostring(got.reason))
		sam_remove_item_from_container(ash, "TOOL_DUMMYBOT", 1)
		check("a whole one is", sam_monster_throw_item(ash, sam_add_item_to_container(ash, "TOOL_DUMMYBOT", 1, 1, 0)).ok == true)
		return 75
	end,
	function()
		clearWild()
		nextKind()
		return nil
	end,
	function()
		sam_log(string.format("COMPANIONMOVES RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end,
}
local function go() step = step + 1; wait = steps[step]() end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and step == 0 and not wait then wait = 50 end
end
local again = 0
function on_tick()
	now = now + 1
	if uid then
		since = since + 1
		if since == 25 or since == 60 then sam_monster_equip(uid, "weapon", "IRON_SWORD") end   -- an incubus puts it away
		if since > 25 and sam_monster_parry(uid) then
			if not first then first = since
			else
				local took = since - first
				-- a creature that struck or vanished between the two is busy, not stuck: measure it again (one that is stuck is late every time)
				if took > 45 and again < 4 then again, first = again + 1, since return end
				again = 0
				check(KINDS[kind] .. " parries and leaves the pose", took >= 33 and took <= 45, took .. " ticks")
				if not nextKind() then go() end
			end
		elseif since > 400 then
			check(KINDS[kind] .. " parries and leaves the pose", false, first and "stuck in it" or "never parried")
			if not nextKind() then go() end
		end
	end
	if not wait then return end
	wait = wait - 1
	if wait <= 0 then wait = nil go() end
end
