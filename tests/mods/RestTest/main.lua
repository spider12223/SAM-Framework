-- What no other test touches. Every check reads the result back by another road than the call it checks.
local pass, fail, saw, last, count = 0, 0, {}, {}, 0
local me, px, py, mx, my, rat, uid
local at = 0
local function check(name, ok, got)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(got) .. ")")
end
local function spot(u) local x, y = sam_get_position_precise(u); if x then return x / 16, y / 16 end end   -- in tiles, like the camera
local function near(a, b, by) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (by or 0.02) end
local function turn(a, b) return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi) end   -- how far apart two angles are
local function has(list, field, want) for _, v in ipairs(list or {}) do if (field and v[field] or v) == want then return v end end end
local function fired(event, min) check(event .. " fires", (saw[event] or 0) >= (min or 1), saw[event] or 0) end
local function item(name, not_uid) for _, it in ipairs(sam_get_inventory(0)) do if it.name == name and it.uid ~= not_uid then return it end end end
local function still(kind) local u = sam_spawn_monster(mx, my, kind); sam_apply_monster_effect(u, "PARALYZED", 100000); return u end

-- At mod load: what these change shows only once the run starts.
local early = { passive = sam_add_class_passive("warrior", "LEVITATING"), gone = sam_add_class_passive("warrior", "TELEPATH"), removed = sam_remove_class_passive("warrior", "TELEPATH"),
	patch = sam_patch_class("warrior", { STR = 9, MAXHP = 61 }), other = sam_patch_class("rogue", { STR = 9 }), undone = sam_unpatch_class("rogue") }
sam_register_hook("resttest:ping")

