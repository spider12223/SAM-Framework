-- Heal Event Test: world.on_monster_healed, unattended.
--
--   tools/run_mod_test.sh HealEventTest --class healer        ->  PASS, exit code 0
--
-- Ash is a party member of player 0 (a healer). We hurt Ash by 5 and cast the area healing spell,
-- which heals every friend nearby: Ash must be reported once, with the 5 HP that actually came
-- back and player 0 as the healer. Then we cast it again at full HP: nothing was restored, so
-- nothing may fire.
-- Then Ash casts it on itself (sam_monster_cast_spell), which is its own heal path in the engine.
-- Not here: the thrown healing potion (source "potion"). No script call throws a potion, so it is
-- checked by hand: throw a healing potion at a damaged ally and read the event in the log.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, player
local heals = {}          -- every world.on_monster_healed event seen
local casts = {}          -- every player.on_spell_cast event seen
local phase, ticksLeft = nil, nil

local function healsOf(uid)
	local n = 0
	for _, h in ipairs(heals) do if h.uid == uid then n = n + 1 end end
	return n
end

local function healOf(uid)
	for _, h in ipairs(heals) do if h.uid == uid then return h end end
	return {}
end

local steps = {
	function()
		player = sam_get_player_uid(0)
		ash = sam_party_spawn(0, { name = "Ash", class = "warrior" })
		check("Ash spawns", ash ~= nil, ash)
		return 25
	end,
	function()
		check("Ash takes 5 damage", sam_deal_damage(ash, 5) == true)
		return 5
	end,
	function()
		heals, casts = {}, {}
		-- hurt player 0 too, so the area heal really has a player to restore and skip
		check("player 0 takes 5 damage", sam_deal_damage(player, 5) == true)
		check("Ash is hurt", sam_get_hp(ash) < sam_get_max_hp(ash), sam_get_hp(ash) .. "/" .. sam_get_max_hp(ash))
		sam_cast_spell_at(0, ash, "spell_healing")
		return 5
	end,
	function()
		local h = healOf(ash)
		check("the cast went out", #casts == 1, #casts)
		check("a healing spell on a member fires the event once", healsOf(ash) == 1, #heals .. " events, " .. healsOf(ash) .. " for Ash")
		check("amount is the 5 HP restored", h.amount == 5, h.amount)
		check("healer_uid is player 0", h.healer_uid == player, tostring(h.healer_uid) .. " vs " .. tostring(player))
		check("source is spell", h.source == "spell", h.source)
		check("the player was healed too", sam_get_hp(player) == sam_get_max_hp(player), sam_get_hp(player) .. "/" .. sam_get_max_hp(player))
		check("a player healed is not reported", healsOf(player) == 0 and #heals == healsOf(ash), #heals .. " events")
		check("Ash is back at full HP", sam_get_hp(ash) == sam_get_max_hp(ash), sam_get_hp(ash))
		heals, casts = {}, {}
		sam_cast_spell_at(0, ash, "spell_healing")
		return 25
	end,
	function()
		check("the second cast went out", #casts == 1, #casts)
		check("a heal at full HP restores 0 and fires nothing", #heals == 0, #heals .. " events")
		-- Ash heals itself
		check("Ash takes 5 damage again", sam_deal_damage(ash, 5) == true)
		heals = {}
		return 5
	end,
	function()
		sam_monster_cast_spell(ash, "spell_healing")   -- a self-heal makes no missile, so there is nothing to check in the return
		return 10
	end,
	function()
		local h = healOf(ash)
		check("a creature healing itself fires the event", healsOf(ash) == 1, #heals .. " events, " .. healsOf(ash) .. " for Ash")
		check("with the 5 HP restored", h.amount == 5, h.amount)
		check("and itself as the healer", h.healer_uid == ash, h.healer_uid)
		check("source is spell", h.source == "spell", h.source)
		sam_log(string.format("HEALEVENT RESULT: %d passed, %d FAILED", pass, fail))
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
	elseif e.name == "world.on_monster_healed" then
		heals[#heals + 1] = e
	elseif e.name == "player.on_spell_cast" then
		casts[#casts + 1] = e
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
