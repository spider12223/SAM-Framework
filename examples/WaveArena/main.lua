-- Wave Arena: pick an arena, survive the waves. Host only; everybody in the party fights together.
-- The lists up here are the whole design: change them, or add a line, and the rest follows.
local WAVES, REST, MERCHANT_EVERY, BOSS_EVERY = 40, 8, 5, 10     -- REST is in seconds
local ARENAS = {
	{ map = "arena_canyon", name = "Red Canyon", text = "Wide open, few rocks to hide behind." },
	{ map = "arena_temple", name = "Jade Temple", text = "Pillars to dodge around, and two pools." },
}
local MONSTERS = {   -- one line for every five waves
	{ "rat", "spider" }, { "goblin", "spider", "gnome" }, { "skeleton", "goblin", "scorpion" }, { "troll", "skeleton", "ghoul" },
	{ "insectoid", "goatman", "ghoul" }, { "automaton", "goatman", "scarab" }, { "incubus", "vampire", "automaton" }, { "crystalgolem", "cockatrice", "vampire" },
}
local BOSSES = {     -- what each phase adds is in `phase` below
	{ kind = "troll", name = "Old Boulderback", helper = "rat" }, { kind = "goatman", name = "Karrak the Horned", helper = "goatman" },
	{ kind = "crystalgolem", name = "The Jade Colossus", helper = "scarab" }, { kind = "minotaur", name = "The Arena's Heart", helper = "ghoul" },
}
local SETS = {       -- wear two of a set for its first bonus, four for the second as well
	{ id = "iron", name = "Ironclad", items = { "IRON_HELM", "IRON_BREASTPIECE", "IRON_BOOTS", "IRON_SHIELD" },
		{ need = 2, stat = "AC", add = 3, text = "+3 armor" }, { need = 4, stat = "CON", add = 6, text = "+6 constitution" } },
	{ id = "hunter", name = "Hunter", items = { "LEATHER_HELM", "LEATHER_BREASTPIECE", "LEATHER_BOOTS", "GLOVES" },
		{ need = 2, stat = "SPEED", mult = 1.1, text = "Walk 10% faster" }, { need = 4, stat = "ATTACK", add = 5, text = "+5 attack" } },
}
local SLOTS = { "HELMET", "BREASTPLATE", "BOOTS", "GLOVES", "SHIELD", "CLOAK" }
local GOLD, GRAY = 0xF8D682FF, 0xCFC4B8FF

local arena, wave, alive, boss, phase, merchant, wait = nil, 0, {}, nil, 1, nil, nil

