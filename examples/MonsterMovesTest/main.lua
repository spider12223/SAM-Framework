-- Monster Moves Test: aimed casts, sneaking and a raised shield, unattended.
--
--   tools/run_mod_test.sh MonsterMovesTest        ->  PASS, exit code 0
--
-- The casts happen on a straight line of open floor, starting at the player. Whoever must not move is
-- paralysed. Each cast is judged by what it did, not by its answer: Curse Flesh by its effect on the
-- goblin, Hologram by where the copy stands, a focus by the effect it leaves.
-- Sneaking is judged on another line, away from the player, by a goblin 3 tiles away that looks at Ash. Its PER is set so that it would see Ash
-- at about 4.5 tiles, and a sneaking Ash at half that.
-- Not here: how any of it looks. Watch that by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, goblin, acBefore
local px, py, dx, dy, room = 0, 0, 1, 0, 0
local lookX, lookY, lookDx, lookDy   -- the line for sneaking: the goblin on its first tile, Ash on its fourth
local swings = 0
local looking, sawAsh = false, false
local blind, brightest = 0, 0
local phase, ticksLeft = nil, nil

local function at(n) return px + dx * n, py + dy * n end
local function put(uid, n) sam_set_position(uid, at(n)) end

local function openLine()
	px, py = sam_get_position(sam_get_player_uid(0))
	px, py = math.floor(px), math.floor(py)
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local n = 0
		while n < 6 and sam_can_stand(ash, px + d[1] * (n + 1), py + d[2] * (n + 1)) do n = n + 1 end
		if n > room then room, dx, dy = n, d[1], d[2] end
	end
end

local function lookAt(n) return lookX + lookDx * n, lookY + lookDy * n end

local function findLookLine()
	for far = 6, 24 do
		for ox = -far, far do
			for oy = -far, far do
				if math.max(math.abs(ox), math.abs(oy)) == far then
					for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
						local n = ox * d[1] + oy * d[2] > 0 and 0 or 9      -- the player is behind the goblin's back
						while n < 4 and sam_can_stand(ash, px + ox + d[1] * n, py + oy + d[2] * n) do n = n + 1 end
						if n == 4 and #sam_find_entities(px + ox, py + oy, 8, "monster") == 0 then   -- nobody else to look at
							lookX, lookY, lookDx, lookDy = px + ox, py + oy, d[1], d[2]
							return true
						end
					end
				end
			end
		end
	end
	return false
end

local function newGoblin(x, y, still)
	if goblin then sam_remove_entity(goblin) end
	goblin = sam_spawn_monster(x, y, "goblin")
	sam_set_monster_stat(goblin, "MAXHP", 9000)
	sam_set_monster_stat(goblin, "HP", 9000)
	if still then sam_apply_monster_effect(goblin, "PARALYZED", 3000) end
end

local function hologramNear(x, y)
	for _, uid in ipairs(sam_find_entities(x, y, 1.5, "monster")) do
		if sam_get_monster_type(uid) == "hologram" then return uid end
	end
end

-- The light on Ash flickers, and some goblins carry a torch: the brightest moment counts, and the goblin is blind until it is known.
local function setSight()
	brightest = math.max(brightest, 24, sam_get_light_at(sam_get_position(ash)))
	blind = blind - 1
	sam_set_monster_stat(goblin, "PER", blind > 0 and -200 or math.floor((72 - brightest) / 4))
end

local function lookForAsh()
	local gx, gy = lookAt(0)
	newGoblin(gx, gy, false)
	blind, brightest = 100, 0
	setSight()
	looking, sawAsh = true, false
	return 250      -- it looks around once a second
end

