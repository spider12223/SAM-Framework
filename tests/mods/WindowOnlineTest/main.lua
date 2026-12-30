-- Window Online Test: WindowTest's features on the JOINER's screen, all asked for by the host.
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 WindowOnlineTest -- --probe hands
-- The host sends the joiner's mouse its steps ("the 2nd iron_sword", since the two machines number items
-- differently), and the joiner's game sends back what its own item box, menu and slots show.

local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local seen, parts, heard = nil, {}, {}
-- One packet for all of a stage's steps: two packets can arrive in either order when one is lost on the way.
local steps, asked = {}, false
local function hands(...) for _, s in ipairs({ ... }) do steps[#steps + 1] = s end end
local function send()
	if #steps == 0 then return end
	if steps[#steps]:sub(1, 4) ~= "look" then hands("look ") end   -- its answer says the steps are done
	seen, parts, asked = nil, {}, true
	sam_send_packet(J, "hands", table.concat(steps, "\n"))
	steps = {}
end
local function look(item) hands("look " .. (item or "")) end
local function saw(key) return seen and seen:match("%f[^\n\0]" .. key .. "=([^\n]*)") end
local function has(name, nth)
	nth = nth or 1
	for _, it in ipairs(sam_get_inventory(J) or {}) do if it.name == name then nth = nth - 1; if nth == 0 then return it end end end
end
local function last(name) for i = #heard, 1, -1 do if heard[i].name == name then return heard[i] end end end
local function count(name) local n = 0; for _, e in ipairs(heard) do if e.name == name then n = n + 1 end end; return n end
local function forget() heard = {} end

local one, two = "iron_sword#1", "iron_sword#2"
local stage, wait, ready = 0, nil, nil
local stages = {
	{ function()
		check("two players are in the game", sam_player_count() == 2, sam_player_count())
		for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
		for _, n in ipairs({ "IRON_SWORD", "IRON_SWORD", "TOOL_TORCH" }) do sam_grant_item(J, n) end
		check("asked on the joiner's screen", sam_ui_open("tools", 0, 0, 26, 26, "", false, J) == true and sam_ui_button("tools", "bless", 0, 0, 26, 26, "", J) == true
			and sam_ui_button_style("tools", "bless", { image = "art/button.png", hover = "art/hover.png", tip = "Bless an item" }, J) == true
			and sam_ui_attach("tools", "character", "bottomleft", 0, -16, J) == true and sam_set_item_action("WEAPON", { "Sharpen", "Engrave" }, J) == true)
		check("a kind of item", sam_customize_item("TOOL_TORCH", { label = "Lit", icon = "art/icon.png" }) == true)
		check("closed so far", sam_is_window_open("inventory", J) == false)
	end, 100 },
	{ function() check("it opens there", sam_open_window("inventory", J) == true) end, 100 },
	{ function()
		local names = {}
		for _, e in ipairs(heard) do if e.name == "ui.on_window_open" then names[e.window] = e.player end end
		check("the host hears it open", names.inventory == J and names.character == J and names.backpack == J, names.inventory)
		check("and reads it as open, for that player only", sam_is_window_open("inventory", J) and not sam_is_window_open("inventory", 0))
		check("the joiner's swords", has("iron_sword") and has("iron_sword", 2))
		hands("over nothing", "over item " .. "tool_torch#1"); hands("look tool_torch#1")
	end, 140 },
	{ function() look("tool_torch#1") end, 60 },
	{ function()
		check("the kind's label and picture are on the joiner's screen", saw("label") == "Lit" and (saw("icon") or ""):find("art/icon.png", 1, true), saw("label"))
		forget()
		hands("over button tools/bless", "left"); look()
	end, 140 },
	{ function()
		local e = last("ui.on_click")
		check("the joiner's click", count("ui.on_click") == 1 and e.player == J and e.panel == "tools" and e.widget == "bless" and e.mod == "windowonline", count("ui.on_click"))
		check("words beside the button", saw("sam_ui_tip") == "Bless an item", saw("sam_ui_tip"))
		sam_set_item_data(has("iron_sword", 2).uid, "blessed", true)
		check("a pick", sam_pick_item("bless", { text = "Choose a weapon", items = "WEAPON", without_data = "blessed" }, J) == true)
	end, 100 },
	{ function() look(two) end, 60 },
	{ function()
		check("the joiner's game greys out what does not fit", saw("grey") == "yes" and saw("sam_ui_note") == "Choose a weapon", saw("grey"))
		hands("over item " .. two, "left", "over item " .. one, "left"); look(two)
	end, 160 },
	{ function()
		local e = last("player.on_item_picked")
		local it = has("iron_sword")
		check("the answer names the host's item", count("player.on_item_picked") == 1 and e.player == J and e.item_uid == it.uid and e.item_name == "iron_sword" and e.id == "bless", e and e.item_uid)
		check("and the pick is over", saw("grey") == "no" and saw("sam_ui_note") == "", saw("sam_ui_note"))
		check("its own box", sam_customize_item(it.uid, { name = "Dawnbringer", frame = "art/frame.png", icon = "art/icon.png", badge = "art/badge.png",
			rows = { { icon = "art/drop.png", text = "+1 Dexterity" }, "Applies [Purity]" }, label = "Sanctified", label_color = 0xFFD24AFF, actions = { "Unbless" } }) == true)
		hands("over nothing", "over item " .. one)
	end, 160 },
	{ function() look(one) end, 60 },
	{ function()
		check("the box on the joiner's screen", (saw("title") or ""):find("Dawnbringer") and saw("label") == "Sanctified" and saw("label_color") == "FFD24AFF" and saw("rows") == "2", saw("title"))
		check("with the joiner's own copy of the pictures", (saw("tooltip top left") or ""):find("art/frame.png", 1, true) and (saw("icon") or ""):find("art/icon.png", 1, true) and (saw("badge") or ""):find("art/badge.png", 1, true), saw("icon"))
		check("nothing lies over anything", saw("parts") == "in order" and not seen:find("does not fit"), saw("parts"))
		hands("over item " .. one, "right hold"); look()
	end, 140 },
	{ function()
		check("the menu", (saw("menu") or ""):find("Unbless,Sharpen,Engrave", 1, true), saw("menu"))
		hands("over menu Unbless", "right release")
	end, 120 },
	{ function()
		local e = last("player.on_item_action")
		check("the item's own entry", count("player.on_item_action") == 1 and e.player == J and e.action == "Unbless" and e.item_uid == has("iron_sword").uid, e and e.action)
		forget()
		hands("over item " .. two, "hold", "over button tools/bless", "release"); look()
	end, 160 },
	{ function()
		local e = last("ui.on_item_drop")
		check("a drop on the button", count("ui.on_item_drop") == 1 and e.player == J and e.item_uid == has("iron_sword", 2).uid and e.widget == "bless" and count("ui.on_click") == 0, e and e.item_uid)
		check("which gives the item back", saw("held") == "no" and has("iron_sword", 2) ~= nil)
		sam_pick_item("b", {}, J)
	end, 80 },
	{ function() forget(); sam_open_window(nil, J) end, 100 },
	{ function()
		local e = last("player.on_item_picked")
		check("closing it is never mind", count("player.on_item_picked") == 1 and e.item_uid == 0 and e.id == "b" and e.player == J, count("player.on_item_picked"))
		check("the host hears it close", last("ui.on_window_close") and last("ui.on_window_close").player == J and not sam_is_window_open("inventory", J))
		check("nothing happened on the host's own screen", sam_ui_is_open("tools", 0) == false)
		sam_travel_to_level(1)
	end },
	{ function() sam_open_window("inventory", J) end, 750, function() return sam_is_window_open("inventory", J) end },   -- late, with lost messages
	{ function() end, 50 },
	{ function() forget(); hands("over nothing", "over item " .. one) end, 140 },
	{ function() look(one) end, 60 },
	{ function()
		check("next floor: the sword's box", saw("label") == "Sanctified" and saw("rows") == "2", saw("label"))
		hands("over item tool_torch#1")
	end, 120 },
	{ function() look("tool_torch#1") end, 60 },
	{ function()
		check("and the kind's label", saw("label") == "Lit", saw("label"))
		hands("over button tools/bless", "left")
	end, 120 },
	{ function()
		check("and the button", count("ui.on_click") == 1, count("ui.on_click"))
		sam_log(string.format("WINDOW ONLINE RESULT: %d passed, %d FAILED", pass, fail))
		sam_send_packet(J, "over", "")
	end, 50 },
	{ function() sam_test_done(pass, fail) end },
}

-- the joiner's half: "iron_sword#2" into its own number for it
local function mine(step)
	return (step:gsub("([%w_]+)#(%d)", function(name, nth)
		nth = tonumber(nth)
		for _, it in ipairs(sam_get_inventory(J)) do if it.name == name then nth = nth - 1; if nth == 0 then return tostring(it.uid) end end end
		return "0"
	end))
end

function on_event(e)
	if e.name == "on_packet" then
		if sam_is_host() then
			if e.tag == "part" then
				local i, n, text = e.payload:match("^(%d+)/(%d+) (.*)$")
				parts[tonumber(i)] = text
				if #parts == tonumber(n) then seen = table.concat(parts); parts = {} end
			end
		elseif e.tag == "hands" then for step in mine(e.payload):gmatch("[^\n]+") do sam_log("HANDS " .. step) end
		elseif e.tag == "look" then
			local n = math.max(1, math.ceil(#e.payload / 200))
			for i = 1, n do sam_send_packet(0, "part", i .. "/" .. n .. " " .. e.payload:sub(i * 200 - 199, i * 200)) end
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif not sam_is_host() then return
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 60
	elseif e.name == "game.on_level_entered" and e.player == J and stage > 5 then wait = 150
	else heard[#heard + 1] = e end
end

function on_tick()
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if asked and seen then asked, wait = false, math.max(wait, 30) end
	if wait > ( asked and -500 or 0 ) and not (ready and ready()) then return end   -- a lost packet comes late, ten seconds at most
	local s = stages[stage]
	stage, wait, ready, asked = stage + 1, s[2], s[3], false
	s[1]()
	send()
end
