-- Monster Cast Test: world.on_monster_spell_cast, unattended.
--
--   tools/run_mod_test.sh MonsterCastTest        ->  PASS, exit code 0
--
-- Ash is a party member of player 0. We make Ash cast, then a player cast, then give Ash a magic
-- staff and set it on a goblin. Only Ash's cast may fire the event; a staff zap is not a cast.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, goblin, player
local casts = {}          -- every world.on_monster_spell_cast event seen
local goblinHits = 0      -- times the goblin was hurt while Ash held the staff
local phase, ticksLeft = nil, nil

local function castsBy(uid)
	local n = 0
	for _, c in ipairs(casts) do if c.uid == uid then n = n + 1 end end
	return n
end

local function firstBy(uid)
	for _, c in ipairs(casts) do if c.uid == uid then return c end end
	return {}
end

local function spawnNear(name)
	local px, py = sam_get_position(player)
	for _, d in ipairs({ { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 }, { 2, 2 }, { -2, -2 } }) do
		local uid = sam_spawn_monster(px + d[1], py + d[2], name)
		if uid then return uid end
	end
end

local steps = {
	function()   -- Ash casts
		player = sam_get_player_uid(0)
		ash = sam_party_spawn(0, { name = "Ash", class = "wizard" })
		check("Ash spawns", ash ~= nil, ash)
		return 25
	end,
	function()
		casts = {}
		check("Ash's cast goes out", sam_monster_cast_spell(ash, "spell_forcebolt") ~= nil)
		return 100
	end,
	function()   -- 2 s later
		local c = firstBy(ash)
		check("a monster's cast fires the event", castsBy(ash) == 1, #casts .. " events, " .. castsBy(ash) .. " from Ash")
		check("spell_name is the engine's name", c.spell_name == "spell_forcebolt", c.spell_name)
		check("leader is its player", c.leader == 0, c.leader)
		casts = {}
		check("a player's cast goes out", sam_cast_spell(0, "spell_forcebolt") == true)
		return 50
	end,
	function()
		check("a player's cast does not fire it", castsBy(player) == 0, castsBy(player) .. " events with the player's uid")
		-- A staff, a goblin to zap, and Ash told to fight it. With only a staff in hand Ash has no
		-- spell of its own to cast (a human casts only through a spellbook weapon or a staff), so any
		-- event from Ash in this window would be the zap being miscounted.
		check("Ash holds a staff", sam_monster_equip(ash, "weapon", "MAGICSTAFF_MAGICMISSILE") == true)
		goblin = spawnNear("goblin")
		check("a goblin spawns", goblin ~= nil, goblin)
		check("Ash targets it", sam_set_monster_target_uid(ash, goblin) == true)
		casts, goblinHits = {}, 0
		return 150   -- 3 s
	end,
	function()
		-- Without this the next check would pass for an Ash that never zapped.
		check("Ash really zapped the goblin with the staff", goblinHits > 0, goblinHits .. " hits")
		check("a wand zap is not a cast", castsBy(ash) == 0, castsBy(ash) .. " events from Ash")
		-- The engine's own path: a spellbook in hand makes Ash cast through Entity::attack, not
		-- through sam_monster_cast_spell.
		check("Ash holds a spellbook", sam_monster_equip(ash, "weapon", "SPELLBOOK_FORCEBOLT") == true)
		goblin = spawnNear("goblin")
		check("a second goblin spawns", goblin ~= nil, goblin)
		check("Ash targets it", sam_set_monster_target_uid(ash, goblin) == true)
		casts = {}
		return 150
	end,
	function()
		local c = firstBy(ash)
		check("a monster's own cast fires the event", castsBy(ash) > 0, castsBy(ash) .. " events from Ash")
		check("and names the spell in the book", c.spell_name == "spell_forcebolt", c.spell_name)
		sam_log(string.format("MONSTERCAST RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
		return nil
	end,
}

local step = 0
local function advance()
	step = step + 1
	ticksLeft = steps[step]()
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and phase == nil then
		phase, ticksLeft = "run", 50
	elseif e.name == "world.on_monster_spell_cast" then
		casts[#casts + 1] = e
	elseif e.name == "on_monster_damaged" and goblin ~= nil and e.monster_uid == goblin then
		goblinHits = goblinHits + 1   -- nobody else is near it: this is Ash's staff (a spell hit names no killer)
	end
end

function on_tick(e)
	if ticksLeft == nil then return end
	ticksLeft = ticksLeft - 1
	if ticksLeft <= 0 then
		ticksLeft = nil
		advance()
	end
end
