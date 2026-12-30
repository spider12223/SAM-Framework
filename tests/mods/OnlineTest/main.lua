-- Online Allies Test: the companion tools in a real two-player game, unattended.
--
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57165 OnlineTest -- --probe screen --modifiers shift,none
--
-- The host runs the test; the companions belong to the JOINER (player 1), the case singleplayer tests cannot see.
-- Nothing here is judged by what the host asked for. Two witnesses sit on the joiner's own machine:
--   * its copy of this script, asked with sam_send_packet ("ask" -> "answer"): colours, its own backpack;
--   * -samtestprobe=screen, which reports what is on its screen ("screen", see sam_test.hpp) and clicks the first
--     item button with the right button, then the left one, then presses Escape.
-- Each thing is looked for before it is set and after it is cleared as well, so a check cannot pass on its own.

local J = 1                                   -- the joiner
sam_claim_use("own_follower", "shift")        -- top level: every machine records it

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local screen, ever = {}, {}                   -- the joiner's screen now; everything it ever showed
local answer = {}
local events = {}                             -- name -> list of events about the joiner
local transfers = {}                          -- ticket -> done / failed event
local POT = sam_item_id("POTION_HEALING")
local WHITE = "game:images/system/white.png"
local ash, birch, extra, potion, ticket
local base = {}

