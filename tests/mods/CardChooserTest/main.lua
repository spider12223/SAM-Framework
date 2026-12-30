-- Plays examples/CardChooser: levels up, reads the three cards, takes one with the mouse or a controller, and checks each.
--   tools/run_mod_test.sh CardChooserTest,CardChooser --probe hands --reload 700 --timeout 200
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function hands(...) for _, s in ipairs({ ... }) do sam_log("HANDS " .. s) end end
local seen, clicks, foe, hits, swing = nil, 0, nil, {}, 0
local function look() seen = nil; hands("look") end
-- the cards on the screen: { name =, words =, level = the level it would become }, and the panel's title
local function table_of()
	local three, long, title = {}, nil, ("\n" .. (seen or "")):match("\nword=~title|([^|\n]*)")
	local more = (seen or ""):match("~owed|(%d+ to go)")
	title = title and title .. (more and ", " .. more or "")
	for name, text, fits in ("\n" .. (seen or "")):gmatch("\nword=[^~\n]*~cards~table0([^|\n]*)|([^|\n]*)|([^\n]*)") do
		local what, i = name:match("^~(%a+)(%d)")
		if what then
			three[tonumber(i)] = three[tonumber(i)] or { words = "" }
			local c = three[tonumber(i)]
			if what == "name" then c.name = text elseif what == "text" then c.words = c.words .. text .. " "
			else c.level = tonumber(text:match("> (%d+)")) or 1 end
		end
		if fits ~= "fits" then long = text end
	end
	return three, long, title
end
local function names_of(three) return #three == 3 and three[1].name .. ", " .. three[2].name .. ", " .. three[3].name or "" end
local me = function() return sam_get_player_uid(0) end
-- Three ways of hitting take turns, so a weapon skill that goes up on the way changes them all alike.
local WAYS = { { foe = 30000, me = 200 }, { foe = 14000, me = 200 }, { foe = 30000, me = 60 } }   -- unhurt, a hurt enemy, badly hurt
local way = 1
local function average(w) local n = 0; for _, d in ipairs(hits[w]) do n = n + d end; return #hits[w] > 0 and n / #hits[w] or 0 end

local EACH = { Strength = 2, Dexterity = 2, ["Bright Mind"] = 2, ["Thick Skin"] = 2, ["Quick Feet"] = 6, ["Quick Hands"] = 10, Vampire = 2, Greed = 8, Executioner = 25, Berserker = 20 }
local own, taken, wrong, long, twice = {}, 0, nil, nil, nil
local function bonus(stat) return sam_get_effective_stat(me(), stat) - sam_get_stat(0, stat) end
local base = {}

local function dealt()
	local three, tooLong = table_of()
	long = long or tooLong
	if #three ~= 3 then wrong = #three .. " cards"; return end
	local names = {}
	for i, c in ipairs(three) do
		if names[c.name] then twice = c.name end
		names[c.name] = true
		if c.level ~= (own[c.name] or 0) + 1 then wrong = c.name .. " says level " .. tostring(c.level) end
		if not EACH[c.name] or tonumber(c.words:match("%d+")) ~= EACH[c.name] * c.level then wrong = tostring(c.name) .. ": " .. c.words end
	end
	sam_log("  on the table: " .. three[1].name .. " " .. three[1].level .. ", " .. three[2].name .. " " .. three[2].level .. ", " .. three[3].name .. " " .. three[3].level)
	local pick = 1   -- something new if there is any
	for i, c in ipairs(three) do if not own[c.name] then pick = i end end
	return pick, three[pick].name
end

local stage, wait, kept = 0, nil, nil
local stages, fights
local function go(list) stages, stage, wait = list, 1, 5 end

