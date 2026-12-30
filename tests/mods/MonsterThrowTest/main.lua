-- Monster Throw Test: an ally throws tinkering gadgets, unattended.
--
--   tools/run_mod_test.sh MonsterThrowTest        ->  PASS, exit code 0
--
-- Everything happens on a straight line of open floor that starts at the player: Ash, paralysed, on tile 1.
-- Each throw is judged by what came of it: the tile world.on_item_deployed names, the bot that stands there
-- and whom it follows, and who a bomb hurts.
-- Not here: how it looks. Watch that by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, wild, goblin, bots
local px, py, dx, dy, room = 0, 0, 1, 0, 0
local landed          -- the last world.on_item_deployed
local phase, ticksLeft

local function at(n) return px + dx * n, py + dy * n end
local function tile(n) local x, y = at(n) return { x = x, y = y } end
local function put(uid, n) sam_set_position(uid, at(n)) end
local function give(uid, name, count) return sam_add_item_to_container(uid, name, count or 1, 4, 0) end
local function pocket(uid, item)
	for _, it in ipairs(sam_monster_get_inventory(uid).pockets) do if it.uid == item then return it end end
end
local function throw(uid, item, where)
	if not sam_monster_throw_item then return { reason = "no such function" } end
	return sam_monster_throw_item(uid, item or 0, where) or { reason = "nil" }
end
local function onTile(uid, n)
	local x, y = sam_get_position(uid)
	local tx, ty = at(n)
	return math.floor(x) == tx and math.floor(y) == ty
end
local function landedOn(n)
	local x, y = at(n)
	return landed ~= nil and landed.x == x and landed.y == y
end
local function bot(kind)
	for _, uid in ipairs(sam_find_entities(px, py, 6, "monster")) do
		if sam_get_monster_type(uid) == kind and not (bots or {})[uid] then return uid end
	end
end
local function where() return landed and (landed.x .. "," .. landed.y .. " by " .. landed.player) or "nothing landed" end

local sentry, dummy, gyro, bombs, sword

