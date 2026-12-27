-- Monster Parry Test: sam_monster_parry and world.on_monster_attack_start, unattended.
--
--   tools/run_mod_test.sh MonsterParryTest        ->  PASS, exit code 0
--
-- Ash is a party member with an iron sword. The armour number (sam_get_ac) goes up while a parry is
-- open, which is how a script can see it. Being able to parry a second time is the proof that the
-- creature left the pose: a creature stuck in it is busy forever.
-- Not here: how the arm looks, and a rapier's strike back. Watch those by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, rat, before
local swings = {}          -- every world.on_monster_attack_start seen
local phase, ticksLeft = nil, nil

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
		local x, y = sam_get_position(ash)
		rat = sam_spawn_monster("rat", x + 1, y)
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

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and phase == nil then
		phase, ticksLeft = "run", 50
	elseif e.name == "world.on_monster_attack_start" and e.uid == ash then
		swings[#swings + 1] = e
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