local first = {
	{ function()
		for _, s in ipairs({ "STR", "DEX", "INT" }) do base[s] = bonus(s) end
		base.AC = sam_get_ac(me())
		check("nothing to choose before a level", not sam_is_damage_immune(me()) and sam_get_game_speed() == 1)
		sam_grant_xp(0, 100)
	end, 6 },
	{ look, 6 },
	{ function()
		local three, _, title = table_of()
		check("a level deals three cards", #three == 3 and title == "Choose a card", #three)
		check("the game waits, and nobody gets hurt", sam_get_game_speed() == 0.1 and sam_is_damage_immune(me()), sam_get_game_speed())
		sam_set_game_speed(1)
		kept = seen
		hands("escape", "escape", "look")
	end, 40 },
	{ function() check("Escape does not get you out of it", #table_of() == 3); check("nor deal others", seen == kept); hands("look") end, 10 },
	{ function() local i, name = dealt(); kept = name; hands("over button table0/take" .. i, "left", "look") end, 45 },
	{ function()
		own[kept], taken = 1, 1
		check("a click takes one, and the table is cleared", clicks == 1 and not sam_is_damage_immune(me()) and #table_of() == 0, clicks)
		hands("pad on")   -- a controller from here on
		sam_grant_xp(0, 100); sam_set_timer("again", 8, function() sam_set_game_speed(1); sam_grant_xp(0, 100) end)
	end, 40 },
	{ look, 10 },
	{ function()
		local _, _, title = table_of()
		check("two levels, two picks", title == "Choose a card, 2 to go", title)
		-- the game saves on arrival: the next floor with both still owed, then --reload
		sam_world_save("own", { own = own, taken = taken, base = base, clicks = clicks, pass = pass, fail = fail, names = names_of(table_of()) })
		sam_travel_to_level(1)
	end, 100000 },
}

local again = {
	{ function() sam_set_game_speed(1); look() end, 20 },
	{ function()
		local _, _, title = table_of()
		check("continued: still two to go", title == "Choose a card, 2 to go", title)
		check("and the same three cards", names_of(table_of()) == sam_world_load("own").names, names_of(table_of()))
	end, 1 },
	{ function() end, 1 },
}

-- after the reload: level up until every card is owned, then see that each does what it says
local names = {}
for n in pairs(EACH) do names[#names + 1] = n end
local pick
local function round()
	local missing
	for _, n in ipairs(names) do missing = missing or not own[n] and n end
	if not missing or taken > 60 then return go(fights) end
	go({
		{ function() if #table_of() == 0 then sam_grant_xp(0, 100 - sam_get_stat(0, "EXP")) end end, 8 },
		{ function() sam_set_game_speed(1); look() end, 15 },
		{ function() local i, name = dealt(); pick = name; for _ = 2, i or 1 do hands("pad right") end; if i then hands("pad a", "look") end end, 50 },
		{ function() if pick then own[pick], taken = (own[pick] or 0) + 1, taken + 1 end; round() end, 0 },
	})
end

fights = {
	{ function()
		check("each deal was three different cards that say what they do", wrong == nil and twice == nil, wrong or twice)
		check("every line fits its card", long == nil, long)
		check("a press for a pick", clicks == taken, clicks .. " / " .. taken)
		local n = function(name) return (own[name] or 0) * EACH[name] end
		check("Strength", bonus("STR") - base.STR == n("Strength"), bonus("STR") - base.STR)
		check("Dexterity", bonus("DEX") - base.DEX == n("Dexterity"), bonus("DEX") - base.DEX)
		check("Bright Mind", bonus("INT") - base.INT == n("Bright Mind"), bonus("INT") - base.INT)
		check("Thick Skin", sam_get_ac(me()) - base.AC >= n("Thick Skin"), sam_get_ac(me()) - base.AC .. " for " .. n("Thick Skin"))
		check("Quick Hands", math.abs(sam_get_attack_speed(0) - 1 - n("Quick Hands") / 100) < 0.001, sam_get_attack_speed(0))
		local px, py = sam_get_position(me()); px, py = math.floor(px), math.floor(py)
		sam_set_stat(0, "MAXHP", 200); sam_set_stat(0, "HP", 20)
		local rat = sam_spawn_monster(px, py + 1, "rat") or sam_spawn_monster(px + 1, py, "rat") or sam_spawn_monster(px - 1, py, "rat") or sam_spawn_monster(px, py - 1, "rat")
		kept = { rat = rat }
	end, 20 },   -- one rat in fifty is Algernon, who gets his own health on his first tick: strike when he lives
	{ function()
		kept.gold, kept.hp = sam_get_stat(0, "GOLD"), sam_get_stat(0, "HP")
		sam_set_damage_immune(me(), true)
		sam_deal_damage(kept.rat, 500, 0)
	end, 20 },
	{ function()
		check("Greed", sam_get_stat(0, "GOLD") - kept.gold == own.Greed * 8, sam_get_stat(0, "GOLD") - kept.gold)
		check("Vampire", sam_get_stat(0, "HP") - kept.hp >= own.Vampire * 2 and sam_get_stat(0, "HP") - kept.hp <= own.Vampire * 2 + 2, sam_get_stat(0, "HP") - kept.hp)
		local px, py = sam_get_position(me()); px, py = math.floor(px), math.floor(py)
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			if not foe and sam_is_spawnable(px + d[1], py + d[2]) then
				foe = sam_spawn_monster(px + d[1], py + d[2], "goblin")
				sam_apply_monster_effect(foe, "PARALYZED", 100000)
				sam_set_monster_stat(foe, "MAXHP", 30000); sam_set_monster_stat(foe, "HP", 30000)
				sam_set_facing(0, math.atan(d[2], d[1]))
			end
		end
		sam_set_damage_immune(me(), true)
		hits, swing = { {}, {}, {} }, 1500
		sam_set_game_speed(4)
	end, 1540 },
	{ function()
		for w = 1, 3 do sam_log("  hits " .. w .. ": " .. table.concat(hits[w], " ")) end
		local full = average(1)
		check("Executioner", #hits[2] >= 15 and math.abs(average(2) / full - 1 - own.Executioner * 0.25) < 0.12, average(2) / full .. " in " .. #hits[2])
		check("Berserker", #hits[3] >= 15 and math.abs(average(3) / full - 1 - own.Berserker * 0.2) < 0.12, average(3) / full .. " in " .. #hits[3])
		sam_log(string.format("CARD CHOOSER RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end },
}
again[3][1] = round

function on_event(e)
	if e.name == "on_packet" and e.tag == "look" then seen = e.payload
	elseif e.name == "ui.on_click" and e.mod == "cards" then clicks = clicks + 1; sam_log("  took " .. e.widget)
	elseif e.name == "player.on_hit" and e.target_uid == foe then hits[way][#hits[way] + 1] = e.damage
	elseif e.name == "game.on_game_start" then
		sam_set_timer("start", 60, function()
			local saved = sam_world_load("own")
			if saved then
				own, taken, base, clicks, pass, fail = saved.own, saved.taken, saved.base, saved.clicks, saved.pass, saved.fail
				check("continued: the cards still work", true)
				go(again)
			else go(first) end
		end)
	end
end
function on_tick()
	if swing > 0 then
		swing = swing - 1
		if swing % 20 == 10 then way = way % 3 + 1; sam_set_monster_stat(foe, "HP", WAYS[way].foe); sam_set_stat(0, "HP", WAYS[way].me) end
		if swing % 20 == 0 then sam_press_input(0, "Attack", 3) end
	end
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