-- A stage runs once the joiner has everything the one before it said. The last thing said is a new colour for the host's own
-- body (S.A.M's messages arrive in order), and the joiner is asked every second until it names that colour. A lost
-- message takes S.A.M five seconds, so it may take a while, but never 15.
local askWhat = nil
local turn = 0
local PATIENCE = 750
local aiming = nil                            -- ticks left to get the human lit up on the joiner's screen
local newest = {}                             -- per thing on the joiner's screen: the number of its latest report
local function ask(...)
	answer = {}
	askWhat = table.concat({ ... }, ",")
end
local function mark()
	turn = turn + 1
	answer.times = 0
	sam_set_entity_color(sam_get_player_uid(0), turn * 256 + 255)
end
local function caughtUp() return answer.times and answer.times > 1 end   -- twice, a second apart: its screen reports come by themselves
local function pockets(uid, type)
	local n, first = 0, nil
	for _, it in ipairs((sam_monster_get_inventory(uid) or { pockets = {} }).pockets) do
		if it.type == type then n = n + it.count; first = first or it end
	end
	return n, first
end
local function mirror(type)
	for _, it in ipairs(sam_get_inventory(J) or {}) do if it.type == type then return it end end
end
local function tag(uid) return screen["tag:" .. tostring(uid)] end
local function last(name) local l = events[name] or {}; return l[#l], #l end

local function setup()
	check("two players are in the game", sam_player_count() == 2, sam_player_count())
	local c = ever["card2"] or "nothing"
	check("the joiner saw the lobby card: title, row and both note lines", c:find("Rowan|Ready|A friendly wizard|Knows two spells", 1, true) ~= nil, c)
	check("and the character above it", c:find("|race %d+ class %d+") ~= nil, c)
	ash = sam_party_spawn(J, { name = "Ash", race = "human", class = "warrior", sex = "male", appearance = 3 })
	birch = sam_party_spawn(J, { name = "Birch", race = "human", class = "healer", sex = "female" })
	check("two companions follow the joiner", ash and birch and sam_get_follower_leader(ash) == J and sam_get_follower_leader(birch) == J,
		tostring(ash) .. " " .. tostring(birch))
	check("a potion stack goes to the joiner", sam_grant_item(J, "POTION_HEALING", 0, 4, 3) == true)
end

local function before()
	local early
	for k in pairs(ever) do if not k:find("^card") and not k:find("^ally:") and k ~= "hands" and k ~= "map" and k ~= "slot" then early = k end end   -- those are always reported
	check("before: no nametag, bubble, picture or menu on the joiner's screen", early == nil, early)
	ask(ash, birch)
end

local function set()
	check("before: the joiner sees no colour on Ash", answer.c1 == "nil", answer.c1)
	base.potions = tonumber(answer.potions)
	check("the joiner holds the potions", base.potions and base.potions >= 3, answer.potions)
	check("a colour is set", sam_set_entity_color(ash, 0x3060FFFF, { mode = "fill" }) == true)
	check("a nametag is set", sam_set_monster_nametag(ash, { color = 0xFF8040FF, glow = true, height = 1.5 }) == true)
	check("and one on Birch, to clear later", sam_set_monster_nametag(birch, { color = 0x40FF40FF }) == true)
	check("a line for the joiner", sam_show_speech_bubble(J, ash, "My pack is full") == true)
	check("a line for the host only", sam_show_speech_bubble(0, birch, "Only for the host") == true)
	check("a picture on Ash's bar", sam_hud_follower_image("ring", ash, -20, 2, 16, 16, WHITE, 0xFF0000FF, J) == true)
	ask(ash, birch)
end

local function shown()
	check("the joiner sees Ash's colour", tonumber(answer.c1) == 0x3060FFFF, answer.c1)
	check("and none on Birch", answer.c2 == "nil", answer.c2)
	check("the joiner sees Ash's nametag: name, colour, glow, height", tag(ash) == "Ash|FF8040FF|1|1.5", tag(ash))
	check("and Birch's", tag(birch) == "Birch|40FF40FF|0|0.0", tag(birch))
	check("the joiner sees Ash's line", (ever["bubble:" .. ash] or ""):find("My pack is full", 1, true) ~= nil, ever["bubble:" .. ash])
	check("but not the host's", ever["bubble:" .. birch] == nil, ever["bubble:" .. birch])
	local hud
	for k in pairs(screen) do if k:find("^hud:.*white%.png") then hud = k end end
	check("the picture rides on Ash's bar on the joiner's screen", hud ~= nil, hud)
	base.hud = hud
	-- changes
	check("Ash is renamed", sam_set_monster_name(ash, "Ashen") == true)
	check("the colour is cleared", sam_clear_entity_color(ash) == true)
	check("Birch's nametag is cleared", sam_clear_monster_nametag(birch) == true)
	sam_hud_clear("ring", J)
	ask(ash, birch)
end

local function changed()
	check("the joiner's nametag follows the new name", tag(ash) == "Ashen|FF8040FF|1|1.5", tag(ash))
	check("the joiner's colour is gone", answer.c1 == "nil", answer.c1)
	check("Birch's nametag is gone", tag(birch) == nil and ever["tag:" .. birch] ~= nil, tag(birch))
	check("the picture is gone", base.hud and screen[base.hud] == nil, base.hud)
	-- the joiner's own potions to Ash
	base.ash, base.birch = pockets(ash, POT), pockets(birch, POT)
	local mine = mirror(POT)
	local r = mine and sam_give_item_to_ally(J, ash, mine.uid, 2) or {}
	ticket = r.ticket
	check("two of the joiner's potions are offered to Ash", r.ok == true, r.reason)
end

local function given()
	local t = transfers[ticket or -1] or {}
	check("the transfer is done", t.done == true, t.reason or "no answer")
	check("Ash has two more", pockets(ash, POT) == base.ash + 2, pockets(ash, POT))
	local _, it = pockets(ash, POT)
	local r = sam_move_ally_item(ash, birch, it and it.uid or 0, 1) or {}
	check("one moves on to Birch", r.ok == true and pockets(ash, POT) == base.ash + 1 and pockets(birch, POT) == base.birch + 1, r.reason)
	r = sam_monster_lock_slot(ash, "weapon", true) or {}
	check("Ash's weapon is locked", r.ok == true and ((sam_monster_get_inventory(ash) or {}).worn.weapon or {}).locked == true, r.reason)
	sam_set_monster_stat(birch, "HP", 1)
	local _, drink = pockets(birch, POT)
	r = sam_monster_use_item(birch, drink and drink.uid or 0) or {}
	check("Birch drinks it and is healed", r.ok == true and sam_get_monster_stat(birch, "HP") > 1, tostring(r.reason) .. " " .. tostring(sam_get_monster_stat(birch, "HP")))
	ask(ash, birch)
end

local function takeBack()
	check("the joiner's own backpack has two fewer", tonumber(answer.potions) == base.potions - 2, answer.potions)
	local _, it = pockets(ash, POT)
	local r = sam_take_item_from_ally(J, ash, it and it.uid or 0, 1) or {}
	ticket = r.ticket
	check("the joiner takes one back", r.ok == true, r.reason)
end

local function took()
	check("that transfer is done too", (transfers[ticket or -1] or {}).done == true, (transfers[ticket or -1] or {}).reason)
	check("Ash has one fewer", pockets(ash, POT) == base.ash, pockets(ash, POT))
	ask(ash, birch)
end

local function openPanel()
	check("and the joiner's own backpack has it", tonumber(answer.potions) == base.potions - 1, answer.potions)
	check("no click or cancel yet", not events["ui.on_click"] and not events["ui.on_right_click"] and not events["ui.on_cancel"])
	local weapon = (sam_monster_get_inventory(ash) or {}).worn.weapon
	sam_ui_open("trade", 100, 100, 300, 120, "Trade", true, J)
	sam_ui_item_button("trade", "it0", 20, 40, 48, 48, weapon and weapon.uid or 0, J)   -- the joiner does not hold it
	sam_ui_item_button("trade", "it1", 90, 40, 48, 48, { type = sam_item_id("QUIVER_SILVER"), appearance = 0, identified = true, beatitude = 0, status = 4, count = 7 }, J)
	sam_ui_item_button_style("trade", "it0", 0x3B6EA5FF, WHITE, J)
end

local function clicked()
	local a, b = ever["item:trade/it0"] or "nothing", ever["item:trade/it1"] or "nothing"
	check("the joiner sees the ally's weapon, outlined, with a corner picture", a:find("^[^|]+%.png|") ~= nil and a:find("|3B6EA5FF|", 1, true) ~= nil and a:find("white.png$") ~= nil, a)
	check("and another item with its count, unstyled", b:find("^[^|]+%.png|7|") ~= nil and b:match("^[^|]+") ~= a:match("^[^|]+") and b:find("white.png", 1, true) == nil, b)
	local e, n = last("ui.on_right_click")
	check("the joiner's right click reached the host once", n == 1 and e.panel == "trade" and e.widget == "it0", n .. " " .. tostring(e and e.widget))
	e, n = last("ui.on_click")
	check("and the left click", n == 1 and e.panel == "trade" and e.widget == "it0", n .. " " .. tostring(e and e.widget))
	e, n = last("ui.on_cancel")
	check("and Escape", n == 1 and e.panel == "trade", n .. " " .. tostring(e and e.panel))
	check("the panel waits for the mod to close it", sam_ui_is_open("trade", J) == true and screen["item:trade/it0"] ~= nil)
	sam_ui_close("trade", J)
	-- a creature right in front of the joiner, for the claimed use
	local px, py = sam_get_position(sam_get_player_uid(J))
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		extra = sam_spawn_monster(px + d[1], py + d[2], "human")
		if extra then break end
	end
	check("a human stands beside the joiner and follows them", extra ~= nil and sam_make_follower(J, extra) == true, extra)
	ask(extra or 0)
end

-- Use works on what is lit up on the joiner's screen, and the human walks about: aim until it is lit, as a person would.
local function use() aiming = 250 end
local function aim()
	aiming = aiming - 1
	local lit = screen["aim"] == tostring(extra)
	if not lit and aiming > 0 then
		if aiming % 10 == 0 then
			local px, py = sam_get_position(sam_get_player_uid(J))
			local x, y = sam_get_position(extra)
			if x then sam_set_facing(J, math.atan(y - py, x - px)) end
		end
		return
	end
	sam_log("the joiner aims at the human: " .. tostring(lit) .. " (" .. tostring(screen["aim"]) .. ")")
	aiming = nil
	sam_press_input(J, "Use")
end

-- The joiner's list of followers has it, with what the host says of it: without that no companion menu opens there.
local function knows(uid) return (screen["ally:" .. tostring(uid)] or ""):match("^" .. J .. "|human|(.+)|" .. tostring(sam_get_max_hp(uid or 0)) .. "$") end

local function shiftUse()
	check("the joiner's game knows its new companion", knows(extra) ~= nil, screen["ally:" .. tostring(extra)])
	sam_log("the joiner's game has the human: " .. tostring(answer.here1))
	check("the panel is gone from the joiner's screen", screen["item:trade/it0"] == nil, screen["item:trade/it0"])
	check("no companion menu yet", ever["menu"] == nil)
	use()
end

local function plainUse()
	local e, n = last("player.on_use_entity")
	check("the joiner's Shift + Use reached the host once", n == 1 and e.uid == extra and e.shift == 1 and e.target == "own_follower", n .. " " .. tostring(e and e.uid))
	check("and opened no companion menu", ever["menu"] == nil, ever["menu"])
	use()
end

local function afterUse()
	local _, n = last("player.on_use_entity")
	check("a plain Use fires nothing", n == 1, n)
	check("and opens Barony's own companion menu", ever["menu"] == "open", ever["menu"])
	sam_kill_monster(extra)
	base.old = ash
	check("everyone takes the stairs", sam_travel_to_level(1) == true)
end

local TAG = "Ashen|FF8040FF|1|1.5"
local function arrive()
	ash = nil
	for _, m in ipairs(sam_party_list() or {}) do if m.name == "Ashen" then ash = m.uid end end
	check("Ash came along", ash ~= nil and sam_get_follower_leader(ash) == J, ash)
end

local function nextFloor()
	check("the joiner still has Ash as a follower, and knows it", knows(ash) == "Ashen", screen["ally:" .. tostring(ash)])
	check("and the joiner still sees the nametag, on the new creature", tag(ash) == TAG, tag(ash))
	check("not on the old one", ash == base.old or tag(base.old) == nil, tag(base.old))
	check("the weapon is still locked", ((sam_monster_get_inventory(ash or 0) or { worn = {} }).worn.weapon or {}).locked == true)
	if ash then sam_kill_monster(ash) end
end

local function finish()
	local twice
	for k in pairs(ever) do if k:find("^double:") then twice = k end end
	check("no creature was on the joiner's screen twice", twice == nil, twice)
	check("a dead companion's nametag leaves the joiner's screen", ash ~= nil and tag(ash) == nil, tag(ash))
	sam_log(string.format("ONLINE RESULT: %d passed, %d FAILED", pass, fail))
	sam_send_packet(J, "over", "")
end

local function seen(name, n) return function() return #(events[name] or {}) >= n end end
local function settled() local t = transfers[ticket or -1]; return t and t.done ~= nil end
-- { stage, ticks to wait after it, what the next stage waits for besides (it runs without it too, when patience is out) }
local stages = { { function() end, 1, function() return ever["card2"] ~= nil end }, { setup, 100 }, { before, 60 }, { set, 60 }, { shown, 60 }, { changed, 60, settled }, { given, 60 }, { takeBack, 60, settled },
	{ took, 60 }, { openPanel, 175, seen("ui.on_cancel", 1) }, { clicked, 60, function() return knows(extra) ~= nil end }, { shiftUse, 60, seen("player.on_use_entity", 1) },
	{ plainUse, 60, function() return ever["menu"] == "open" end }, { afterUse, nil },
	{ arrive, 1, function() return tag(ash) == TAG and knows(ash) ~= nil end }, { nextFloor, 100, function() return tag(ash) == nil end },
	{ finish, 50 }, { function() sam_test_done(pass, fail) end } }
local stage, wait = 0, nil

function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "ask" and not sam_is_host() then
			local host, rest = tostring(e.payload):match("^(%d+):(.*)$")
			local out, i = { "turn=" .. tostring(sam_get_entity_color(tonumber(host))) }, 0
			for uid in rest:gmatch("%d+") do
				i = i + 1
				out[#out + 1] = "c" .. i .. "=" .. tostring(sam_get_entity_color(tonumber(uid)))
				out[#out + 1] = "here" .. i .. "=" .. tostring(sam_get_position(tonumber(uid)) ~= nil)   -- does its game have the creature?
			end
			local n = 0
			for _, it in ipairs(sam_get_inventory(sam_local_player()) or {}) do if it.type == POT then n = n + it.count end end
			out[#out + 1] = "potions=" .. n
			sam_send_packet(0, "answer", table.concat(out, ";"))
		elseif e.tag == "over" and not sam_is_host() then
			sam_test_done(1, 0)   -- the verdict is the host's
		elseif sam_is_host() and e.from == J and e.tag == "answer" then
			for k, v in tostring(e.payload):gmatch("([^;=]+)=([^;]*)") do answer[k] = v end
			answer.times = tonumber(answer.turn) == turn * 256 + 255 and (answer.times or 0) + 1 or 0
		elseif sam_is_host() and e.from == J and e.tag == "screen" then
			local n, k, v = tostring(e.payload):match("^(%d+):([^=]+)=(.*)$")
			sam_log("joiner's screen: " .. tostring(e.payload))
			if k and tonumber(n) < (newest[k] or 0) then return end   -- an older report, late
			if k then newest[k] = tonumber(n) end
			if v == "gone" then screen[k] = nil elseif k then screen[k] = v; ever[k] = v end
		end
	elseif not sam_is_host() then
		return
	elseif e.name == "lobby.on_lobby_opened" then
		sam_lobby_set_card(2, { title = "Rowan", rows = { { text = "Ready" } }, note = { "A friendly wizard", "Knows two spells" },
			preview = { race = "human", class = "wizard", sex = "male", appearance = 0 } })
	elseif e.name == "game.on_game_start" and stage == 0 then
		stage, wait = 1, 150
	elseif e.name == "game.on_level_entered" and stage > 1 and wait == nil then
		wait = 200
		sam_set_timer("onlinetest_ash", 90, function()
			for _, m in ipairs(sam_party_list() or {}) do if m.name == "Ashen" then ask(m.uid) end end
			mark()
		end)
	elseif e.name == "item.on_ally_transfer_done" then
		transfers[e.ticket] = { done = true }
	elseif e.name == "item.on_ally_transfer_failed" then
		transfers[e.ticket] = { done = false, reason = e.reason }
	elseif (e.name:find("^ui%.on_") or e.name == "player.on_use_entity") and e.player == J then
		events[e.name] = events[e.name] or {}
		table.insert(events[e.name], { panel = e.panel, widget = e.widget, uid = e.uid, shift = e.shift, target = e.target })
	end
end

function on_tick()
	if aiming then return aim() end
	if stage == 0 or wait == nil or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local ready = (stages[stage - 1] or {})[3]
	if wait > -PATIENCE and not ((not askWhat or caughtUp()) and (not ready or ready())) then
		if askWhat and wait % 50 == 0 then sam_send_packet(J, "ask", sam_get_player_uid(0) .. ":" .. askWhat) end
		return
	end
	if wait < -100 then sam_log("waited " .. -wait .. " ticks for the joiner") end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
	if stage < #stages then mark() end
end
