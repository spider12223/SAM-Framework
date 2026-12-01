-- Heal Event Test: world.on_monster_healed, unattended.
--
--   tools/run_mod_test.sh HealEventTest --class healer        ->  PASS, exit code 0
--
-- Ash is a party member of player 0 (a healer). We hurt Ash by 5 and cast the area healing spell,
-- which heals every friend nearby: Ash must be reported once, with the 5 HP that actually came
-- back and player 0 as the healer. Then we cast it again at full HP: nothing was restored, so
-- nothing may fire.
-- Not here: the thrown healing potion (source "potion"). No script call throws a potion, so it is
-- checked by hand: throw a healing potion at a damaged ally and read the event in the log.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ash, player
local heals = {}          -- every world.on_monster_healed event seen
local phase, ticksLeft = nil, nil

local function healsOf(uid)
	local n = 0
	for _, h in ipairs(heals) do if h.uid == uid then n = n + 1 end end
	return n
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
		heals = {}
		check("Ash is hurt", sam_get_hp(ash) < sam_get_max_hp(ash), sam_get_hp(ash) .. "/" .. sam_get_max_hp(ash))
		sam_cast_spell_at(0, ash, "spell_healing")
		return 5
	end,
	function()
		local h = heals[1] or {}
		check("a healing spell on a member fires the event once", healsOf(ash) == 1, #heals .. " events, " .. healsOf(ash) .. " for Ash")
		check("amount is the 5 HP restored", h.amount == 5, h.amount)
		check("healer_uid is player 0", h.healer_uid == player, tostring(h.healer_uid) .. " vs " .. tostring(player))
		check("source is spell", h.source == "spell", h.source)
		check("a player healed is not reported", #heals == healsOf(ash), #heals .. " events")
		check("Ash is back at full HP", sam_get_hp(ash) == sam_get_max_hp(ash), sam_get_hp(ash))
		heals = {}
		sam_cast_spell_at(0, ash, "spell_healing")
		return 25
	end,
	function()
		check("a heal at full HP restores 0 and fires nothing", #heals == 0, #heals .. " events")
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