local steps = {
	{ function()   -- who we are, and what was set at load
		me = sam_get_player_uid(0); px, py = sam_get_position(me)
		for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do if not mx and sam_is_spawnable(px + d[1], py + d[2]) then mx, my = px + d[1], py + d[2] end end
		check("a free tile next to the player", mx ~= nil)
		check("the class calls answer true", early.passive and early.gone and early.removed and early.patch and early.other and early.undone, tostring(early.passive) .. tostring(early.patch))
		check("a class passive is on the player", sam_has_effect(0, "LEVITATING") == true)
		check("a removed one is not", sam_has_effect(0, "TELEPATH") == false)
		check("a patched class starts with its numbers", sam_get_stat(0, "STR") == 9 and sam_get_stat(0, "MAXHP") == 61, sam_get_stat(0, "STR") .. ", " .. sam_get_stat(0, "MAXHP"))
		check("items were equipped at the start", (saw["player.on_equip"] or 0) > 0, saw["player.on_equip"])
		check("on_equip names the slot", last["player.on_equip"] and type(last["player.on_equip"].slot) == "string", last["player.on_equip"] and last["player.on_equip"].slot)

		-- lists and mods
		check("this mod is loaded, a made-up one is not", sam_is_mod_loaded("resttest") == true and sam_is_mod_loaded("nosuchmod") == false)
		local m = has(sam_get_mods(), "ns", "resttest"); check("sam_get_mods knows it by name and version", m and m.name == "Rest Test" and m.version == "1.0.0", m and m.version)
		local kinds, spells = sam_list_monsters(), sam_list_spells()
		check("the monster list has the rat once and no gaps", has(kinds, "name", "rat") and not has(kinds, "name", "nothing") and #kinds > 20, #kinds)
		check("the spell list has a spell with a cost", #spells > 20 and spells[1].cost ~= nil and spells[1].name ~= nil, #spells)

		-- saved data
		sam_save_data("gone", 5); check("sam_delete_data forgets", sam_load_data("gone") == 5 and sam_delete_data("gone") and sam_load_data("gone") == nil and not sam_has_data("gone"))
		sam_world_save("a", 1); sam_world_save("b", 2); local keys = sam_world_keys()
		check("sam_world_keys lists them", has(keys, nil, "a") and has(keys, nil, "b"), #keys)
		check("sam_world_clear forgets one", sam_world_clear("a") == true and sam_world_clear("a") == false and sam_world_load("a") == nil and sam_world_load("b") == 2)
	end, 10 },
	{ function()   -- the player
		sam_set_move_speed(0, 1); check("sam_add_move_speed adds", near(sam_add_move_speed(0, 0.25), 1.25) and near(sam_get_move_speed(0), 1.25), sam_get_move_speed(0)); sam_set_move_speed(0, 1)
		sam_apply_effect(0, "FAST", 500)
		check("sam_set_effect_duration retimes", sam_set_effect_duration(0, "FAST", 60) == true and near(sam_get_effect_duration(0, "FAST"), 60, 2), sam_get_effect_duration(0, "FAST"))
		check("but starts nothing", sam_set_effect_duration(0, "SLOW", 60) == false and sam_has_effect(0, "SLOW") == false)
		sam_apply_effect(0, "GROWTH", 3000, 2)
		check("an effect keeps its strength", sam_get_effect_strength(0, "GROWTH") == 2 and sam_get_effect_strength(0, "SLOW") == 0, sam_get_effect_strength(0, "GROWTH"))
		check("sam_set_effect_strength changes only that", sam_set_effect_strength(0, "GROWTH", 3) and sam_get_effect_strength(0, "GROWTH") == 3 and sam_get_effect_duration(0, "GROWTH") > 2900, sam_get_effect_strength(0, "GROWTH"))
		sam_remove_effect(0, "GROWTH"); sam_apply_effect(0, "POISONED", 200); sam_apply_effect(0, "BLEEDING", 200, 1); sam_set_stat(0, "HUNGER", 251)
	end, 260 },
	{ function()
		fired("player.on_effect_applied", 3); fired("player.on_effect_expired"); fired("player.on_effect_removed", 2)
		check("on_effect_removed names the effect", last["player.on_effect_removed"] and last["player.on_effect_removed"].effect_name ~= nil, last["player.on_effect_removed"] and last["player.on_effect_removed"].effect_name)
		fired("player.on_poison_tick"); fired("player.on_bleed_tick"); fired("player.on_status_effect_tick")
		sam_clear_effects(0); sam_heal(0, 1000)

		-- the picture layer
		local w, h = sam_get_image_size("art/card.png"); check("sam_get_image_size", w == 37 and h == 21, tostring(w) .. "x" .. tostring(h))
		check("nothing to hide yet", sam_hide_image(0) == false)
		check("a picture shows and hides once", sam_show_image(0, "art/card.png", 0, 200, "contain") == true and sam_hide_image(0) == true and sam_hide_image(0) == false)
		check("so does a placed one", sam_show_image_at(0, "art/card.png", 10, 10, 0, 0, 0, 255) == true and sam_hide_image(0) == true)
		check("a missing picture is refused", sam_show_image(0, "art/none.png") == false)
		check("sam_impact_frame, sam_hitstop", sam_impact_frame(0, 255, 0, 0, 0.5, 100, 12) == true and sam_hitstop(60) == true)

		-- a panel
		check("no box without a panel", sam_ui_input("box", "name", 10, 40, 200, 30, "Sam", 0) == false)
		sam_ui_open("box", 300, 200, 300, 200, "Box", true, 0)
		check("a text box holds its first text", sam_ui_input("box", "name", 10, 40, 200, 30, "Sam", 0) == true and sam_ui_input_text("box", "name", 0) == "Sam", sam_ui_input_text("box", "name", 0))
		sam_ui_list("box", "rows", 10, 80, 200, 90, 0)
		check("row height: a list yes, a missing one no", sam_ui_list_row_height("box", "rows", 30, 0) == true and sam_ui_list_row_height("box", "none", 30, 0) == false)
		check("sam_ui_clear empties it and leaves it open", sam_ui_clear("box", 0) == true and sam_ui_input_text("box", "name", 0) == "" and sam_ui_is_open("box", 0) == true)
		sam_ui_close("box", 0)

		-- the camera
		check("the camera starts as the game's own", sam_get_camera(0).mode == "vanilla", sam_get_camera(0).mode)
		check("nothing to reset", sam_reset_camera(0) == false)
		check("camera calls answer true", sam_set_camera_offset(0, 1, 0.2, 0) and sam_set_camera_collision(0, false) and sam_show_own_body(0, true))
	end, 10 },
	{ function()
		local c = sam_get_camera(0); local x, y = spot(me); local yaw = sam_get_facing(0)
		check("a camera behind the player", c.mode == "orbit" and near(math.sqrt((c.x - x) ^ 2 + (c.y - y) ^ 2), 1, 0.35), c.mode .. " " .. c.x - x .. "," .. c.y - y)
		check("it looks where they look", turn(c.yaw, yaw) < 0.1, c.yaw .. " / " .. yaw)
		sam_set_camera_position(0, px + 2.5, py + 0.5, 0.8); sam_set_camera_angle(0, 1.25, 0.2)
	end, 10 },
	{ function()
		local c = sam_get_camera(0); check("a pinned camera", c.mode == "absolute" and near(c.x, px + 2.5, 0.05) and near(c.height, 0.8, 0.05) and turn(c.yaw, 1.25) < 0.05, c.mode .. " " .. c.x .. " yaw " .. c.yaw)
		rat = still("rat"); check("follows a creature", sam_set_camera_target(0, rat) == true)
	end, 10 },
	{ function()
		local c = sam_get_camera(0); local x, y = spot(rat); local want = math.atan(y - c.y, x - c.x)
		check("the camera looks at the rat", turn(c.yaw, want) < 0.1, c.yaw .. " / " .. want)
		sam_set_camera_angle(0, 1.25, -0.5)
	end, 5 },
	{ function()
		check("looking up reads as it was set", near(sam_get_camera(0).pitch, -0.5, 0.05), sam_get_camera(0).pitch)
		check("and is given back", sam_reset_camera(0) == true and sam_show_own_body(0, false) == true)

		-- a creature
		check("sam_damage_number needs a real target", sam_damage_number(rat, 5) == true and not sam_damage_number(4000000000, 5))
		check("creature data", sam_set_monster_data(rat, "phase", 2) == true and sam_get_monster_data(rat, "phase") == 2 and sam_get_monster_data(rat, "none") == nil)
		sam_set_entity_facing(me, 0); check("sam_get_entity_facing reads what was set", sam_set_entity_facing(rat, 1.0) and turn(sam_get_entity_facing(rat), 1.0) < 0.02, sam_get_entity_facing(rat))
		x, y = spot(rat); local a, b = spot(me)
		check("sam_look_at turns it to the player", sam_look_at(rat, me) == true and turn(sam_get_entity_facing(rat), math.atan(b - y, a - x)) < 0.05, sam_get_entity_facing(rat))
		check("but never turns a player", sam_look_at(me, rat) == false)
		check("a sound at a creature", sam_play_sound_entity(28, rat, 64) == true and not sam_play_sound_entity(28, 4000000000, 64))
		check("a model on, and off", sam_set_model(rat, "resttest:probe") == true and sam_get_model(rat) == "resttest:probe" and sam_clear_model(rat) == true and sam_get_model(rat) == nil)
		check("a vanilla rat has no traits", sam_monster_has_trait(rat, "boss") == false)
		check("it can be told to swing", sam_monster_attack(rat) == true and not sam_monster_attack(4000000000))
		sam_remove_entity(rat)
		uid = sam_spawn_companion(0, "resttest:probe", 1.0); check("a companion punches, a player does not", uid and sam_companion_punch(uid) == true and sam_companion_punch(me) == false, uid)
		if uid then sam_remove_entity(uid) end
	end, 10 },
	{ function()
		uid = sam_spawn_monster(mx, my, "resttest:brute")
		check("a mod's creature has the traits it declares", uid and sam_monster_has_trait(uid, "boss") == true and sam_monster_has_trait(uid, "undead") == false, uid)
		if uid then sam_remove_entity(uid) end
		check("sam_patch_monster", sam_patch_monster("rat", { HP = 77, MAXHP = 77 }) == true)
		rat = still("rat"); check("the next rat has 77 health", sam_get_max_hp(rat) == 77, sam_get_max_hp(rat))
		-- on_before_monster_damage below makes 40 into 7
		cut = true; sam_deal_damage(rat, 40, 0); cut = false
	end, 5 },
	{ function()
		check("sam_modify_monster_damage: 40 became 7", sam_get_hp(rat) == 70, sam_get_hp(rat))
		uid = sam_cast_spell_pos(0, mx, my, "SPELL_FORCEBOLT"); check("sam_cast_spell_pos sends a missile", uid ~= nil and sam_get_position(uid) ~= nil, uid)
	end, 60 },
	{ function()
		check("and it hurt the rat", sam_get_hp(rat) < 70, sam_get_hp(rat))
		check("a spell is not world.on_projectile_hit", (saw["world.on_projectile_hit"] or 0) == 0, saw["world.on_projectile_hit"])
		sam_remove_entity(rat)
		local n = #sam_find_entities(mx, my, 6, "monster"); local made = sam_spawn_monsters(me, "rat", 3)
		check("sam_spawn_monsters says how many", made > 0 and #sam_find_entities(mx, my, 6, "monster") == n + made, made)
		for _, u in ipairs(sam_find_entities(mx, my, 6, "monster")) do sam_remove_entity(u) end
		sam_set_repeating_timer("rest", 5, function() count = count + 1 end)
		check("a declared hook reaches this script", sam_fire_hook("resttest:ping", { n = 4 }) >= 1 and last["resttest:ping"] and last["resttest:ping"].n == 4)
		local a, b, dx, dy
		for r = 2, 12 do for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do for side = -r, r do
			local sx, sy = px + d[1] * r + d[2] * side, py + d[2] * r + d[1] * side
			if not a and sam_is_spawnable(sx, sy) and sam_is_spawnable(sx + d[1], sy + d[2]) and sam_is_spawnable(sx + 2 * d[1], sy + 2 * d[2]) and sam_is_spawnable(sx + 3 * d[1], sy + 3 * d[2]) then a, b, dx, dy = sx, sy, d[1], d[2] end
		end end end
		sam_apply_effect(0, "INVISIBLE", 200)
		uid = sam_spawn_monster(a, b, "goblin"); way = { a + 3 * dx, b + 3 * dy }
	end, 5 },
	{ function()
		sam_remove_monster_effect(uid, "ASLEEP"); from = { spot(uid) }   -- the game lets some fall asleep on their first tick
		sam_monster_face(uid, way[1], way[2]); check("sam_monster_charge", sam_monster_charge(uid, 40) == true)
	end, 52 },
	{ function()
		check("a repeating timer repeats", count >= 9 and count <= 11, count); sam_cancel_timer("rest"); count = 0
		local x, y = spot(uid); check("the goblin ran", x and math.abs(x - from[1]) + math.abs(y - from[2]) > 0.9, x and x - from[1] .. ", " .. y - from[2]); sam_remove_entity(uid)

		-- items: bought by hand, dropped, picked up, identified, worn out
		sam_spawn_item(px, py, "POTION_WATER"); uid = nil
		for _, u in ipairs(sam_find_entities(px, py, 1, "item")) do sam_set_position(u, mx, my) end
		sam_set_facing(0, math.atan(my - py, mx - px)); refuse = true
	end, 30 },
	{ function() sam_press_input(0, "Use", 5) end, 25 },
	{ function() fired("player.on_before_item_pickup"); check("a refused pick-up leaves it there", #sam_find_entities(mx, my, 1, "item") > 0 and (saw["player.on_item_pickup"] or 0) == 0); refuse = false; sam_press_input(0, "Use", 5) end, 25 },
	{ function()
		fired("player.on_item_pickup"); check("a repeating timer that was cancelled is still", count == 0, count)
		local it; for _, i in ipairs(sam_get_inventory(0)) do if not i.identified then it = i end end
		if not it then sam_grant_item(0, "RING_SLOWDIGESTION"); it = item("ring_slowdigestion") end
		check("sam_identify_item", it and sam_identify_item(0, it.uid) == true and sam_get_item(it.uid).identified == true, it and it.name)
		if it and not it.identified then fired("player.on_item_identified") end
	end, 10 },
	{ function()   -- a miss, a kill, and the counters
		kills = sam_get_kills(0); sam_set_stat(0, "STR", 200); rat = still("rat"); sam_set_facing(0, math.atan(my - py, mx - px))
	end, 20 },
}
for _ = 1, 14 do steps[#steps + 1] = { function() if (saw["player.on_kill"] or 0) == 0 then sam_press_input(0, "Attack", 3) end end, 30 } end
steps[#steps + 1] = { function()
	fired("player.on_kill"); fired("player.on_xp_gained"); fired("on_action_released"); fired("player.on_hunger_change")
	check("sam_modify_value: the kill's experience became 3", xp_ok == true and near((sam_get_stat(0, "EXP") - xp_was) % 100, 3, 0), tostring(xp_was) .. " -> " .. sam_get_stat(0, "EXP")) check("on_kill names the rat", last["player.on_kill"] and last["player.on_kill"].target_uid == rat); check("sam_get_kills counts it", sam_get_kills(0) == kills + 1, sam_get_kills(0))
	-- the things a floor is made of
	doors = sam_find_entities(px, py, 200, "door"); chests = sam_find_entities(px, py, 200, "chest"); sinks = sam_find_entities(px, py, 200, "sink"); fountains = sam_find_entities(px, py, 200, "fountain"); switches = sam_find_entities(px, py, 200, "switch"); gates = sam_find_entities(px, py, 200, "gate")
	sam_log("this floor: " .. #doors .. " doors, " .. #chests .. " chests, " .. #sinks .. " sinks, " .. #fountains .. " fountains, " .. #switches .. " switches, " .. #gates .. " gates")
end, 5 }
-- Stand beside a thing on its free side, look at it and press Use.
local function go(u)
	local x, y = sam_get_position(u)
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		if sam_can_stand(me, x + d[1], y + d[2]) and sam_set_position(me, x + d[1], y + d[2]) then
			sam_set_facing(0, math.atan(-d[2], -d[1]))
			sam_set_camera_position(0, x + d[1] + 0.5, y + d[2] + 0.5, 0.64); sam_set_camera_target(0, u)   -- the game uses what is in the middle of the screen
			return true
		end
	end
	return false
end
local function use(list, event, before)
	steps[#steps + 1] = { function() local l = list(); reached = false; for _, u in ipairs(l) do if not reached and go(u) then reached = true; thing = u; if before then before(u) end end end end, 20 }
	for _ = 1, 3 do steps[#steps + 1] = { function() if reached and (saw[event] or 0) == 0 then sam_press_input(0, "Use", 5) end end, 15 } end
	steps[#steps + 1] = { function() if #list() > 0 then check("reached one for " .. event, reached); fired(event) else sam_log("SKIP  none on this floor for " .. event) end end, 5 }
end
use(function() return doors end, "world.on_door_opened", function(u) check("a door locks and unlocks", sam_set_door_locked(u, true) == true and sam_set_door_locked(u, false) == true) end)
use(function() return chests end, "player.on_chest_opened")
steps[#steps + 1] = { function() if chests[1] then fired("world.on_chest_found"); check("the chest's window closes", sam_is_window_open("chest", 0) == true and sam_open_window(nil, 0) == true) end end, 10 }   -- while it is open, Use uses nothing else
use(function() return sinks end, "world.on_sink_used")
use(function() return fountains end, "world.on_fountain_used")
use(function() return switches end, "world.on_switch_toggled")
steps[#steps + 1] = { function()
	sam_reset_camera(0)
	if switches[1] then check("sam_toggle_switch", sam_toggle_switch(switches[1]) == true) end
	if gates[1] then check("sam_power_entity", sam_power_entity(gates[1], true) == true) end
	check("they refuse a player", not sam_toggle_switch(me) and not sam_set_door_locked(me, true))
	-- worn gear that breaks
	for _, it in ipairs(sam_get_inventory(0)) do if it.equipped and not worn then worn = it end end
	check("a worn thing is broken", worn and sam_set_item_status(worn.uid, 0) == true, worn and worn.name)
end, 10 }
steps[#steps + 1] = { function()
	fired("player.on_item_broken"); check("it names the thing", last["player.on_item_broken"] and last["player.on_item_broken"].item_type == worn.type)
	local all = {}; for k, v in pairs(saw) do all[#all + 1] = k .. " " .. v end; table.sort(all); sam_log("seen: " .. table.concat(all, ", "))
	sam_test_done(pass, fail)
end, 5 }

function on_event(e)
	saw[e.name] = (saw[e.name] or 0) + 1; last[e.name] = e
	if e.name == "player.on_xp_gained" and not xp_cut then xp_cut = true; xp_was = sam_get_stat(0, "EXP"); xp_ok = sam_modify_value(3) end
	if e.name == "on_before_monster_damage" and cut then sam_modify_monster_damage(7) end
	if e.name == "player.on_before_item_pickup" and refuse then return false end
end

local wait = 60
function on_tick()
	wait = wait - 1; if wait > 0 then return end
	at = at + 1; local s = steps[at]; if not s then return end
	wait = s[2]
	local ok, why = pcall(s[1]); if not ok then check("step " .. at .. " ran to its end", false, why) end
end