-- Wild creatures near Ash would join in.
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
		sam_set_damage_immune(sam_get_player_uid(0), true)
		return 50              -- Barony dresses a new human a moment later
	end,
	function()
		sam_set_monster_stat(ash, "MAXHP", 2000)      -- the goblin that sees Ash also attacks
		sam_set_monster_stat(ash, "HP", 2000)
		openLine()
		check("4 tiles of open floor beside the player", room >= 4, room)
		sam_apply_monster_effect(ash, "PARALYZED", 9000)
		put(ash, 1)
		local x, y = at(3)
		newGoblin(x, y, true)
		return 25
	end,

	-- aimed at a creature
	function()
		sam_monster_cast_spell(ash, "spell_curse_flesh")
		check("without a target a touch spell does nothing", not sam_monster_has_effect(goblin, "CURSE_FLESH"))
		check("aimed, it goes out", sam_monster_cast_spell(ash, "spell_curse_flesh", { uid = goblin }) == true)
		return 5
	end,
	function()
		check("and the goblin is cursed", sam_monster_has_effect(goblin, "CURSE_FLESH") == true)
		local x, y = at(1)
		sam_monster_face(ash, x - dx, y - dy)      -- its back to the goblin
		local missile = sam_monster_cast_spell(ash, "spell_forcebolt", { uid = goblin })
		check("a bolt answers its uid", type(missile) == "number", missile)
		return 1
	end,

	-- aimed at a tile
	function()
		local x, y = at(4)
		check("a spell on a tile goes out", sam_monster_cast_spell(ash, "spell_hologram", { x = x, y = y }) == true)
		return 5
	end,
	function()
		local x, y = at(4)
		local copy = hologramNear(x, y)
		check("the hologram stands there", copy ~= nil, copy)
		if copy then sam_remove_entity(copy) end
		return 5
	end,

	-- a focus
	function()
		check("a holy focus goes out", sam_monster_cast_spell(ash, "spell_foci_light_purity", { charge = 8 }) == true)
		return 5
	end,
	function()
		check("Ash has its effect", sam_monster_has_effect(ash, "FOCI_LIGHT_PURITY") == true)
		check("and so has the player beside Ash", sam_has_effect(0, "FOCI_LIGHT_PURITY") == true)
		check("a dark focus goes out", sam_monster_cast_spell(ash, "spell_foci_dark_suppress", { uid = goblin, charge = 8 }) == true)
		return 50
	end,
	function()
		check("the goblin is rooted", sam_monster_has_effect(goblin, "ROOTED") == true)

		-- refused
		local x, y = at(4)
		local function refused(name, spell, opts)
			local got = sam_monster_cast_spell(ash, spell, opts)
			check(name .. " is refused", got == false, got)
		end
		refused("a touch spell on a tile", "spell_curse_flesh", { x = x, y = y })
		refused("a spell that is cast on a wall", "spell_tunnel", { x = x, y = y })
		refused("a creature and a tile at once", "spell_hologram", { uid = goblin, x = x, y = y })
		refused("x without y", "spell_hologram", { x = x })
		refused("an unknown option", "spell_hologram", { target = goblin })
		refused("a word for a number", "spell_hologram", { uid = "goblin" })
		refused("a charge of 0", "spell_foci_light_purity", { charge = 0 })
		refused("a charge of 128", "spell_foci_light_purity", { charge = 128 })
		refused("a uid that is nobody", "spell_hologram", { uid = 999999 })
		refused("a tile off the map", "spell_hologram", { x = -1, y = y })

		-- sneaking
		check("a uid that is nobody cannot sneak", sam_set_monster_sneaking(999999, true) == false)
		local found = findLookLine()
		check("4 tiles of open floor away from the player", found, lookX)
		if not found then lookX, lookY, lookDx, lookDy = px, py, dx, dy end
		sam_set_position(ash, lookAt(3))
		check("Ash sneaks", sam_set_monster_sneaking(ash, true) == true)
		return lookForAsh()
	end,
	function()
		check("the goblin does not see a sneaking Ash", not sawAsh, sam_get_monster_target_uid(goblin))
		check("Ash stops sneaking", sam_set_monster_sneaking(ash, false) == true)
		return lookForAsh()
	end,
	function()
		check("now it sees Ash", sawAsh, sam_get_monster_target_uid(goblin))
		looking = false
		sam_remove_entity(goblin)
		goblin = nil

		-- the shield
		clearWild()
		sam_remove_monster_effect(ash, "PARALYZED")
		put(ash, 1)
		sam_monster_unequip(ash, "shield")      -- it falls on the floor and Ash soon picks it up again: ask at once
		check("no shield, nothing to raise", sam_monster_defend(ash, 100) == false)
		sam_monster_equip(ash, "weapon", "IRON_SWORD")
		check("Ash takes a shield", sam_monster_equip(ash, "shield", "STEEL_SHIELD") == true)
		return 25
	end,
	function()
		acBefore = sam_get_ac(ash)
		check("a negative time is refused", sam_monster_defend(ash, -1) == false)
		check("Ash raises it, with no enemy near", sam_monster_defend(ash, 100) == true)
		return 25
	end,
	function()
		check("a raised shield protects more", sam_get_ac(ash) > acBefore, acBefore .. " to " .. sam_get_ac(ash))
		return 100
	end,
	function()
		check("it comes down by itself", sam_get_ac(ash) == acBefore, sam_get_ac(ash))
		check("up again", sam_monster_defend(ash, 500) == true)
		return 25
	end,
	function()
		check("it is up", sam_get_ac(ash) > acBefore, sam_get_ac(ash))
		check("0 lowers it", sam_monster_defend(ash, 0) == true)
		return 5
	end,
	function()
		check("it is down", sam_get_ac(ash) == acBefore, sam_get_ac(ash))
		put(ash, 1)
		local x, y = at(2)
		newGoblin(x, y, true)
		sam_monster_defend(ash, 200)
		sam_set_monster_target_uid(ash, goblin, false, true)
		swings = 0
		return 150
	end,
	function()
		check("Ash holds the shield up in a fight", sam_get_ac(ash) > acBefore, sam_get_ac(ash))
		check("and does not swing meanwhile", swings == 0, swings)
		sam_monster_defend(ash, 0)
		return 250
	end,
	function()
		check("then Ash fights on", swings > 0, swings)
		sam_log(string.format("MONSTERMOVES RESULT: %d passed, %d FAILED", pass, fail))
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
		swings = swings + 1
	end
end

function on_tick(e)
	if looking and sam_monster_has_effect(goblin, "ASLEEP") then   -- one new goblin in eight sleeps
		sam_log("looking: the goblin was asleep, woken")
		sam_remove_monster_effect(goblin, "ASLEEP")
	end
	if looking then setSight() end
	if looking and sam_get_monster_target_uid(goblin) == ash then sawAsh = true end
	if looking and ticksLeft % 25 == 0 then
		local gx, gy = sam_get_position(goblin)
		local ax, ay = sam_get_position(ash)
		sam_log(string.format("looking: goblin %s,%s Ash %s,%s light %s target %s", gx, gy, ax, ay, sam_get_light_at(ax, ay), sam_get_monster_target_uid(goblin)))
	end
	if looking and (sam_get_monster_target_uid(goblin) or 0) == 0 then   -- it would wander off and look elsewhere
		sam_set_position(goblin, lookAt(0))
		local x, y = lookAt(3)
		sam_monster_face(goblin, x, y)
	end
	if ticksLeft == nil then return end
	ticksLeft = ticksLeft - 1
	if ticksLeft <= 0 then
		ticksLeft = nil
		advance()
	end
end
