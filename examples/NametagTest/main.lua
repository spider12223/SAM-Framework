-- Nametag Test: sam_set_monster_nametag / sam_clear_monster_nametag, unattended.
--
--   tools/run_mod_test.sh NametagTest        ->  PASS, exit code 0
--
-- Ash and Birch are party members of player 0, so each starts with Barony's own nametag. A goblin
-- has none. No call reads a tag's text or style, so the checks count the tag sprites riding on a
-- creature (an "other" entity at its x, y, 6 above it, drawn as a sprite). What the tag LOOKS
-- like (colour, font, glow, range, walls, the setting, a second machine) is checked by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local FONT = "fonts/IBMPlexSerif-Regular.ttf#32#2"
local ash, birch, goblin, player
local birchTags = {}
local phase, ticksLeft = nil, nil

-- The nametag sprites over a creature: their uids.
local function tagsOver(uid)
	local x, y, z = sam_get_position_precise(uid)
	if not x then return {} end
	local out = {}
	for _, e in ipairs(sam_find_entities(math.floor(x / 16), math.floor(y / 16), 1, "other")) do
		local ex, ey, ez = sam_get_position_precise(e)
		if ex and math.abs(ex - x) < 3 and math.abs(ey - y) < 3 and math.abs(ez - (z - 6)) < 0.5
			and sam_get_entity_flag(e, "SPRITE") == true then
			out[#out + 1] = e
		end
	end
	return out
end

local function spawnNear(name)
	local px, py = sam_get_position(player)
	for _, d in ipairs({ { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 }, { 2, 2 }, { -2, -2 } }) do
		local uid = sam_spawn_monster(px + d[1], py + d[2], name)
		if uid then return uid end
	end
end

local function finish()
	sam_log(string.format("NAMETAG RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local steps = {
	function()
		player = sam_get_player_uid(0)
		ash = sam_party_spawn(0, { name = "Ash" })
		birch = sam_party_spawn(0, { name = "Birch", respawn = false })
		goblin = spawnNear("goblin")
		check("Ash, Birch and a goblin spawn", ash ~= nil and birch ~= nil and goblin ~= nil, tostring(ash) .. " " .. tostring(birch) .. " " .. tostring(goblin))
		sam_set_monster_stat(goblin, "MAXHP", 9999)   -- it must outlive the test beside two allies
		sam_set_monster_stat(goblin, "HP", 9999)
		return 25
	end,
	function()
		check("Ash starts with Barony's own tag", #tagsOver(ash) == 1, #tagsOver(ash))
		check("the goblin starts with none", #tagsOver(goblin) == 0, #tagsOver(goblin))
		check("a styled tag is set", sam_set_monster_nametag(ash, { color = 0xE8B84AFF, glow = true, range = 8, font = FONT }) == true)
		check("a goblin gets one too", sam_set_monster_nametag(goblin, { color = 0x80C0FFFF }) == true)
		return 10
	end,
	function()
		check("one tag only (Ash's own tag is restyled, not doubled)", #tagsOver(ash) == 1, #tagsOver(ash))
		check("a creature with no tag gets exactly one", #tagsOver(goblin) == 1, #tagsOver(goblin))
		check("setting it again keeps one tag", sam_set_monster_nametag(ash, { color = 0xE8B84AFF, glow = true }) == true and #tagsOver(ash) == 1, #tagsOver(ash))
		check("the rename goes through", sam_set_monster_name(ash, "Ash the Kind") == true)
		return 10
	end,
	function()
		-- The tag's TEXT cannot be read from a script: that it reads "Ash the Kind" is a hands-on check.
		check("a rename keeps the styled tag", #tagsOver(ash) == 1 and sam_get_monster_name(ash) == "Ash the Kind", sam_get_monster_name(ash))
		check("clear on Ash", sam_clear_monster_nametag(ash) == true)
		check("clear on the goblin", sam_clear_monster_nametag(goblin) == true)
		return 10
	end,
	function()
		check("clear puts the vanilla tag back: Ash keeps one", #tagsOver(ash) == 1, #tagsOver(ash))
		check("clear puts the vanilla tag back: the goblin has none again", #tagsOver(goblin) == 0, #tagsOver(goblin))
		check("refused: a uid that names nothing", sam_set_monster_nametag(99999999, {}) == false)
		check("refused: a player is not a monster", sam_set_monster_nametag(player, {}) == false)
		check("refused: range 0", sam_set_monster_nametag(ash, { range = 0 }) == false)
		check("refused: range 65", sam_set_monster_nametag(ash, { range = 65 }) == false)
		check("refused: a font that does not resolve", sam_set_monster_nametag(ash, { font = "fonts/nope.ttf" }) == false)
		check("a refusal leaves no style and no extra tag", #tagsOver(ash) == 1, #tagsOver(ash))
		check("Birch is styled", sam_set_monster_nametag(birch, { glow = true }) == true)
		birchTags = tagsOver(birch)
		check("Birch has one tag", #birchTags == 1, #birchTags)
		check("Birch dies", sam_kill_monster(birch) == true)
		return 50   -- 1 s
	end,
	function()
		local left = 0
		for _, t in ipairs(birchTags) do if sam_get_position_precise(t) then left = left + 1 end end
		check("clear on death: Birch's tag is gone", #birchTags == 1 and left == 0, left)
		check("a dead creature is refused", sam_set_monster_nametag(birch, {}) == false)
		check("Ash is styled before the stairs", sam_set_monster_nametag(ash, { color = 0xE8B84AFF, glow = true, font = FONT }) == true)
		phase = "travel"
		sam_travel_to_level(1)
		return nil
	end,
	function()
		-- Styles are not carried across floors: the mod sets them again for the creature's new uid.
		local here
		for _, m in ipairs(sam_party_list()) do if m.mod == "nametagtest" then here = m end end
		check("Ash crossed the floor", here ~= nil and here.name == "Ash the Kind", here and here.name)
		local newAsh = here and here.uid
		check("survives a floor: set again on the new floor", newAsh ~= nil and sam_set_monster_nametag(newAsh, { color = 0xE8B84AFF, glow = true, font = FONT }) == true)
		ash = newAsh
		return 10
	end,
	function()
		check("survives a floor: one styled tag over Ash", ash ~= nil and #tagsOver(ash) == 1, ash and #tagsOver(ash))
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
		phase, ticksLeft = "second", 50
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
