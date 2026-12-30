-- Ask Test: what a mod may refuse or change before it happens, and shop prices and hunger.
--   tests/tools/run_mod_test.sh AskTest --probe hands   ->  PASS, exit code 0     (the map: make_map.py)

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function hands(s) sam_log("HANDS " .. s) end

local answer = {}          -- event name -> function(e): what this test answers
local heard = {}           -- event name -> the events since clear()
local function n(name) return #(heard[name] or {}) end
local function last(name) local l = heard[name] or {} return l[#l] or {} end
local function clear() heard = {} end
local no = function() return false end

local me, hurt
local function trap(sprite) for _, uid in ipairs(sam_find_entities(8, 8, 20, "other")) do if sam_get_entity_sprite(uid) == sprite then return uid end end end
local function face(uid)   -- the game uses what is in the middle of the screen
	local px, py = sam_get_position(me)
	local x, y = sam_get_position(uid)
	sam_set_facing(0, math.atan(y - py, x - px))
	sam_set_camera_position(0, px + 0.5, py + 0.5, 0.64); sam_set_camera_target(0, uid)
end
local function use() sam_press_input(0, "Use", 10) end
local function stand(x, y) sam_stop_momentum(0); sam_set_position(me, x, y) end
local function has(name) for _, it in ipairs(sam_get_inventory(0) or {}) do if it.name == name then return it end end end
local function gold() return sam_get_stat(0, "GOLD") end

local only   -- the trap the test is at; the others stay quiet (a magic trap needs no signal)
local hold   -- a shopkeeper without a shop to mind walks off
local pile, spears, arrows, magic, boulder, fountain, keeper, price, had, book, hunger
local TRAP, BOULDER = "world.on_trap_triggered", "world.on_boulder_triggered"

local stages = {
	{ function()
		me = sam_get_player_uid(0)
		spears, arrows, magic, boulder = trap(282), trap(32), trap(65), trap(102)
		fountain = (sam_find_entities(7, 9, 1, "fountain") or {})[1]
		check("the room has its traps and its fountain", spears and arrows and magic and boulder and fountain, table.concat({ tostring(spears), tostring(arrows), tostring(magic), tostring(boulder), tostring(fountain) }, " "))
		answer["on_before_damage"] = function(e) hurt = (hurt or 0) + e.damage; return false end
		stand(3, 3)
		only = spears
		answer[TRAP] = no
	end, 20 },
	-- spears
	{ function() clear(); hurt = nil; sam_power_entity(spears, true) end, 40 },
	{ function()
		check("the spears ask once", n(TRAP) == 1 and last(TRAP).trap_type == "spike" and last(TRAP).uid == spears and last(TRAP).damage == 50, n(TRAP) .. " " .. tostring(last(TRAP).damage))
		check("refused, they hurt nobody", hurt == nil, hurt)
		sam_power_entity(spears, false)
		answer[TRAP] = function(e) e.damage = 7 end
	end, 20 },
	{ function() clear(); sam_power_entity(spears, true) end, 40 },
	{ function()
		check("at the next signal they ask again", n(TRAP) == 1, n(TRAP))
		check("and hit as hard as the mod says", hurt == 7, hurt)
		sam_power_entity(spears, false)
		answer[TRAP] = nil
	end, 60 },
	{ function() clear(); hurt = nil; sam_power_entity(spears, true) end, 40 },
	{ function()
		check("left alone, they do their usual 50", hurt == 50, hurt)
		sam_power_entity(spears, false)
		stand(12, 5)
		only = arrows
		answer[TRAP] = no
	end, 60 },
	-- arrows: this player has no armour worth 100
	{ function() clear(); hurt = nil; sam_power_entity(arrows, true) end, 60 },
	{ function()
		check("the arrow trap asks", n(TRAP) >= 1 and last(TRAP).trap_type == "arrow" and last(TRAP).uid == arrows and last(TRAP).damage == 17, n(TRAP) .. " " .. tostring(last(TRAP).damage))
		check("refused, no arrow hits", hurt == nil, hurt)
		sam_power_entity(arrows, false)
		answer[TRAP] = function(e) e.damage = 300 end
	end, 40 },
	{ function() clear(); sam_power_entity(arrows, true) end, 60 },
	{ function()
		check("an arrow hits as hard as the mod says", (hurt or 0) > 150, hurt)
		sam_power_entity(arrows, false)
		answer[TRAP] = no
		stand(5, 12)
	end, 60 },
	-- magic, once a second
	{ function() only = magic; clear(); hurt = nil end, 260 },
	{ function()
		check("the magic trap asks about once a second", n(TRAP) >= 3 and n(TRAP) <= 7 and last(TRAP).trap_type == "magic" and (last(TRAP).spell or 0) > 0, n(TRAP) .. " " .. tostring(last(TRAP).spell))
		check("refused, it hurts nobody", hurt == nil, hurt)
		answer[TRAP] = function(e) e.spell_name = "asktest:nothing" end
		clear()
	end, 260 },
	{ function()
		check("a spell that does not exist leaves its own", n(TRAP) >= 3 and (last(TRAP).spell_name or ""):sub(1, 6) == "spell_", last(TRAP).spell_name)
		answer[TRAP] = function(e) e.spell_name = "SPELL_SLOW" end
		sam_remove_effect(0, "SLOW")
	end, 260 },
	{ function()
		check("a trap casts the spell the mod names", sam_has_effect(0, "SLOW") == true)
		only = nil
		stand(7, 7)
		answer[BOULDER] = no
	end, 60 },
	-- boulder
	{ function() clear(); sam_power_entity(boulder, true) end, 60 },
	{ function()
		check("the boulder asks", n(BOULDER) == 1 and last(BOULDER).uid == boulder and last(BOULDER).floor_x == 12, n(BOULDER))
		check("refused, none falls", #sam_find_entities(12, 12, 20, "boulder") == 0, #sam_find_entities(12, 12, 20, "boulder"))
		sam_power_entity(boulder, false)
		answer[BOULDER] = nil
	end, 20 },
	{ function() clear(); sam_power_entity(boulder, true) end, 60 },
	{ function()
		check("at the next signal it falls", n(BOULDER) == 1 and #sam_find_entities(12, 12, 20, "boulder") == 1, n(BOULDER))
		for _, b in ipairs(sam_find_entities(12, 12, 20, "boulder")) do sam_remove_entity(b) end
		-- gold
		stand(7, 6)
		pile = sam_find_entities(7, 5, 1, "gold")[1]
		had = gold()
		answer["player.on_before_gold_collected"] = no
	end, 10 },
	{ function() face(pile) end, 30 },
	{ function() clear(); use() end, 30 },
	{ function()
		local e = last("player.on_before_gold_collected")
		check("gold asks", n("player.on_before_gold_collected") == 1 and e.player == 0 and (e.amount or 0) > 0, tostring(e.amount))
		check("refused, it stays where it is", gold() == had and #sam_find_entities(7, 5, 1, "gold") == 1 and n("player.on_gold_collected") == 0, gold() - had)
		answer["player.on_before_gold_collected"] = function(ev) ev.amount = 123 end
	end, 10 },
	{ function() clear(); use() end, 30 },
	{ function()
		check("the amount is the mod's", gold() == had + 123 and last("player.on_gold_collected").amount == 123, gold() - had)
		check("and the pile is gone", #sam_find_entities(7, 5, 1, "gold") == 0)
		-- using things
		stand(7, 8)
		answer["player.on_before_use"] = no
	end, 10 },
	{ function() face(fountain) end, 30 },
	{ function() clear(); use() end, 30 },
	{ function()
		local e = last("player.on_before_use")
		check("using a fountain asks", n("player.on_before_use") == 1 and e.kind == "fountain" and e.uid == fountain and e.player == 0 and e.floor_x == 7 and e.floor_y == 9, tostring(e.kind))
		check("refused, nobody drinks", n("world.on_fountain_used") == 0)
		answer["player.on_before_use"] = nil
	end, 10 },
	{ function() clear(); use() end, 30 },
	{ function()
		check("left alone, they drink", n("player.on_before_use") == 1 and n("world.on_fountain_used") == 1, n("world.on_fountain_used"))
		sam_clear_effects(0)   -- what a fountain does is up to luck: nobody reads a book while blind,
		for _, uid in ipairs(sam_find_entities(8, 8, 20, "monster")) do sam_remove_entity(uid) end   -- and a succubus keeps the shopkeeper busy
		stand(5, 5)
		-- dropping
		sam_grant_item(0, "food_apple", 1)
		sam_grant_item(0, "ring_adornment", 1)
	end, 20 },
	{ function() sam_equip_item(has("ring_adornment").uid) end, 20 },
	{ function()
		clear()
		answer["player.on_before_item_drop"] = no
		hands("drop " .. has("food_apple").uid)
		hands("drop " .. has("ring_adornment").uid)
	end, 60 },
	{ function()
		local first = (heard["player.on_before_item_drop"] or {})[1] or {}
		check("dropping asks once for each", n("player.on_before_item_drop") == 2 and first.item_name == "food_apple" and first.count == 1 and first.item_uid == has("food_apple").uid, n("player.on_before_item_drop"))
		check("refused, both stay", has("food_apple") and has("ring_adornment") and n("player.on_item_dropped") == 0)
		check("and the worn one stays on", sam_get_equipped_item(0, "ring") == "RING_ADORNMENT", sam_get_equipped_item(0, "ring"))
		answer["player.on_before_item_drop"] = nil
		clear()
		hands("drop " .. has("food_apple").uid)
		hands("drop " .. has("ring_adornment").uid)
	end, 60 },
	{ function()
		check("left alone, both fall", not has("food_apple") and not has("ring_adornment") and n("player.on_item_dropped") == 2, n("player.on_item_dropped"))
		-- learning
		sam_set_stat(0, "INT", 100)
		sam_grant_item(0, "spellbook_light", 1)
		answer["player.on_before_spell_learned"] = no
	end, 20 },
	{ function() clear(); book = has("spellbook_light"); hands("read " .. book.uid) end, 30 },
	{ function()
		local e, now = last("player.on_before_spell_learned"), has("spellbook_light")
		check("learning asks", n("player.on_before_spell_learned") == 1 and e.spell_name == "spell_light", tostring(e.spell_name))
		check("refused, the spell is not learned and the book is as it was", not sam_player_knows_spell(0, "SPELL_LIGHT") and now and now.status == book.status, now and now.status)
		answer["player.on_before_spell_learned"] = nil
		hands("read " .. book.uid)
	end, 30 },
	{ function()
		check("left alone, it is learned", sam_player_knows_spell(0, "SPELL_LIGHT") == true)
		-- the shop
		sam_grant_gold(0, 5000)
		sam_grant_item(0, "gem_ruby", 1)
		stand(10, 9)   -- away from what was dropped: Use would pick that up first
		-- a stall he cannot leave: a shopkeeper on his way somewhere is "busy" and does not trade
		local under = sam_get_tile(10, 8).floor
		for _, w in ipairs({ { 9, 7 }, { 10, 7 }, { 11, 7 }, { 9, 8 }, { 11, 8 } }) do sam_set_tile(w[1], w[2], 1, under) end
		keeper = sam_spawn_monster(10, 8, "shopkeeper")
		sam_set_shop_type(keeper, 2)   -- jewellery: buys gems. A random one may not, or trade only with who has an orb
		sam_set_shop_stock(keeper, { { type = "IRON_SWORD", count = 1 }, { type = "STEEL_HELM", count = 1 } })
	end, 60 },
	{ function() hold = true; sam_reset_camera(0); sam_set_facing(0, -math.pi / 2) end, 30 },
	{ use, 60 },
	{ function()
		check("the shop is open", n("player.on_shop_entered") >= 1, "used: " .. tostring(last("player.on_before_use").kind) .. ", the shopkeeper is at " .. table.concat({ sam_get_position(keeper) }, ",") .. ", the player at " .. table.concat({ sam_get_position(me) }, ","))
		hold = false; clear(); had = gold()
		answer["player.on_before_item_buy"] = no
		answer["player.on_before_item_sell"] = no
		hands("buy"); hands("sell " .. has("gem_ruby").uid)
	end, 30 },
	{ function()
		local b, s = last("player.on_before_item_buy"), last("player.on_before_item_sell")
		check("buying asks, with the price", n("player.on_before_item_buy") == 1 and (b.price or 0) > 10 and b.shopkeeper_uid == keeper, tostring(b.item_name) .. " for " .. tostring(b.price))
		check("selling asks, with the price", n("player.on_before_item_sell") == 1 and (s.price or 0) > 10 and s.item_uid == has("gem_ruby").uid, tostring(s.item_name) .. " for " .. tostring(s.price))
		check("refused, nothing changes hands", gold() == had and has("gem_ruby") and n("player.on_item_bought") == 0 and n("player.on_item_sold") == 0, gold() - had)
		price = { b.price, s.price }
		check("prices start at 1, 1", ({ sam_get_shop_prices(0) })[1] == 1 and ({ sam_get_shop_prices(0) })[2] == 1)
		check("BOUNDARY a bad price is refused", sam_set_shop_prices(0, 1, 11) == false and sam_set_shop_prices(0, -1, 1) == false and sam_set_shop_prices(9, 1, 1) == false)
		check("and changes neither", ({ sam_get_shop_prices(0) })[1] == 1)
		check("half price, double pay", sam_set_shop_prices(0, 0.5, 2) == true)
		answer["player.on_before_item_buy"], answer["player.on_before_item_sell"] = nil, nil
		clear()
		hands("buy")
	end, 30 },
	{ function()
		local paid = last("player.on_item_bought").gold_spent
		check("bought at half the price", paid == math.floor(price[1] / 2) and gold() == had - paid, tostring(paid) .. " of " .. price[1])
		had = gold()
		hands("sell " .. has("gem_ruby").uid)
	end, 30 },
	{ function()
		local got = last("player.on_item_sold").gold_received
		local asked = last("player.on_before_item_sell").price   -- buying may have taught the player some trading
		check("sold for double, as the question said", got == asked and got >= price[2] * 2 and gold() == had + got, tostring(got) .. " of " .. price[2])
		sam_open_window(nil, 0)
		sam_set_shop_prices(0, 1, 1)
		-- hunger
		sam_reset_camera(0)
		sam_set_stat(0, "HUNGER", 900)
		check("hunger can be stopped", sam_set_hunger_rate(0, 0) == true and sam_get_hunger_rate(0) == 0)
	end, 200 },
	{ function()
		check("stopped, it stays", sam_get_stat(0, "HUNGER") == 900, sam_get_stat(0, "HUNGER"))
		sam_set_hunger_rate(0, 10)
	end, 200 },
	{ function()
		hunger = 900 - sam_get_stat(0, "HUNGER")
		check("ten times as fast", hunger >= 15 and hunger <= 18, hunger .. " in 4 seconds, where floor 0 usually takes 1 or 2")
		check("BOUNDARY a bad rate is refused", sam_set_hunger_rate(0, -1) == false and sam_set_hunger_rate(0, 11) == false and sam_get_hunger_rate(0) == 10)
		sam_log(string.format("ASK RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end },
}

local stage, wait = 0, nil
function on_event(e)
	if e.name == "game.on_game_start" and stage == 0 then sam_travel_to_map("samask")
	elseif e.name == "game.on_level_entered" and stage == 0 and sam_get_level_info().map == "samask" then stage, wait = 1, 60
	elseif e.name == TRAP and e.uid ~= only then return false
	else
		heard[e.name] = heard[e.name] or {}
		local seen = {}
		for _, k in ipairs({ "player", "uid", "trap_type", "damage", "spell", "spell_name", "floor_x", "floor_y", "amount", "kind", "item_name", "item_uid", "count", "price", "shopkeeper_uid", "gold_spent", "gold_received" }) do seen[k] = e[k] end
		table.insert(heard[e.name], seen)
		if answer[e.name] then return answer[e.name](e) end
	end
end

function on_tick()
	if not wait then return end
	if hold then sam_remove_monster_effect(keeper, "ASLEEP") end   -- one shopkeeper in twenty spawns asleep
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage = stage + 1
	s[1]()
	wait = s[2]
end
