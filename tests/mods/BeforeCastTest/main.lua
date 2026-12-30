-- BeforeCastTest: player.on_before_spell_cast can refuse a cast before it starts (3.15.0).
--
--   bash tools/run_mod_test.sh BeforeCastTest --class wizard --probe select:beforecasttest:hop
--
-- 1. Refused. The probe puts Test Hop (10 mana, "none") in player 1's hands, the script presses Cast
--    Spell and the handler returns false. The event fired for that spell, player.on_spell_cast never
--    fired, and no mana is gone: had the cast started, single-player's casting animation would have
--    taken it.
-- 2. Allowed, the control. The same press with the handler letting it go: the event fires again, the
--    cast completes (player.on_spell_cast once) and its 10 mana is taken. Without this the first part
--    could pass on a press that never casts anything.
-- A wizard, so the cast is not a beginner's (no extra mana, no fizzle).

local HOP = "beforecasttest:hop"
local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local allow = false
local before = {}   -- what player.on_before_spell_cast reported for player 0, in order
local casts = {}    -- what player.on_spell_cast reported for player 0, in order
local me, mpBefore

local function finish()
	sam_log(string.format("BEFORECAST RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function afterAllowed()
	check("the event fired again for the allowed press", #before == 2 and before[2] == HOP, table.concat(before, ","))
	check("the allowed cast reached player.on_spell_cast once", #casts == 1 and casts[1] == HOP, table.concat(casts, ","))
	local spent = mpBefore - (sam_get_mp(me) or mpBefore)
	check("and its 10 mana was taken (two points of regeneration allowed)", spent >= 8 and spent <= 10, spent)
	finish()
end

local function afterRefused()
	check("player.on_before_spell_cast fired for the press, naming the spell", #before == 1 and before[1] == HOP, table.concat(before, ","))
	check("the refused cast never reached player.on_spell_cast", #casts == 0, table.concat(casts, ","))
	local mpNow = sam_get_mp(me) or -1
	check("the refused cast took no mana", mpNow >= mpBefore, mpBefore .. " -> " .. mpNow)
	allow = true
	mpBefore = mpNow
	check("Cast Spell is pressed again", sam_press_input(0, "Cast Spell", 3) == true)
	sam_set_timer("beforecast_allowed", 200, afterAllowed)
end

local function start()
	me = sam_get_player_uid(0)
	mpBefore = me and sam_get_mp(me) or 0
	check("the player can afford two casts", mpBefore >= 20, mpBefore)
	check("Cast Spell is pressed", sam_press_input(0, "Cast Spell", 3) == true)
	sam_set_timer("beforecast_refused", 200, afterRefused)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then sam_set_timer("beforecast_start", 75, start) end
	if e.name == "player.on_before_spell_cast" and e.player == 0 then
		before[#before + 1] = e.spell_name
		if e.spell_name == HOP and not allow then return false end
	end
	if e.name == "player.on_spell_cast" and e.player == 0 then casts[#casts + 1] = e.spell_name end
end
