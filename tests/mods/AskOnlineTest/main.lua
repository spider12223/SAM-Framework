-- Ask Online Test: AskTest's questions about the JOINER, some asked on the host and some in the joiner's own game.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 AskOnlineTest -- --probe hands
-- The joiner's game answers from what the host last sent it ("no" = refuse), and sends back what it was asked.

local J = 1
local HERE = { ["player.on_before_item_drop"] = "drop", ["player.on_before_item_buy"] = "buy", ["player.on_before_item_sell"] = "sell", ["player.on_before_spell_learned"] = "learn" }

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local refuse = false               -- the joiner's own answer
local asked, told, heard, answer = {}, nil, {}, {}
local function n(name) return #(heard[name] or {}) end
local function last(name) local l = heard[name] or {} return l[#l] or {} end
local function clear() heard, asked = {}, {} end
local no = function() return false end
local function joiner(tag, text) sam_send_packet(J, tag, text or "") end
local function has(name) for _, it in ipairs(sam_get_inventory(J) or {}) do if it.name == name then return it end end end
local function gold() return sam_get_stat(J, "GOLD") end

local there, me, pile, fountain, keeper, had, want, hold, press
local function stand(x, y) sam_set_position(me, x, y) end
local function face(uid)
	local px, py = sam_get_position(me)
	local x, y = sam_get_position(uid)
	sam_set_facing(J, math.atan(y - py, x - px))
	sam_set_camera_position(J, px + 0.5, py + 0.5, 0.64); sam_set_camera_target(J, uid)
end
local function pressing() if press then sam_press_input(J, "Use", 10) end end

-- { what it does, how long to wait at most, what ends the wait sooner }
local stages = {
	{ function() sam_travel_to_map("samaskonline") end, 1500, function() return there and sam_get_player_uid(J) end },
	{ function() end, 60 },
	{ function()
		me = sam_get_player_uid(J)
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		sam_set_position(sam_get_player_uid(0), 1, 14)
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		check("prices and hunger for the joiner", sam_set_shop_prices(J, 0.5, 2) and sam_set_hunger_rate(J, 0) and sam_get_hunger_rate(J) == 0)
		stand(7, 6); pile = sam_find_entities(7, 5, 1, "gold")[1]
		answer["player.on_before_gold_collected"] = no
	end, 60 },
	{ function() had = gold(); face(pile) end, 60 },
	{ function() clear(); press = true end, 400, function() return n("player.on_before_gold_collected") > 0 end },
	{ function() press = false end, 60 },
	{ function()
		check("a joiner's gold asks the host", last("player.on_before_gold_collected").player == J, n("player.on_before_gold_collected"))
		check("refused, it stays", gold() == had and #sam_find_entities(7, 5, 1, "gold") == 1, gold() - had)
		answer["player.on_before_gold_collected"] = function(e) e.amount = 777 end
		clear(); press = true
	end, 400, function() return n("player.on_gold_collected") > 0 end },
	{ function()
		press = false
		check("the amount is the mod's", gold() == had + 777, gold() - had)
		stand(7, 8); answer["player.on_before_use"] = no
	end, 60 },
	{ function() face(fountain or sam_find_entities(7, 9, 1, "fountain")[1]) end, 60 },
	{ function() clear(); press = true end, 400, function() return n("player.on_before_use") > 0 end },
	{ function() press = false end, 60 },
	{ function()
		local e = last("player.on_before_use")
		check("a joiner's Use asks the host", e.player == J and e.kind == "fountain", tostring(e.kind))
		check("refused, nobody drinks", n("world.on_fountain_used") == 0)
		answer["player.on_before_use"] = nil
		clear(); press = true
	end, 400, function() return n("world.on_fountain_used") > 0 end },
	{ function()
		press = false
		check("left alone, they drink", last("world.on_fountain_used").player == J)
		sam_clear_effects(J)   -- what a fountain does is up to luck: nobody reads a book while blind,
		for _, uid in ipairs(sam_find_entities(8, 8, 20, "monster")) do sam_remove_entity(uid) end   -- and a succubus keeps the shopkeeper busy
		stand(10, 9)
		sam_grant_gold(J, 5000)
		sam_set_stat(J, "INT", 100)
		sam_grant_item(J, "food_apple", 1); sam_grant_item(J, "spellbook_light", 1); sam_grant_item(J, "gem_ruby", 1)
		-- a stall he cannot leave: a shopkeeper on his way somewhere is "busy" and does not trade
		local under = sam_get_tile(10, 8).floor
		for _, w in ipairs({ { 9, 7 }, { 10, 7 }, { 11, 7 }, { 9, 8 }, { 11, 8 } }) do sam_set_tile(w[1], w[2], 1, under) end
		keeper = sam_spawn_monster(10, 8, "shopkeeper")
		sam_set_shop_type(keeper, 2)   -- jewellery: buys gems. A random one may not, or trade only with who has an orb
		sam_set_shop_stock(keeper, { { type = "IRON_SWORD", count = 1 }, { type = "STEEL_HELM", count = 1 } })
		hold = true
		joiner("refuse")
	end, 600, function() return has("food_apple") and has("spellbook_light") and has("gem_ruby") and told == "refuse" end },
	{ function() clear(); face(keeper) end, 60 },
	{ function() press = true end, 400, function() return n("player.on_shop_entered") > 0 end },
	{ function() press = false; hold = false end, 100 },   -- the stock travels to the joiner
	{ function()
		check("the joiner's shop is open", n("player.on_shop_entered") > 0)
		clear(); had = gold()
		joiner("hands", "drop food_apple\nread spellbook_light\nbuy\nsell gem_ruby")
	end, 600, function() return asked.drop and asked.learn and asked.buy and asked.sell end },
	{ function() end, 100 },
	{ function()
		check("dropping, learning, buying and selling ask in the joiner's own game", asked.drop == "food_apple" and asked.learn == "spell_light" and asked.buy and asked.sell == "gem_ruby", tostring(asked.drop) .. " " .. tostring(asked.learn) .. " " .. tostring(asked.buy) .. " " .. tostring(asked.sell))
		check("refused, the joiner keeps everything", has("food_apple") and has("spellbook_light") and has("gem_ruby") and gold() == had, gold() - had)
		check("and the host heard of nothing", n("player.on_item_dropped") + n("player.on_spell_learned") + n("player.on_item_bought") + n("player.on_item_sold") == 0)
		joiner("allow")
	end, 400, function() return told == "allow" end },
	{ function()
		clear(); want = tonumber(asked.price)
		joiner("hands", "buy\nsell gem_ruby\ndrop food_apple\nread spellbook_light")
	end, 600, function() return n("player.on_item_dropped") > 0 and n("player.on_spell_learned") > 0 and n("player.on_item_bought") > 0 and n("player.on_item_sold") > 0 end },
	{ function() end, 60 },
	{ function()
		local paid, got = last("player.on_item_bought").gold_spent, last("player.on_item_sold").gold_received
		check("left alone, all four happen", n("player.on_item_dropped") == 1 and n("player.on_spell_learned") == 1 and paid and got, tostring(paid) .. " " .. tostring(got))
		check("the joiner's own screen named the price they paid", asked.buy == tostring(paid), tostring(asked.buy) .. " and " .. tostring(paid))
		check("and the gold agrees on the host", gold() == had - (paid or 0) + (got or 0), gold() - had)
		sam_log(string.format("ASK ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		joiner("over")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

local stage, wait, ready, tick = 0, nil, nil, 0
function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then
			if e.tag == "told" then told = e.payload
			elseif e.tag == "asked" then local k, v = e.payload:match("^(%w+)=(.*)$"); asked[k] = v end
		elseif e.tag == "hands" then   -- the joiner's items have numbers of their own
			for step in e.payload:gmatch("[^\n]+") do
				local what, name = step:match("^(%w+) (.+)$")
				for _, it in ipairs(sam_get_inventory(J)) do if it.name == name then step = what .. " " .. it.uid end end
				sam_log("HANDS " .. step)
			end
		elseif e.tag == "refuse" or e.tag == "allow" then refuse = e.tag == "refuse"; sam_send_packet(0, "told", e.tag)
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
		return
	end
	if HERE[e.name] then
		if sam_is_host() then heard[e.name] = { {} } return end   -- never about the joiner
		local key = HERE[e.name]
		sam_send_packet(0, "asked", key .. "=" .. (key == "buy" and tostring(e.price) or key == "learn" and e.spell_name or e.item_name))
		if refuse then return false end
		return
	end
	if not sam_is_host() then return end
	if e.name == "world.on_trap_triggered" then return false
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 100
	elseif e.name == "game.on_level_entered" and e.player == J and stage == 2 then there = true
	else
		heard[e.name] = heard[e.name] or {}
		table.insert(heard[e.name], { player = e.player, kind = e.kind, amount = e.amount, gold_spent = e.gold_spent, gold_received = e.gold_received })
		if answer[e.name] then return answer[e.name](e) end
	end
end

function on_tick()
	if not sam_is_host() or not wait then return end
	tick = tick + 1
	if hold then sam_remove_monster_effect(keeper, "ASLEEP") end   -- one shopkeeper in twenty spawns asleep
	if tick % 30 == 0 then pressing() end
	wait = wait - 1
	if wait > 0 and not (ready and ready()) then return end
	local s = stages[stage]
	if not s then return end
	stage = stage + 1
	s[1]()
	wait, ready = s[2] or 0, s[3]
end
