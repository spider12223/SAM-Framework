-- Form Online Test: the host turns the JOINER into creatures and gives them a body of the mod's own.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 FormOnlineTest -- --probe forms
--   tests/mods/FormOnlineTest/check_log.sh <the joiner's log>   what the joiner's own machine drew
-- The joiner's script answers "ask" with what its machine says; the probe lines say what it draws.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local answer, asked, changes, floors = nil, 0, {}, 0
-- Ask the joiner's machine until it says this, or the stage's time is up.
local function told(want)
	return function()
		if answer == want then return true end
		if asked <= 0 then asked = 50; sam_send_packet(J, "ask", "") end
		asked = asked - 1
	end
end

local steps = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		check("the joiner becomes a troll", sam_transform(J, "troll") == true and sam_get_form(J) == "troll", sam_get_form(J))
	end },
	{ function()
		check("the joiner's game knows it", answer == "troll", answer)
		check("the joiner gets a body", sam_set_player_body(J, "formonlinetest:beast", { hands = "formonlinetest:paw" }) == true)
		check("a goblin instead of the troll", sam_transform(J, "goblin") == true)
	end, told("troll") },
	{ function()
		check("the joiner's game knows that too", answer == "goblin", answer)
		check("back again", sam_end_transform(J) == true and sam_get_form(J) == nil, sam_get_form(J))
	end, told("goblin") },
	{ function()
		check("and that", answer == "nil", answer)
		check("the host saw every change", table.concat(changes, ", ") == "1 troll from , 1 goblin from troll, 1  from goblin", table.concat(changes, ", "))
		floors = 0
		sam_travel_to_level(2)
	end, told("nil") },
	{ function() sam_log("NEW FLOOR"); check("the body off", sam_set_player_body(J, nil) == true) end, function() return floors > 0 end, 250 },
	{ function() sam_send_packet(J, "over", "") end, nil, 250 },
	{ function() sam_test_done(pass, fail) end, nil, 50 },
}

-- A step: what it does, what it waits for first (30 seconds at most), how many ticks it waits after that.
local at, waited, rest = 0, 0, nil
function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then sam_send_packet(0, "answer", tostring(sam_get_form(J)))
		elseif e.tag == "over" and not sam_is_host() then sam_test_done(1, 0)   -- the verdict is the host's
		elseif sam_is_host() and e.tag == "answer" then answer = tostring(e.payload) end
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and at == 0 then at, rest = 1, 100
	elseif e.name == "game.on_level_entered" and e.player == J then floors = floors + 1
	elseif e.name == "player.on_form_changed" then changes[#changes + 1] = e.player .. " " .. e.form .. " from " .. e.previous end
end

function on_tick()
	local s = steps[at]
	if not s then return end
	if not rest then
		waited = waited + 1
		if s[2] and not s[2]() and waited < 1500 then return end
		rest = s[3] or 25
	end
	rest = rest - 1
	if rest > 0 then return end
	at, waited, rest = at + 1, 0, nil
	s[1]()
end