local steps = {
	function()
		ash = sam_party_spawn(0, { name = "Ash", class = "warrior" })
		check("Ash spawns", ash ~= nil, ash)
		sam_set_damage_immune(sam_get_player_uid(0), true)
		return 50              -- Barony dresses a new human a moment later
	end,
	function()
		px, py = sam_get_position(sam_get_player_uid(0))
		px, py = math.floor(px), math.floor(py)
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local n = 0
			while n < 5 and sam_can_stand(ash, px + d[1] * (n + 1), py + d[2] * (n + 1)) do n = n + 1 end
			if n > room then room, dx, dy = n, d[1], d[2] end
		end
		check("4 tiles of open floor beside the player", room >= 4, room)
		check("the player can control 2 bots", sam_get_skill(sam_get_player_uid(0), "PRO_LOCKPICKING") < 40, sam_get_skill(sam_get_player_uid(0), "PRO_LOCKPICKING"))
		sam_apply_monster_effect(ash, "PARALYZED", 9000)
		put(ash, 1)
		for _, it in ipairs(sam_monster_get_inventory(ash).pockets) do sam_remove_item_from_container(ash, it.type, it.count) end
		sentry, dummy, gyro = give(ash, "TOOL_SENTRYBOT"), give(ash, "TOOL_DUMMYBOT", 2), give(ash, "TOOL_GYROBOT")
		bombs, sword = give(ash, "TOOL_FIRE_BOMB", 2), give(ash, "IRON_SWORD")
		return 5
	end,

	-- refused, and nothing is used up
	function()
		local function refused(name, reason, uid, item, to)
			local got = throw(uid, item, to)
			check(name .. ": " .. reason, not got.ok and got.reason == reason, got.reason)
		end
		refused("a uid that is nobody", "no_monster", 999999, sentry)
		refused("a player", "no_monster", sam_get_player_uid(0), sentry)
		refused("an item that is not there", "not_in_pockets", ash, 987654)
		refused("a sword", "unsupported", ash, sword, tile(2))
		refused("a creature and a tile at once", "bad_target", ash, sentry, { uid = ash, x = px, y = py })
		refused("x without y", "bad_target", ash, sentry, { x = px })
		refused("an unknown option", "bad_target", ash, sentry, { target = 1 })
		refused("a word for a number", "bad_target", ash, sentry, { uid = "goblin" })
		refused("itself", "bad_target", ash, sentry, { uid = ash })
		refused("a tile off the map", "bad_target", ash, sentry, { x = -1, y = py })
		refused("3 tiles away", "too_far", ash, sentry, tile(4))
		local x, y = at(3)
		wild = sam_spawn_monster(x, y, "goblin")
		sam_apply_monster_effect(wild, "PARALYZED", 9000)
		refused("a wild goblin's bot", "no_leader", wild, give(wild, "TOOL_DUMMYBOT"))      -- no target: it is not on its feet yet
		sam_remove_entity(wild)
		check("Ash still has them all", pocket(ash, sentry) and pocket(ash, dummy).count == 2 and pocket(ash, bombs).count == 2)
		return 5
	end,

	-- a sentry bot, as far as it goes
	function()
		landed = nil
		local got = throw(ash, sentry, tile(3))
		check("a sentry bot goes 2 tiles", got.ok == true, got.reason)
		check("it is out of the pockets", pocket(ash, sentry) == nil)
		return 75
	end,
	function()
		check("it lands on that tile, as the player's", landedOn(3) and landed.player == 0, where())
		local uid = bot("sentrybot")
		check("a sentry bot stands there", uid and onTile(uid, 3), uid)
		check("and follows the player", uid and sam_get_follower_leader(uid) == 0, uid and sam_get_follower_leader(uid))
		if uid then sam_remove_entity(uid) end
		return 25
	end,

	-- two dummy bots, then no more
	function()
		landed = nil
		check("a dummy bot goes 1 tile", throw(ash, dummy, tile(2)).ok == true)
		check("one is left, under the same uid", pocket(ash, dummy) and pocket(ash, dummy).count == 1)
		return 75
	end,
	function()
		check("it lands on that tile", landedOn(2), where())
		local uid = bot("dummybot")
		check("and follows the player", uid and sam_get_follower_leader(uid) == 0)
		bots = { [uid or 0] = true }
		if uid then sam_apply_monster_effect(uid, "PARALYZED", 9000) put(uid, 4) end
		check("the second", throw(ash, dummy, tile(2)).ok == true)
		return 75
	end,
	function()
		local uid = bot("dummybot")
		check("follows too", uid and sam_get_follower_leader(uid) == 0, uid)
		bots[uid or 0] = true
		local got = throw(ash, gyro, tile(2))
		check("a third bot: bot_limit", not got.ok and got.reason == "bot_limit", got.reason)
		check("and Ash keeps it", pocket(ash, gyro) ~= nil)
		for b in pairs(bots) do if b ~= 0 then sam_remove_entity(b) end end
		return 25
	end,

	-- a bomb: friends walk over it, enemies do not
	function()
		landed = nil
		check("a bomb goes out", throw(ash, bombs, tile(2)).ok == true)
		check("one is left", pocket(ash, bombs) and pocket(ash, bombs).count == 1)
		return 75
	end,
	function()
		check("a bomb is no deployed item", landed == nil, where())
		sam_set_monster_stat(ash, "MAXHP", 900)
		sam_set_monster_stat(ash, "HP", 900)
		put(ash, 2)
		return 50
	end,
	function()
		check("Ash stands on it unhurt", sam_get_hp(ash) == 900, sam_get_hp(ash))
		put(ash, 1)
		put(sam_get_player_uid(0), 2)
		sam_set_damage_immune(sam_get_player_uid(0), false)
		phase = sam_get_hp(sam_get_player_uid(0))
		return 50
	end,
	function()
		check("so does the player", sam_get_hp(sam_get_player_uid(0)) >= phase, sam_get_hp(sam_get_player_uid(0)) .. " of " .. phase)
		sam_set_damage_immune(sam_get_player_uid(0), true)
		put(sam_get_player_uid(0), 0)
		put(ash, 4)
		local x, y = at(2)
		goblin = sam_spawn_monster(x, y, "goblin")
		sam_set_monster_stat(goblin, "MAXHP", 900)
		sam_set_monster_stat(goblin, "HP", 900)
		sam_apply_monster_effect(goblin, "PARALYZED", 9000)
		put(goblin, 2)
		return 50
	end,
	function()
		check("a goblin sets it off", sam_get_hp(goblin) < 900, sam_get_hp(goblin))
		local hp = sam_get_hp(goblin)
		check("a bomb at a creature goes out", throw(ash, bombs, { uid = goblin }).ok == true)
		check("the last one is gone", pocket(ash, bombs) == nil)
		phase = hp
		return 75
	end,
	function()
		check("and hurts it", sam_get_hp(goblin) < phase, sam_get_hp(goblin) .. " of " .. phase)
		sam_log(string.format("MONSTERTHROW RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
		return nil
	end,
}

local step = 0

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and step == 0 and ticksLeft == nil then
		ticksLeft = 50
	elseif e.name == "world.on_item_deployed" then
		landed = { x = e.x, y = e.y, player = e.player }
	end
end

function on_tick()
	if ticksLeft == nil then return end
	ticksLeft = ticksLeft - 1
	if ticksLeft <= 0 then
		ticksLeft = nil
		step = step + 1
		ticksLeft = steps[step]()
	end
end
