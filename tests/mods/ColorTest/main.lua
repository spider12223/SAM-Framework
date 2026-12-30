-- Color Test: sam_set_entity_color / sam_clear_entity_color / sam_get_entity_color, "game:" pictures
-- and sam_hud_follower_image, unattended.
--
--   tools/run_mod_test.sh ColorTest        ->  PASS, exit code 0
--
-- Ash is a party member of player 0; Cedar is a goblin with a lot of HP, set alight so its flames
-- take a colour. No call reads what the screen shows, so the checks are about what S.A.M keeps
-- and refuses. What it LOOKS like (model, limbs, flames, a second machine) is checked by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local BLUE, GOLD, GREEN = 0x3366FFFF, 0xE8B84AFF, 0x40D060FF
local ash, cedar, player
local phase, ticksLeft = nil, nil

local function spawnNear(name)
	local px, py = sam_get_position(player)
	for _, d in ipairs({ { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 }, { 2, 2 }, { -2, -2 } }) do
		local uid = sam_spawn_monster(px + d[1], py + d[2], name)
		if uid then return uid end
	end
end

local function finish()
	sam_log(string.format("COLOR RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local steps = {
	function()
		player = sam_get_player_uid(0)
		ash = sam_party_spawn(0, { name = "Ash" })
		cedar = spawnNear("goblin")
		check("Ash and Cedar spawn", ash ~= nil and cedar ~= nil, tostring(ash) .. " " .. tostring(cedar))
		if cedar then sam_set_monster_stat(cedar, "MAXHP", 9999); sam_set_monster_stat(cedar, "HP", 9999) end
		check("no colour to begin with", sam_get_entity_color(ash) == nil, sam_get_entity_color(ash))
		check("a tint is set", sam_set_entity_color(ash, BLUE) == true)
		check("it reads back", sam_get_entity_color(ash) == BLUE, sam_get_entity_color(ash))
		return 10
	end,
	function()
		check("setting it again replaces it", sam_set_entity_color(ash, GOLD, { mode = "fill" }) == true and sam_get_entity_color(ash) == GOLD, sam_get_entity_color(ash))
		check("a half-strength colour", sam_set_entity_color(ash, 0xE8B84A80) == true and sam_get_entity_color(ash) == 0xE8B84A80, sam_get_entity_color(ash))
		check("Cedar burns", sam_set_on_fire(cedar) == true)
		check("fire only", sam_set_entity_color(cedar, GREEN, { model = false, fire = true }) == true and sam_get_entity_color(cedar) == GREEN, sam_get_entity_color(cedar))
		return 50
	end,
	function()
		check("the colour stays while it burns", sam_get_entity_color(cedar) == GREEN, sam_get_entity_color(cedar))
		check("clear on Ash", sam_clear_entity_color(ash) == true and sam_get_entity_color(ash) == nil, sam_get_entity_color(ash))
		check("clear on an entity with no colour is fine", sam_clear_entity_color(ash) == true)
		check("refused: a uid that names nothing", sam_set_entity_color(99999999, BLUE) == false)
		check("refused: clear on a uid that names nothing", sam_clear_entity_color(99999999) == false)
		check("nothing to read on a uid that names nothing", sam_get_entity_color(99999999) == nil)
		check("refused: an unknown mode", sam_set_entity_color(ash, BLUE, { mode = "glow" }) == false)
		check("refused: model and fire both off", sam_set_entity_color(ash, BLUE, { model = false, fire = false }) == false)
		check("refused: options that are not a table", sam_set_entity_color(ash, BLUE, "blue") == false)
		check("refused: fire that is not true or false", sam_set_entity_color(ash, BLUE, { fire = "yes" }) == false)
		check("a refusal leaves no colour", sam_get_entity_color(ash) == nil, sam_get_entity_color(ash))
		sam_set_on_fire(cedar, false)
		check("Cedar is removed", sam_remove_entity(cedar) == true)
		-- Barony's own pictures, and a picture riding on Ash's ally bar (where it sits is a hand check)
		check("a game: picture shows", sam_hud_image("g", 10, 10, 16, 16, "game:images/ui/HUD/allies/HUD_Ally_Arrow_00.png") == true)
		check("refused: a game: picture that is not there", sam_hud_image("g2", 10, 10, 16, 16, "game:images/nope.png") == false)
		check("refused: a game: path that leaves the game folder", sam_hud_image("g3", 10, 10, 16, 16, "game:../x.png") == false)
		check("a picture on Ash's ally bar", sam_hud_follower_image("tier", ash, -30, 6, 24, 24, "game:images/ui/HUD/allies/HUD_Ally_Arrow_00.png", 0xE8B84AFF) == true)
		check("refused: a bar picture for uid 0", sam_hud_follower_image("t0", 0, 0, 0, 8, 8, "game:images/ui/HUD/allies/HUD_Ally_Arrow_00.png") == false)
		return 10
	end,
	function()
		check("a removed entity's colour is gone", sam_get_entity_color(cedar) == nil, sam_get_entity_color(cedar))
		check("the bar picture clears", sam_hud_clear("tier") == true)
		check("a colour to leave behind", sam_set_entity_color(ash, BLUE) == true)
		phase = "travel"
		check("off to the next floor", sam_travel_to_level(sam_get_floor() + 1) == true)
		return nil   -- game.on_level_entered goes on
	end,
	function()
		-- fails before the fix only on a host with another player in the game
		check("a colour set as the floor begins stays", sam_get_entity_color(player) == GREEN, sam_get_entity_color(player))
		check("Ash starts the floor without its old colour", ash ~= nil and sam_get_entity_color(ash) == nil, tostring(ash))
		sam_clear_entity_color(player)
		finish()
		return nil
	end,
}

local step = 0
local function advance()
	step = step + 1
	-- A script error ends the run as a failure instead of leaving it to the watchdog.
	local ok, r = pcall(steps[step])
	if ok then ticksLeft = r return end
	check("step " .. step .. " ran", false, r)
	step = #steps
	finish()
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and phase == nil then
		phase, ticksLeft = "run", 50
	elseif e.name == "game.on_level_entered" and e.player == 0 and phase == "travel" then
		phase, ticksLeft = "run", 50
		player = sam_get_player_uid(0)
		ash = (sam_party_list()[1] or {}).uid
		sam_set_entity_color(player, GREEN)
	end
end

local ticksRun = 0
function on_tick()
	ticksRun = ticksRun + 1
	if ticksRun > 3000 and step < #steps then
		check("the test finished in time", false, "stuck at step " .. step)
		step = #steps
		finish()
		return
	end
	if ticksLeft == nil then return end
	ticksLeft = ticksLeft - 1
	if ticksLeft <= 0 then
		ticksLeft = nil
		advance()
	end
end
