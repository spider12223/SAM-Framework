-- NoneSpellTest: a mod's spell with "projectile_type": "none" is cast like any other and sends no bolt (3.14.1).
--
--   bash tools/run_mod_test.sh NoneSpellTest --class wizard --probe select:nonespelltest:leap
--
-- 1. The real way. The probe puts Test Leap (10 mana, "none") in player 1's hands and the script presses
--    Cast Spell. The cast completes: player.on_spell_cast reports it, and its mana is taken (in singleplayer
--    the casting animation takes it a point at a time and castSpell the rest).
-- 2. No bolt. sam_cast_spell goes through the same castSpell and answers whether a bolt came out: the plain
--    missile spell (the control) sends one, Test Leap sends none. Before this change Test Leap sent one too.
-- A wizard, so the cast is not a beginner's (no extra mana, no fizzle).

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local casts = {}   -- what player.on_spell_cast reported for player 0, in order
local me, mpBefore

local function finish()
	sam_log(string.format("NONESPELL RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function noBolt()
	check("the control spell sends a bolt", sam_cast_spell(0, "nonespelltest:bolt") == true)
	check("a \"none\" spell sends none", sam_cast_spell(0, "nonespelltest:leap") == false)
	finish()
end

local function afterRealCast()
	check("player.on_spell_cast reported the cast", #casts == 1 and casts[1] == "nonespelltest:leap", table.concat(casts, ","))
	local spent = mpBefore - (sam_get_mp(me) or mpBefore)
	check("its 10 mana was taken (two points of regeneration allowed)", spent >= 8 and spent <= 10, spent)
	sam_set_timer("nonespell_nobolt", 25, noBolt)
end

local function realCast()
	me = sam_get_player_uid(0)
	mpBefore = me and sam_get_mp(me) or 0
	check("the player can afford it", mpBefore >= 10, mpBefore)
	check("Cast Spell is pressed", sam_press_input(0, "Cast Spell", 3) == true)
	sam_set_timer("nonespell_after", 200, afterRealCast)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then sam_set_timer("nonespell_start", 75, realCast) end
	if e.name == "player.on_spell_cast" and e.player == 0 then casts[#casts + 1] = e.spell_name end
end
