-- Kit Test: what a set of unusual classes needs from S.A.M (the gaps a modder listed for "MO: Classes").
--   tools/run_mod_test.sh KitTest,KitTestJS --class kittest:shadow --probe kit --keep-log <log>; tests/KitTest/check_log.sh <log>
--   tools/run_mod_test.sh KitTest,KitTestJS --continue            a renamed item in the save
--   tools/run_mod_test.sh KitTest,KitTestJS --class kittest:archer        bows
-- The probe answers what a script cannot see: the off hand, the coat, a shopkeeper's eye, the item's menu, the drawing.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function finish()
	sam_log(string.format("KIT RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end
local function has(name)
	for _, it in ipairs(sam_get_inventory(0)) do if it.name == name or it.name == "kittest:" .. name then return it end end
end
local early
local me, px, py, mx, my, foe
local swings, shots, killers, picked, js, hits = 0, 0, {}, nil, nil, 0
local veto = false

local function spot()   -- a free tile beside the player
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		if sam_is_spawnable(px + d[1], py + d[2]) then return px + d[1], py + d[2] end
	end
end
local function dummy(hp)
	local uid = sam_spawn_monster(mx, my, "goblin")
	sam_apply_monster_effect(uid, "PARALYZED", 100000)
	sam_set_monster_stat(uid, "MAXHP", hp)
	sam_set_monster_stat(uid, "HP", hp)
	return uid
end
local function hp(uid) return sam_get_monster_stat(uid, "HP") end
local function exp() return sam_get_stat(0, "EXP") + 100 * sam_get_stat(0, "LVL") end

-- Presses Attack over and over for `ticks`, then hands the count on.
local press = nil
local function attackFor(ticks, speed, done) press = { left = ticks, done = done, from = nil }; sam_set_attack_speed(0, speed) end

local stage, wait = 0, 100
local stages = {}
local slow, plain, fast = 0, 0, 0
local xp0, dead

local function stand()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)
	px, py = math.floor(px), math.floor(py)
	mx, my = spot()
	sam_set_damage_immune(me, true)
	check("a free tile", mx ~= nil)
end
local function common()
	stand()
	check("what game.on_game_start set holds", early == "true true true" and sam_get_worn_weight(0) == 0.9 and sam_get_body_scale(me) == 1.2, early)
	sam_set_worn_weight(0, 1); sam_set_body_scale(me, 1)
	check("attack speed starts at 1", sam_get_attack_speed(0) == 1)
	check("numbers out of range are refused", sam_set_attack_speed(0, 9) == false and sam_set_attack_speed(0, 0) == false and sam_set_worn_weight(0, -1) == false and sam_set_attack_speed(7, 2) == false)
end

local shadow = {
	{ function()
		common()
		check("the class brought its race", sam_get_race(0) == "kittest:golem", sam_get_race(0))
		check("two fangs, one in hand", sam_get_equipped_item_id(0, "weapon") == sam_item_id("kittest:fang"))
		check("the coat cannot come off", sam_can_unequip(0, has("coat").uid) == false and sam_can_unequip(0, has("fang").uid) == true)

		-- for the probe, three seconds in
		check("worn weight", sam_set_worn_weight(0, 0) == true and sam_get_worn_weight(0) == 0)
		check("body size", sam_set_body_scale(me, 1.5) == true and sam_get_body_scale(me) == 1.5)
		check("a bad size and a bad uid are refused", sam_set_body_scale(me, 9) == false and sam_set_body_scale(987654, 2) == false and sam_get_body_scale(me) == 1.5)
		check("a menu entry", sam_set_item_action("GEM_ROCK", "Consume") == true)
		check("one for an item that does not exist is refused", sam_set_item_action("GEM_ROCKY", "Consume") == false)
		sam_set_attack_speed(0, 2)
		-- the game tries the eight tiles around the one it is given, so this wants rock all around; check_log.sh reads the reason
		local rx, ry
		for x = 3, 40 do for y = 3, 40 do
			local free = rx ~= nil
			for dx = -1, 1 do for dy = -1, 1 do free = free or sam_is_spawnable(x + dx, y + dy) end end
			if not free then rx, ry = x, y end
		end end
		check("no servant inside solid rock", rx and sam_spawn_monster(rx, ry, "kittest:servant") == nil, rx)
		foe = sam_spawn_monster(mx, my, "kittest:servant")
		sam_apply_monster_effect(foe, "PARALYZED", 100000)

		check("a font of the game", sam_hud_text("a", 20, 20, "hello") and sam_hud_font("a", "fonts/pixelmix.ttf#16#2") == true)
		check("no such font", sam_hud_font("a", "fonts/nope.ttf#16#2") == false)
		-- a panel drawn with a font that did not load took the whole game down
		sam_ui_open("fonts", 10, 10, 200, 80, "Fonts"); sam_ui_label("fonts", "l", 4, 4, 100, "hello")
		check("a panel's font", sam_ui_font("fonts", "l", "fonts/pixelmix.ttf#16#2") == true and sam_ui_font("fonts", "", "") == true)
		check("no such font in a panel", sam_ui_font("fonts", "l", "fonts/nope.ttf") == false and sam_ui_font("fonts", "", "fonts/pixelmix.ttf#x") == false)
		check("text size", sam_ui_text_size("hello") ~= nil and sam_ui_text_size("hello", "fonts/nope.ttf") == nil)

		-- one sword, renamed
		sam_grant_item(0, "IRON_SWORD"); sam_grant_item(0, "IRON_SWORD")
		local one, two
		for _, it in ipairs(sam_get_inventory(0)) do if it.name == "iron_sword" then one, two = two or it, it end end
		check("two swords", one and one.uid ~= two.uid)
		local w = sam_get_item_weight(one.uid)
		check("a sword is customized", sam_customize_item(one.uid, { name = "Dawnbringer", tooltip = { "+5 light", "Made by Kit" }, weight = 0.5, unbreakable = true }) == true)
		check("its name", sam_get_item_name(one.uid) == "Dawnbringer", sam_get_item_name(one.uid))
		check("its weight", w > 1 and math.abs(sam_get_item_weight(one.uid) - w / 2) <= 0.5, w .. " -> " .. sam_get_item_weight(one.uid))
		check("the other sword is itself", sam_get_item_name(two.uid) ~= "Dawnbringer" and sam_get_item_weight(two.uid) == w, sam_get_item_name(two.uid))
		check("bad options are refused and change nothing", sam_customize_item(one.uid, { nam = "x" }) == false and sam_customize_item(one.uid, { weight = -1 }) == false
			and sam_customize_item(one.uid, { name = 5 }) == false and sam_customize_item(one.uid, "x") == false and sam_get_item_name(one.uid) == "Dawnbringer")
		check("it keeps other data beside it", sam_set_item_data(one.uid, "kills", 3) and sam_get_item_name(one.uid) == "Dawnbringer" and sam_get_item_data(one.uid, "kills") == 3)
		sam_customize_item(two.uid, { name = "Dusk" })
		check("nil gives a sword back", sam_customize_item(two.uid, nil) == true and sam_get_item_name(two.uid) ~= "Dusk")
	end, 100 },
	{ function()   -- the probe has run
		check("the menu entry reached the script", picked and picked.player == 0 and picked.item_name == "gem_rock" and picked.action == "Consume" and sam_get_item(picked.item_uid) ~= nil, picked and picked.item_name)
		local function part(name) local l = sam_get_limb(foe, name); return l and l.model end
		check("a servant's own body parts", part("torso") == "kittest:torso" and part("right_leg") == "kittest:leg", part("torso"))
		check("its sword arm is the bent one", part("right_arm") == "kittest:arm_bent", part("right_arm"))
		check("a part it does not name and the sword are the game's", sam_get_limb(foe, "left_arm") ~= nil and part("left_arm") == nil and part("weapon") == nil, part("left_arm"))
		sam_set_model(foe, "kittest:head")
		check("a whole model still hides the limbs", sam_get_limb(foe, "torso") ~= nil and part("torso") == nil, part("torso"))
		sam_remove_entity(foe)
		check("nil takes the entry away", sam_set_item_action("GEM_ROCK", nil) == true)
		sam_set_worn_weight(0, 1)
		sam_travel_to_level(1)   -- which saves
	end, 150 },
	{ function()
		stand()
		local kept
		for _, it in ipairs(sam_get_inventory(0)) do kept = kept or sam_get_item_name(it.uid) == "Dawnbringer" end
		check("next floor: the sword keeps its name, the player not the size", sam_get_level_info().floor == 1 and kept and sam_get_body_scale(me) == 1)

		-- damage with and without a name on it
		foe = dummy(1000)
		hits = 0
		check("damage by nobody", sam_deal_damage(foe, 10) == true and hp(foe) == 990, hp(foe))
		check("damage by a player", sam_deal_damage(foe, 10, 0) == true and hp(foe) == 980, hp(foe))
		check("it is no hit of theirs (no loop)", hits == 0, hits)
		check("there is no player 3", sam_deal_damage(foe, 10, 3) == false and hp(foe) == 980)
		check("typed damage by a player", (sam_deal_damage_typed(foe, 10, "magic", 0) or 0) > 0 and hp(foe) < 980, hp(foe))
		sam_remove_entity(foe)
		foe = dummy(20)   -- one the player never touched: whoever hurt a creature last is its killer
		xp0 = exp()
		sam_deal_damage(foe, 5000)
	end, 10 },
	{ function()
		check("a kill by nobody gives nobody XP", exp() == xp0 and killers[foe] ~= me, tostring(killers[foe]))
		foe = dummy(20)
		sam_deal_damage(foe, 5000, 0)
	end, 10 },
	{ function()
		check("a kill by a player gives them XP and their name", exp() > xp0 and killers[foe] == me, xp0 .. " -> " .. exp() .. ", killer " .. tostring(killers[foe]))

		-- a creature that has not seen the player turns on them
		local x, y = sam_get_position(me)
		local doors = sam_find_entities(x, y, 200, "door")
		check("a door on this floor", #doors > 0, #doors)
		dead = doors[1]
		if dead then
			check("nobody's damage leaves a door alone, a player's breaks it", sam_deal_damage(dead, 5000, 0) == true)
		end

		-- a creature's own item
		foe = sam_spawn_monster(mx, my, "goblin")
		sam_apply_monster_effect(foe, "PARALYZED", 100000)
		sam_monster_equip(foe, "weapon", "IRON_AXE")
	end, 10 },
	{ function()
		check("the door is gone", dead and sam_get_position(dead) == nil)
		local w = (sam_monster_get_inventory(foe) or { worn = {} }).worn.weapon
		check("the goblin holds an axe", w ~= nil)
		if w then
			check("a creature's item can be blessed", sam_set_item_beatitude(w.uid, 3) == true and sam_get_item(w.uid).beatitude == 3)
			check("and renamed", sam_customize_item(w.uid, { name = "Gob's Axe" }) == true)
			local again = sam_monster_get_inventory(foe).worn.weapon   -- a renamed item may have a new uid? it must not
			check("under the same uid", again.uid == w.uid and sam_get_item_name(w.uid) == "Gob's Axe", sam_get_item_name(w.uid))
		end
		sam_fire_hook("kittest:please", { uid = has("fang").uid, foe = foe })
	end, 10 },
	{ function()
		check("JavaScript does the same", js and js.ok == "", js and js.ok)
		sam_remove_entity(foe)
		foe = dummy(30000)
		sam_set_facing(0, math.atan(my - py, mx - px))
		attackFor(400, 1, function(n) plain = n end)
	end, 400 },
	{ function() attackFor(400, 2, function(n) fast = n end) end, 400 },
	{ function() attackFor(400, 0.5, function(n) slow = n end) end, 400 },
	{ function()
		check("swings happen", plain >= 5, plain)
		check("twice the speed, more swings", fast > plain * 1.4, plain .. " -> " .. fast)
		check("half the speed, fewer", slow < plain * 0.75, plain .. " -> " .. slow)
		finish()
	end, 10 },
}

-- after --continue
local again = {
	{ function()
		local it
		for _, i in ipairs(sam_get_inventory(0)) do if sam_get_item_name(i.uid) == "Dawnbringer" then it = i end end
		check("the renamed sword is in the save", it ~= nil)
		check("with its other data", it and sam_get_item_data(it.uid, "kills") == 3)
		me = sam_get_player_uid(0)
		check("the numbers of the last run are gone, this run's hold", sam_get_attack_speed(0) == 1 and early == "true true true" and sam_get_worn_weight(0) == 0.9 and sam_get_body_scale(me) == 1.2, early)
		finish()
	end, 10 },
}

local arrows
local function quiver() for _, it in ipairs(sam_get_inventory(0)) do if it.name == "quiver_silver" then return it.count end end return 0 end
local archer = {
	{ function()
		common()
		foe = dummy(30000)
		sam_set_facing(0, math.atan(my - py, mx - px))
		arrows = quiver()
		attackFor(400, 1, function(n) plain = shots end)
		shots = 0
	end, 420 },
	{ function()
		check("shots happen", plain >= 2, plain)
		check("world.on_projectile_hit names the archer and the one hit", struck and struck.target_uid == foe and struck.shooter_uid == me, struck and struck.target_uid)
		check("one arrow for each", arrows - quiver() == plain, arrows .. " -> " .. quiver())
		shots = 0
		attackFor(400, 2, function(n) fast = shots end)
	end, 420 },
	{ function()
		check("twice the speed, more shots", fast > plain * 1.3, plain .. " -> " .. fast)
		arrows, veto, shots = quiver(), true, 0
		attackFor(300, 1, function() end)
	end, 420 },
	{ function()
		check("refused shots were asked for", shots >= 2, shots)
		check("and took no arrow", quiver() == arrows, arrows .. " -> " .. quiver())
		check("nothing flew", hp(foe) >= dead, tostring(dead) .. " -> " .. hp(foe))
		finish()
	end, 10 },
}

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then
		early = table.concat({ tostring(sam_set_worn_weight(0, 0.9)), tostring(sam_set_body_scale(sam_get_player_uid(0) or 0, 1.2)), tostring(sam_set_item_action("GEM_ROCK", "Early")) }, " ")
	end
	if e.name == "player.on_attack_start" and e.player == 0 then swings = swings + 1 end
	if e.name == "player.on_hit" and e.player == 0 then hits = hits + 1 end
	if e.name == "on_monster_died" then killers[e.monster_uid] = e.killer_uid end
	if e.name == "player.on_item_action" then picked = e end
	if e.name == "kittest:answer" then js = e end
	if e.name == "world.on_projectile_hit" and e.player == 0 then struck = e end
	if e.name == "player.on_before_shot" then
		shots = shots + 1
		if shots == 1 then
			sam_log("  shot: weapon " .. e.weapon_type .. ", ammo " .. e.ammo_type)
			if veto then dead = hp(foe) end   -- an arrow of the round before may still have been in the air until now
			check("the shot says what it is", e.player == 0 and e.weapon_type == sam_item_id("SHORTBOW") and e.ammo_type == sam_item_id("QUIVER_SILVER") and sam_get_item(e.weapon_uid) ~= nil)
		end
		if veto then return false end
	end
end

function on_tick()
	if press then
		press.from = press.from or swings
		press.left = press.left - 1
		-- three ticks down, one up: a bow is drawn while it is held, so that one is let go more rarely
		if sam_get_equipped_item_id(0, "weapon") == sam_item_id("SHORTBOW") then
			if press.left % 3 == 0 then sam_press_input(0, "Attack", 4) end
		elseif press.left % 4 == 0 then sam_press_input(0, "Attack", 2) end
		if press.left <= 0 then local p = press; press = nil; p.done(swings - p.from) end
	end
	if stage < 0 then return end
	wait = wait - 1
	if wait > 0 then return end
	if stage == 0 then
		stages = sam_get_equipped_item_id(0, "weapon") == sam_item_id("SHORTBOW") and archer or shadow
		for _, i in ipairs(sam_get_inventory(0)) do if sam_get_item_name(i.uid) == "Dawnbringer" then stages = again end end
	end
	stage = stage + 1
	if not stages[stage] then stage = -1; return end
	wait = stages[stage][2]
	stages[stage][1]()
end
