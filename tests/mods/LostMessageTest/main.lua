-- Lost Message Test: one message to the JOINER is lost for good (every retry too). S.A.M must fetch it: nothing may be missing on their screen.
--   SAMLP_EAT=EATME (one in the middle) or TAILME (the last one, with nothing after it) tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 LostMessageTest -- --probe hands
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local screen, echoes = "", ""
local function shows(id, text) return screen:find(id .. "|" .. text .. "|", 1, true) ~= nil end

local stages = {
	{ function() check("two players are in the game", sam_player_count() == 2, sam_player_count()) end, 150 },
	{ function()
		sam_ui_open("shop", 100, 60, 400, 300, "Shop", true, J)
		sam_ui_label("shop", "first", 10, 40, 200, "one", nil, J)
		-- too long for one packet, and it is the LAST piece that gets lost
		sam_ui_label("shop", "long", 10, 200, 200, string.rep("x", 460) .. "EATME", nil, J)
		sam_ui_label("shop", "second", 10, 70, 200, "two", nil, J)
		sam_ui_label("shop", "third", 10, 100, 200, "three", nil, J)
		for _, word in ipairs({ "one", "EATME", "three" }) do sam_send_packet(J, "note", word) end   -- lost on the way there, and its echo on the way back
	end, 100 },
	{ function() sam_ui_label("shop", "first", 10, 40, 200, "one again", nil, J); sam_ui_label("shop", "fourth", 10, 130, 200, "four", nil, J) end, 100 },
	{ function() sam_ui_label("shop", "fifth", 10, 160, 200, "fiveTAILME", nil, J) end, 600 },   -- the last word for 12 seconds; the channel gives up after five
	{ function() sam_send_packet(J, "report", "") end, 150 },
	{ function()
		check("the long one came whole", shows("long", string.rep("x", 460) .. "came"), #screen)
		check("the panel is complete on the joiner's screen", shows("second", "two") and shows("third", "three") and shows("fourth", "four") and shows("fifth", "fivecame"), screen)
		check("and says what was said last", shows("first", "one again"), screen)
		check("a mod's own messages all arrive, both ways and in order", echoes == "one EATME three ", echoes)
		check("the host knows that it is open", sam_ui_is_open("shop", J) == true, sam_ui_is_open("shop", J))
		sam_log(string.format("LOST MESSAGE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end, 1 },
}

local stage, wait = 0, nil
function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then
			if e.tag == "screen" then screen = screen .. e.payload end
			if e.tag == "echo" then echoes = echoes .. e.payload .. " " end
		elseif e.tag == "note" then sam_send_packet(0, "echo", e.payload)
		elseif e.tag == "report" then sam_log("HANDS look")
		elseif e.tag == "look" then
			local words = e.payload:gsub("EATME", "came"):gsub("TAILME", "came")   -- or this machine's answer would be eaten too
			for i = 1, #words, 400 do sam_send_packet(0, "screen", words:sub(i, i + 399)) end
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 60 end
end

function on_tick()
	local st = stages[stage]
	if not wait or not st then return end
	wait = wait - 1
	if wait > 0 then return end
	stage, wait = stage + 1, st[2]
	st[1]()
end