local function everyone(what) for p = 0, 3 do if sam_get_player_uid(p) then what(p, sam_get_player_uid(p)) end end end
local function say(text, sub)
	sam_hud_text("title", 640 - (sam_ui_text_size(text) or 0) // 2, 96, text, GOLD, -1)
	sam_hud_text("sub", 640 - (sam_ui_text_size(sub or "") or 0) // 2, 118, sub or "", GRAY, -1)
end

-- ---- armor sets ------------------------------------------------------------------------------------------------------

local counted = {}                   -- [player .. set] = pieces worn when we last looked
local function count_sets(p)
	local worn = {}
	for _, slot in ipairs(SLOTS) do worn[sam_get_equipped_item(p, slot) or ""] = true end
	for _, set in ipairs(SETS) do
		local n = 0
		for _, item in ipairs(set.items) do if worn[item] then n = n + 1 end end
		for i, bonus in ipairs(counted[p .. set.id] ~= n and set or {}) do
			if n >= bonus.need then sam_add_stat_modifier(p, bonus.stat, set.id .. i, bonus.add or 0, bonus.mult or 1)
			else sam_remove_stat_modifier(p, set.id .. i) end
		end
		counted[p .. set.id] = n
	end
end

local function describe_sets()       -- so the item's own box tells the player
	for _, set in ipairs(SETS) do
		local rows = { { text = set.name .. " set", color = GOLD } }
		for _, bonus in ipairs(set) do rows[#rows + 1] = { text = bonus.need .. " worn: " .. bonus.text, color = GRAY } end
		for _, item in ipairs(set.items) do sam_customize_item(item, { rows = rows }) end
	end
end

-- ---- waves -----------------------------------------------------------------------------------------------------------

local function put(kind, near)       -- a free tile, not right on top of anybody
	local l = sam_get_level_info()
	for try = 1, 60 do
		local x, y, ok = sam_random("arena", 1, l.width - 2), sam_random("arena", 1, l.height - 2), true
		everyone(function(_, uid)
			local px, py = sam_get_position(uid)
			local far = math.abs(px - x) + math.abs(py - y)
			if near and far > near or not near and far < (try < 40 and 7 or 3) then ok = false end
		end)
		if ok and sam_is_spawnable(x, y) then
			local uid = sam_spawn_monster(x, y, kind)
			if uid then return uid end
		end
	end
end

local function fighter(kind)
	local uid = put(kind)
	if not uid then return end
	for stat, by in pairs({ MAXHP = 0.05, STR = 0.03 }) do
		sam_set_monster_stat(uid, stat, math.floor(sam_get_monster_stat(uid, stat) * (1 + by * wave)))
	end
	sam_set_monster_stat(uid, "HP", sam_get_monster_stat(uid, "MAXHP"))
	sam_set_monster_allegiance(uid, "hostile")      -- some kinds like some races, and a friend would never end the wave
	alive[uid] = true
	return uid
end

local function next_wave()
	wave, wait, alive, boss, phase = wave + 1, nil, {}, nil, 1
	sam_world_save("wave", wave)
	if merchant then sam_remove_entity(merchant); merchant = nil end
	local kinds = MONSTERS[math.min(#MONSTERS, (wave - 1) // 5 + 1)]
	if wave % BOSS_EVERY == 0 then
		local b = BOSSES[(wave // BOSS_EVERY - 1) % #BOSSES + 1]
		local uid = fighter(b.kind)
		if uid then
			boss = { uid = uid, name = b.name, helper = b.helper }
			sam_set_monster_name(uid, b.name)
			sam_set_scale(uid, 1.4)
			sam_set_monster_stat(uid, "MAXHP", sam_get_monster_stat(uid, "MAXHP") * (1 + sam_player_count()))
			sam_set_monster_stat(uid, "HP", sam_get_monster_stat(uid, "MAXHP"))
		end
	else
		for _ = 1, math.min(14, 3 + wave // 3 + sam_player_count()) do fighter(kinds[sam_random("arena", 1, #kinds)]) end
	end
	say("Wave " .. wave .. " of " .. WAVES, boss and boss.name or "")
	if boss then sam_play_sound(204) end
end

local function rest()
	wait = REST * (merchant and 4 or 1)
	everyone(function(p, uid)
		sam_grant_gold(p, 20 + wave * 5)
		sam_heal(uid, sam_get_max_hp(uid) // 5)
	end)
end

local function won()
	arena = nil
	sam_world_save("wave", WAVES)
	say("You survived all " .. WAVES .. " waves!", "Take the portal to go on into the dungeon.")
	local x, y = sam_get_position(sam_get_player_uid(0))
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		if sam_is_spawnable(math.floor(x) + d[1], math.floor(y) + d[2]) then
			return sam_spawn_exit(math.floor(x) + d[1], math.floor(y) + d[2], { floor = 1, look = "gold_portal", label = "Into the dungeon" })
		end
	end
end

local function cleared()
	sam_hud_clear("boss", -1); sam_hud_clear("bossback", -1)
	if wave >= WAVES then return won() end
	if wave % MERCHANT_EVERY == 0 then
		merchant = put("shopkeeper", 8)
		if merchant then
			local stock = { "POTION_HEALING", "POTION_HEALING", "FOOD_MEAT", "FOOD_BREAD" }
			for _, set in ipairs(SETS) do for _, item in ipairs(set.items) do stock[#stock + 1] = item end end
			sam_set_timer("stock", 5, function()
				if not merchant then return end
				sam_remove_monster_effect(merchant, "ASLEEP")      -- the game lets some creatures spawn asleep
				sam_set_shop_stock(merchant, stock)
			end)
		end
	end
	rest()
end

local function boss_turn()
	local hp, max = sam_get_monster_stat(boss.uid, "HP"), sam_get_monster_stat(boss.uid, "MAXHP")
	sam_hud_bar("boss", 440, 142, 400, 12, max > 0 and hp / max or 0, phase == 3 and 0xE8B030FF or 0xC83028FF, -1)
	local now = hp * 3 > max * 2 and 1 or hp * 3 > max and 2 or 3
	if now > phase then
		phase = now
		say(boss.name, phase == 2 and "It lowers its head..." or "It is furious!")
		everyone(function(p) sam_camera_shake(p, 14) end)
		for _ = 1, phase do fighter(boss.helper) end
		if phase == 3 then sam_set_monster_stat(boss.uid, "STR", sam_get_monster_stat(boss.uid, "STR") * 5 // 4) end
	end
	boss.turn = (boss.turn or 0) + 1
	if phase > 1 and boss.turn % (phase == 2 and 8 or 5) == 0 then sam_monster_charge(boss.uid, 40) end
end

local ticks = 0
function on_tick()
	ticks = ticks + 1
	if ticks % 25 ~= 0 then return end        -- twice a second is plenty
	everyone(count_sets)
	if not arena then return end
	if wait then
		wait = wait - 0.5
		if wait <= 0 then return next_wave() end
		return say(merchant and "A merchant has come" or wave == 0 and "Get ready" or "Wave " .. wave .. " is over", "Next wave in " .. math.ceil(wait))
	end
	local left = 0
	for uid in pairs(alive) do
		if (sam_get_hp(uid) or 0) < 1 then alive[uid] = nil
		else
			left = left + 1
			if ticks % 100 == 0 and (sam_get_monster_target(uid) or -1) < 0 then      -- it lost you, or it sleeps: send it your way
				local best, near
				everyone(function(_, p) local d = sam_get_distance(uid, p); if d and (not near or d < near) then best, near = p, d end end)
				sam_remove_monster_effect(uid, "ASLEEP")
				if best then sam_set_monster_target_uid(uid, best) end
			end
		end
	end
	if boss and alive[boss.uid] then boss_turn() end
	if left == 0 then cleared() end
end

-- ---- choosing, arriving ----------------------------------------------------------------------------------------------

local function choose()
	sam_ui_open("arenas", 330, 170, 620, 330, "Where will you fight?", true, 0)
	for i, a in ipairs(ARENAS) do
		local x, art = 24 + (i - 1) * 294, "tiles/" .. a.map:sub(7)
		for n = 0, 3 do
			sam_ui_image("arenas", "wall" .. i .. n, x + n * 69, 48, 69, 69, art .. "_wall.png", nil, 0)
			sam_ui_image("arenas", "floor" .. i .. n, x + n * 69, 117, 69, 40, art .. "_floor.png", nil, 0)
		end
		sam_ui_label("arenas", "text" .. i, x, 166, 280, a.text, GRAY, 0)
		sam_ui_button("arenas", a.map, x, 196, 276, 40, a.name, 0)
	end
	sam_ui_button("arenas", "dungeon", 172, 266, 276, 40, "The dungeon, as always", 0)
end

local function arrived()
	local map = sam_get_level_info().map
	arena, alive, boss, merchant = nil, {}, nil, nil
	for _, a in ipairs(ARENAS) do if a.map == map then arena = a end end
	if arena then
		wave, wait = math.max(0, (sam_world_load("wave") or 1) - 1), REST      -- a saved run starts its wave again
		sam_set_map_flag("no_digging")
	else
		for _, id in ipairs({ "title", "sub", "boss" }) do sam_hud_clear(id, -1) end
	end
end

function on_event(e)
	if e.name == "game.on_game_start" then
		for _, set in ipairs(SETS) do counted[e.player .. set.id] = nil end      -- a new character has no bonuses yet
		if e.player ~= 0 then return end
		describe_sets()
		arrived()
		if not arena and not sam_world_load("chosen") then sam_set_timer("choose", 50, choose) end
	elseif e.name == "game.on_level_entered" and e.player == 0 then arrived()
	elseif e.name == "ui.on_click" and e.mod == "wavearena" and e.panel == "arenas" then
		sam_ui_close("arenas", 0)
		sam_world_save("chosen", true)
		if e.widget ~= "dungeon" then sam_travel_to_map(e.widget) end
	end
end
