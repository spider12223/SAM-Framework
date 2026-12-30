-- Card Online Test: examples/CardChooser with two players. Each gets their own cards on their own screen, and the game
-- does not wait for them.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 CardOnlineTest,CardChooser --probe hands -- --probe hands
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
-- the joiner's hands: all of a stage's steps go in one packet, and its look says they are done
local steps, asked, seen, parts = {}, false, nil, {}
local function hands(...) for _, s in ipairs({ ... }) do steps[#steps + 1] = s end end
local function send()
	if #steps == 0 then return end
	if steps[#steps] ~= "look" then hands("look") end
	seen, parts, asked = nil, {}, true
	sam_send_packet(J, "hands", table.concat(steps, "\n"))
	steps = {}
end
local mine, answer = nil, {}
local function state() return "" end
local function cards_on(screen, p)
	local three, title = {}, ("\n" .. (screen or "")):match("\nword=~title~cards~table" .. p .. "|([^|\n]*)") or ("\n" .. (screen or "")):match("\nword=~title|([^|\n]*)")
	for name, text in ("\n" .. (screen or "")):gmatch("\nword=[^~\n]*~cards~table" .. p .. "([^|\n]*)|([^|\n]*)|") do
		local what, i = name:match("^~(%a+)(%d)")
		if what then
			three[tonumber(i)] = three[tonumber(i)] or {}
			if what == "name" then three[tonumber(i)].name = text elseif what == "level" then three[tonumber(i)].level = tonumber(text:match("> (%d+)")) or 1 end
		end
	end
	return three, title
end
local EACH = { Strength = { "STR", 2 }, Dexterity = { "DEX", 2 }, ["Bright Mind"] = { "INT", 2 } }
local own, clicks, base, before = {}, {}, {}, nil
local function uid(p) return sam_get_player_uid(p) end
local function bonus(stat) return sam_get_effective_stat(uid(J), stat) - sam_get_stat(J, stat) end
local function took(name) own[name] = (own[name] or 0) + 1 end
local function names(t) return #t == 3 and t[1].name .. ", " .. t[2].name .. ", " .. t[3].name or "" end

local stage, wait, stages = 0, nil, nil
local rounds, last_part = 0, nil
local function round()   -- the joiner levels up and takes a card with a controller; three times, then the floor changes
	rounds = rounds + 1
	stages, stage = {
		{ function() sam_grant_xp(J, 100 - sam_get_stat(J, "EXP")) end, 60 },
		{ function() hands("look") end, 30 },
		{ function()
			local t = cards_on(seen, J)
			check("round " .. rounds .. ": three cards that count on from the ones taken", #t == 3 and t[1].level == (own[t[1].name] or 0) + 1 and t[2].level == (own[t[2].name] or 0) + 1 and t[3].level == (own[t[3].name] or 0) + 1, names(t))
			local pick = 3
			for i, c in ipairs(t) do if EACH[c.name] then pick = i end end
			if t[pick] then took(t[pick].name) end
			for _ = 2, pick do hands("pad right") end
			hands("pad a")
		end, 60 },
		{ function()
			check("round " .. rounds .. ": taken with a controller", #clicks == 2 + rounds and clicks[#clicks].player == J and #cards_on(seen, J) == 0, #clicks)
			if rounds < 5 then round() else last_part() end
		end, 1 },
	}, 1
end

stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		for _, c in pairs(EACH) do base[c[1]] = bonus(c[1]) end
		sam_grant_xp(0, 100)
		sam_grant_xp(J, 100)
	end, 60 },
	{ function() hands("look"); sam_log("HANDS look") end, 60 },
	{ function()
		local t, title = cards_on(seen, J)
		check("the joiner's three cards, on the joiner's screen", #t == 3 and title == "Player 2: choose a card", names(t) .. " / " .. tostring(title))
		check("the host's on the host's", #cards_on(mine, 0) == 3 and #cards_on(mine, J) == 0 and #cards_on(seen, 0) == 0, names(cards_on(mine, 0)))
		check("the game goes on, and neither can be hurt", sam_get_game_speed() == 1 and sam_is_damage_immune(uid(0)) and sam_is_damage_immune(uid(J)), sam_get_game_speed())
		if t[2] then took(t[2].name) end
		hands("over button table1/take2", "left")
		sam_set_timer("host", 40, function() sam_log("HANDS look") end)
	end, 60 },
	{ function()
		check("the joiner's click takes the joiner's card", #clicks == 1 and clicks[1].player == J and clicks[1].widget == "take2", #clicks)
		check("and only the joiner's table is cleared", #cards_on(seen, J) == 0 and #cards_on(mine, 0) == 3)
		check("the joiner can be hurt again, the host not yet", not sam_is_damage_immune(uid(J)) and sam_is_damage_immune(uid(0)))
		sam_log("HANDS over button table0/take1"); sam_log("HANDS left"); sam_log("HANDS look")
		hands("pad on")
	end, 80 },
	{ function()
		check("the host's click", #clicks == 2 and clicks[2].player == 0 and #cards_on(mine, 0) == 0, #clicks)
		round()
	end, 1 },
}
function last_part()
	stages, stage = {
		{ function() for _, c in pairs(EACH) do sam_log("  " .. c[1] .. " " .. bonus(c[1]) - base[c[1]]) end; sam_grant_xp(J, 100 - sam_get_stat(J, "EXP")) end, 60 },
		{ function() hands("look") end, 30 },
		{ function() before = names(cards_on(seen, J)); sam_travel_to_level(1) end },
		{ function() hands("look") end, 30 },
		{ function()
			local t = cards_on(seen, J)
			check("the next floor: the same three cards wait for the joiner", before ~= "" and names(t) == before, names(t))
			took(t[1] and t[1].name or "none")
			hands("pad a")
		end, 60 },
		{ function()
			for name, c in pairs(EACH) do check(name .. " on the joiner", bonus(c[1]) - base[c[1]] == (own[name] or 0) * c[2], bonus(c[1]) - base[c[1]] .. " for " .. (own[name] or 0)) end
			sam_log(string.format("CARD ONLINE RESULT: %d passed, %d FAILED", pass, fail))
			sam_send_packet(J, "over", "")
		end, 50 },
		{ function() sam_test_done(pass, fail) end },
	}, 1
end

function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then
			if e.tag == "look" then mine = e.payload
			elseif e.tag == "part" then
				local i, n, text = e.payload:match("^(%d+)/(%d+) (.*)$")
				parts[tonumber(i)] = text
				if #parts == tonumber(n) then seen = table.concat(parts); parts = {} end
			elseif e.tag == "answer" then answer = {}; for k, v in e.payload:gmatch("([^;=]+)=([^;]*)") do answer[k] = v end end
		elseif e.tag == "hands" then for step in e.payload:gmatch("[^\n]+") do sam_log("HANDS " .. step) end
		elseif e.tag == "look" then
			local n = math.max(1, math.ceil(#e.payload / 200))
			for i = 1, n do sam_send_packet(0, "part", i .. "/" .. n .. " " .. e.payload:sub(i * 200 - 199, i * 200)) end
		elseif e.tag == "ask" then sam_send_packet(0, "answer", state())
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
		return
	elseif not sam_is_host() then return end
	if e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 100
	elseif e.name == "game.on_level_entered" and e.player == J and before then wait = 150
	elseif e.name == "ui.on_click" and e.mod == "cards" then clicks[#clicks + 1] = { player = e.player, widget = e.widget } end
end

function on_tick()
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if asked and seen then asked, wait = false, math.max(wait, 20) end
	if wait > (asked and -500 or 0) then return end   -- a lost packet comes late, ten seconds at most
	local s = stages[stage]
	stage, wait, asked = stage + 1, s[2], false
	s[1]()
	send()
end
