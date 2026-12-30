-- Monster Parry Test: sam_monster_parry and world.on_monster_attack_start, unattended.
--
--   tools/run_mod_test.sh MonsterParryTest        ->  PASS, exit code 0
--
-- Ash is a party member with an iron sword. The armour number (sam_get_ac) goes up while a parry is
-- open, which is how a script can see it. Being able to parry a second time is the proof that the
-- creature left the pose: a creature stuck in it is busy forever.
-- Then a real fight: a goblin swings at Ash, who holds a shield up, so never swings, and
-- answers each swing with a parry of a rapier. The rapier strikes back, which shows as health the goblin loses.
-- Not here: how the arm looks. Watch that by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, rat, before
local swings = {}          -- every world.on_monster_attack_start by Ash
local goblin, watching, hpThen
local parries, struck, windowEnd = 0, 0, 0
local phase, ticksLeft = nil, nil

-- A free tile next to x, y.
local function beside(x, y)
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		if sam_is_spawnable(x + d[1], y + d[2]) then return x + d[1], y + d[2] end
	end
end

-- Wild creatures near Ash would join in; one rat in 50 even brings a pack of six.
local function clearWild()
	local x, y = sam_get_position(ash)
	for _, uid in ipairs(sam_find_entities(x, y, 20, "monster")) do
		if uid ~= ash then sam_remove_entity(uid) end
	end
end

local steps = {
	function()
		ash = sam_party_spawn(0, { name = "Ash", class = "warrior" })
		check("Ash spawns", ash ~= nil, ash)
		return 50              -- Barony dresses a new human a moment later
	end,
	function()
		check("Ash holds a sword", sam_monster_equip(ash, "weapon", "IRON_SWORD") == true)
		return 50
	end,
	function()
		before = sam_get_ac(ash)
		check("Ash parries", sam_monster_parry(ash) == true)
		check("the weapon counts as armour", sam_get_ac(ash) > before, before .. " to " .. sam_get_ac(ash))
		check("not twice at once", sam_monster_parry(ash) == false)
		return 20
	end,
	function()
		check("still open after 20 ticks", sam_get_ac(ash) > before, sam_get_ac(ash))
		return 30
	end,
	function()
		check("over after 50 ticks", sam_get_ac(ash) == before, sam_get_ac(ash))
		check("Ash left the pose and can parry again", sam_monster_parry(ash) == true)
		return 50
	end,
	function()
		local x, y = beside(sam_get_position(ash))
		rat = x and sam_spawn_monster(x, y, "rat")
		check("a rat has no weapon arm", type(rat) == "number" and sam_monster_parry(rat) == false, rat)
		check("a uid that is nobody", sam_monster_parry(999999) == false)
		sam_set_monster_target_uid(ash, rat)
		swings = {}
		sam_monster_attack(ash)
		local s = swings[1] or {}
		check("a swing is reported once, at once", #swings == 1, #swings)
		check("by Ash, at the rat", s.uid == ash and s.target_uid == rat, tostring(s.uid) .. " at " .. tostring(s.target_uid))
		check("with the sword", s.weapon_type == sam_item_id("IRON_SWORD"), s.weapon_type)
		check("no parry in the middle of a swing", sam_monster_parry(ash) == false)
		return 60
	end,
	function()
		clearWild()
		sam_monster_equip(ash, "weapon", "RAPIER")
		sam_monster_equip(ash, "shield", "STEEL_SHIELD")   -- held up, so Ash never swings: what the goblin loses is the rapier's answer
		sam_set_damage_immune(sam_get_player_uid(0), true)
		-- two tiles in front of the player, where it can be watched, if that is free
		local px, py = sam_get_position(sam_get_player_uid(0))
		local facing = sam_get_facing(0)
		local fx, fy = px + 2 * math.floor(math.cos(facing) + 0.5), py + 2 * math.floor(math.sin(facing) + 0.5)
		if sam_is_spawnable(fx, fy) then sam_set_position(ash, fx, fy) end
		local x, y = beside(sam_get_position(ash))
		goblin = x and sam_spawn_monster(x, y, "goblin")
		check("a goblin to fight", type(goblin) == "number", goblin)
		for _, uid in ipairs({ ash, goblin }) do
			sam_set_monster_stat(uid, "MAXHP", 2000)
			sam_set_monster_stat(uid, "HP", 2000)
		end
		sam_monster_equip(goblin, "weapon", "IRON_SWORD")
		sam_set_monster_target_uid(goblin, ash, true)
		watching = true
		sam_log("FIGHT begins")
		return 1000            -- 20 seconds
	end,
	function()
		watching = false
		check("Ash answers a goblin's swings with parries", parries >= 3, parries)
		check("the rapier strikes back", struck >= 1, struck .. " of " .. parries)
		sam_log(string.format("MONSTERPARRY RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
		return nil
	end,
}

local step = 0
local function advance()
	step = step + 1
	ticksLeft = steps[step]()
end

local function answer(e)
	if e.uid == ash then hpThen = nil return end   -- Ash swings: what the goblin loses now proves nothing
	if e.uid ~= goblin or e.target_uid ~= ash then return end
	if sam_monster_parry(ash) then parries, hpThen, windowEnd = parries + 1, sam_get_hp(goblin), 25 end
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and phase == nil then
		phase, ticksLeft = "run", 50
	elseif e.name == "world.on_monster_attack_start" then
		if watching then answer(e) elseif e.uid == ash then swings[#swings + 1] = e end
	end
end

function on_tick(e)
	if hpThen then
		windowEnd = windowEnd - 1
		if (sam_get_hp(goblin) or hpThen) < hpThen then struck, hpThen = struck + 1, nil
		elseif windowEnd <= 0 then hpThen = nil end
	end
	if watching and ticksLeft % 250 == 0 then sam_monster_defend(ash, 300) end
	if ticksLeft == nil then return end
	ticksLeft = ticksLeft - 1
	if ticksLeft <= 0 then
		ticksLeft = nil
		advance()
	end
end
