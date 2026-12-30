-- Window Test: a mod's own button in the inventory, picking and dropping items, an item's own box and menu.
--   tools/run_mod_test.sh WindowTest,WindowTestJS --probe hands
-- A real mouse (SDL events through the engine's input) does the clicking: sam_log("HANDS ..."), see sam_test.hpp.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function hands(...) for _, s in ipairs({ ... }) do sam_log("HANDS " .. s) end end
local function has(name, nth)
	nth = nth or 1
	for _, it in ipairs(sam_get_inventory(0)) do if it.name == name then nth = nth - 1; if nth == 0 then return it end end end
end
local seen, heard, js = nil, {}, nil
local function look(uid) seen = nil; hands("look " .. (uid or "")) end
local function saw(key) return seen and seen:match("%f[^\n\0]" .. key:gsub("%-", "%%-") .. "=([^\n]*)") end
local function rows() local out = {}; for r in ("\n" .. (seen or "")):gmatch("\nrow=([^\n]*)") do out[#out + 1] = r end; return out end
local function last(name) for i = #heard, 1, -1 do if heard[i].name == name then return heard[i] end end end
local function count(name) local n = 0; for _, e in ipairs(heard) do if e.name == name then n = n + 1 end end; return n end
local function forget() heard = {} end

local sword, plain, torch, x0, y0
local stage, wait = 0, nil
local stages = {
	{ function()
		sam_set_damage_immune(sam_get_player_uid(0), true)
		for _, n in ipairs({ "IRON_SWORD", "IRON_SWORD", "TOOL_TORCH" }) do sam_grant_item(0, n) end
		check("a panel", sam_ui_open("tools", 0, 0, 26, 26, "", false) == true)
		check("a button", sam_ui_button("tools", "bless", 0, 0, 26, 26, "") == true)
		check("its pictures", sam_ui_button_style("tools", "bless", { image = "art/button.png", hover = "art/hover.png", pressed = "art/pressed.png", tip = "Bless an item" }) == true)
		check("attached", sam_ui_attach("tools", "character", "bottomleft", 0, -16) == true)
		check("bad attaches are refused", sam_ui_attach("tools", "charakter") == false and sam_ui_attach("tools", "character", "middle") == false and sam_ui_attach("nope", "character") == false)
		check("bad styles are refused", sam_ui_button_style("tools", "bless", { image = "art/nope.png" }) == false and sam_ui_button_style("tools", "bless", { colour = 1 }) == false and sam_ui_button_style("tools", "nope", { tip = "x" }) == false)
		check("no window is open", sam_is_window_open("inventory") == false and sam_is_window_open("hotbar") == true and sam_is_window_open("nope") == false)
		check("some only the game opens", sam_open_window("shop") == false and sam_open_window("nope") == false)
		check("menu entries", sam_set_item_action("WEAPON", { "Sharpen", "Engrave" }) == true)
		check("bad entries are refused", sam_set_item_action("WEAPONS", "x") == false and sam_set_item_action("WEAPON", { "a", "b", "c", "d", "e" }) == false and sam_set_item_action("WEAPON", 5) == false)
		sam_fire_hook("windowtest:please", { uid = has("iron_sword").uid })
		look()
	end, 30 },
	{ function()
		check("JavaScript does all of it too", js == "", js)
		check("nothing shows while the inventory is closed", seen and not saw("title") and saw("sam_ui_tip") == "", seen)
		check("it opens", sam_open_window("inventory") == true)
	end, 40 },
	{ function()
		local names = {}
		for _, e in ipairs(heard) do if e.name == "ui.on_window_open" then names[e.window] = e.player end end
		check("ui.on_window_open", names.inventory == 0 and names.character == 0 and names.backpack == 0 and not names.shop, names.inventory)
		check("and it reads as open", sam_is_window_open("inventory") and sam_is_window_open("character", 0) and not sam_is_window_open("shop"))
		sword, plain, torch = has("iron_sword"), has("iron_sword", 2), has("tool_torch")
		check("two swords and a torch", sword and plain and torch and sword.uid ~= plain.uid)
		forget()
		hands("over button tools/bless"); look()
	end, 60 },
	{ function()
		check("words beside the button", saw("sam_ui_tip") == "Bless an item", saw("sam_ui_tip"))
		hands("left")
	end, 40 },
	{ function()
		local e = last("ui.on_click")
		check("the button takes a click", count("ui.on_click") == 1 and e.panel == "tools" and e.widget == "bless" and e.mod == "windowtest" and e.player == 0, count("ui.on_click"))
		check("bad picks are refused", sam_pick_item("p", { items = "NOPE" }) == false and sam_pick_item("p", { text = 5 }) == false and sam_pick_item("", {}) == false)
		check("a pick", sam_pick_item("bless", { text = "Choose a weapon", items = { "WEAPON", "ARMOR" }, without_data = "blessed" }) == true)
		sam_set_item_data(plain.uid, "blessed", true)
		hands("over nothing"); look(torch.uid)
	end, 60 },
	{ function()
		check("the words of the pick", saw("sam_ui_note") == "Choose a weapon", saw("sam_ui_note"))
		check("a torch does not fit", saw("grey") == "yes", saw("grey"))
		look(plain.uid)
	end, 20 },
	{ function() check("one with the data does not fit", saw("grey") == "yes", saw("grey")); look(sword.uid) end, 20 },
	{ function()
		check("one that fits is not grey", saw("grey") == "no", saw("grey"))
		hands("over item " .. plain.uid, "left"); look()
	end, 70 },
	{ function()
		check("a click on one that does not fit is no answer", count("player.on_item_picked") == 0 and saw("held") == "no" and saw("sam_ui_note") == "Choose a weapon", saw("held"))
		hands("over item " .. sword.uid, "left"); look(plain.uid)
	end, 70 },
	{ function()
		local e = last("player.on_item_picked")
		check("the answer", count("player.on_item_picked") == 1 and e.item_uid == sword.uid and e.item_name == "iron_sword" and e.id == "bless" and e.mod == "windowtest" and e.player == 0, e and e.item_uid)
		check("and the pick is over", saw("sam_ui_note") == "" and saw("grey") == "no" and saw("held") == "no", saw("sam_ui_note"))
		check("its own box", sam_customize_item(sword.uid, { name = "Dawnbringer", name_color = 0xFFD24AFF, frame = "art/frame.png", icon = "art/icon.png", badge = "art/badge.png",
			rows = { { icon = "art/drop.png", text = "+1 Dexterity -2 Charisma" }, { icon = "art/drop.png", text = "Applies [Purity]" }, "Plain words that are far too long for one line of any item box and so must wrap onto the next" },
			label = "Sanctified", label_color = 0xFFD24AFF, actions = { "Unbless" } }) == true)
		check("bad boxes are refused", sam_customize_item(sword.uid, { frame = "art/small.png" }) == false and sam_customize_item(sword.uid, { rows = "x" }) == false and sam_customize_item(sword.uid, { rows = { { txt = "x" } } }) == false
			and sam_customize_item(sword.uid, { icon = "art/nope.png" }) == false and sam_customize_item(sword.uid, { label_color = -1 }) == false and sam_customize_item(sword.uid, { actions = "x" }) == false)
		hands("over nothing", "over item " .. sword.uid)
	end, 90 },
	{ function() look(sword.uid) end, 20 },
	{ function()
		check("its title", (saw("title") or ""):find("Dawnbringer") and saw("title_color") == "FFD24AFF", saw("title") .. " " .. saw("title_color"))
		check("its label", saw("label") == "Sanctified" and saw("label_color") == "FFD24AFF", saw("label"))
		check("its border", (saw("tooltip top left") or ""):find("art/frame.png 0,0,16,28", 1, true) and (saw("tooltip bottom right") or ""):find("art/frame.png 32,54,16,26", 1, true), saw("tooltip bottom right"))
		local r = rows()
		check("three rows", #r == 3 and saw("rows") == "3", saw("rows"))
		check("a number is coloured as the game does", r[1] and r[1]:find("^%+1 Dexterity %-2 Charisma|") and r[1]:find("art/drop.png| 0:BC9A72FF 2:D7263DFF|fits"), r[1])
		check("and a marked word", r[2] and r[2]:find("Purity") and r[2]:find("| 1:A04AFCFF|fits"), r[2])
		check("a long row wraps and fits", r[3] and r[3]:find("|fits$"), r[3])
		check("nothing lies over anything", saw("parts") == "in order", saw("parts"))
		check("its picture and badge", (saw("icon") or ""):find("art/icon.png", 1, true) and (saw("badge") or ""):find("art/badge.png", 1, true), saw("icon"))
		hands("over nothing", "over item " .. plain.uid)
	end, 100 },
	{ function() look(plain.uid) end, 20 },
	{ function()
		check("the sword beside it has the game's box", saw("title_color") == "43C39DFF" and saw("label") ~= "Sanctified" and saw("label_color") == "BC9A72FF" and saw("rows") == "0" and not (saw("tooltip top left") or ""):find("frame.png") and (saw("tooltip middle background") or ""):find("Hover_C00.png 0,0,0,0", 1, true), saw("tooltip middle background"))
		check("and picture", not (saw("icon") or ""):find("icon.png") and saw("badge") == "", saw("icon"))
		-- the box of an item the mouse is on follows the change at once
		sam_customize_item(plain.uid, { label = "Now", frame = 0xFF8800FF })
		look()
	end, 30 },
	{ function()
		look()
	end, 30 },
	{ function()
		check("a change shows while the box is up", saw("label") == "Now", saw("label"))
		check("a painted border", (saw("tooltip top left") or ""):find("|FF8800FF", 1, true) and (saw("tooltip middle background") or ""):find("|FF8800FF", 1, true), saw("tooltip top left"))
		forget()
		hands("over item " .. sword.uid, "right hold"); look()
	end, 90 },
	{ function()
		check("the menu has the item's own entry and its kind's", (saw("menu") or ""):find("Unbless,Sharpen,Engrave", 1, true) and not (saw("menu") or ""):find("out of place"), saw("menu"))
		hands("over menu Engrave", "right release")
	end, 60 },
	{ function()
		local e = last("player.on_item_action")
		check("picking the third one", count("player.on_item_action") == 1 and e.action == "Engrave" and e.item_uid == sword.uid, e and e.action)
		forget()
		-- dropping one item on another leaves the other on the mouse, as the game does
		hands("over item " .. sword.uid, "hold", "over item " .. plain.uid, "release"); look()
	end, 110 },
	{ function()
		check("a sword on the mouse", saw("held") == "yes", saw("held"))
		hands("over button tools/bless", "left"); look()
	end, 70 },
	{ function()
		local e = last("ui.on_item_drop")
		check("dropped on the button", count("ui.on_item_drop") == 1 and e.item_uid == plain.uid and e.panel == "tools" and e.widget == "bless" and e.mod == "windowtest" and e.item_name == "iron_sword", e and e.item_uid)
		check("which is no click, and it goes back", count("ui.on_click") == 0 and saw("held") == "no" and has("iron_sword", 2) ~= nil, count("ui.on_click"))
		forget()
		hands("over item " .. sword.uid, "hold", "over button tools/bless", "release"); look()
	end, 110 },
	{ function()
		check("dragged there with the button held down", count("ui.on_item_drop") == 1 and last("ui.on_item_drop").item_uid == sword.uid and count("ui.on_click") == 0 and saw("held") == "no", count("ui.on_item_drop"))
		hands("over nothing", "over button tools/bless", "left")
	end, 70 },
	{ function()
		check("the next click is a click again", count("ui.on_click") == 1, count("ui.on_click"))
		forget()
		check("greyed out", sam_ui_button_style("tools", "bless", { image = "art/button.png", disabled = true, tip = "Not now" }) == true)
		hands("left"); look()
	end, 50 },
	{ function()
		check("a greyed-out button says why and does nothing", count("ui.on_click") == 0 and saw("sam_ui_tip") == "Not now", saw("sam_ui_tip"))
		sam_ui_button_style("tools", "bless", nil)
		sam_pick_item("again", { items = "*" })
		hands("over item " .. sword.uid, "right"); look()
	end, 70 },
	{ function()
		local e = last("player.on_item_picked")
		check("a right-click is never mind", count("player.on_item_picked") == 1 and e.item_uid == 0 and e.id == "again" and not saw("menu"), e and e.item_uid)
		forget()
		sam_pick_item("a", {}); sam_pick_item("a", { text = "The same" })
		check("asking again is one question", count("player.on_item_picked") == 0)
		check("called off by the mod", sam_pick_item("a", nil) == true and sam_pick_item("a", nil) == false and count("player.on_item_picked") == 0)
		sam_pick_item("b", {})
	end, 20 },
	{ function() check("nil closes everything", sam_open_window(nil) == true) end, 40 },
	{ function()
		local e = last("player.on_item_picked")
		check("closing the inventory is never mind", count("player.on_item_picked") == 1 and e.item_uid == 0 and e.id == "b", count("player.on_item_picked"))
		check("ui.on_window_close", last("ui.on_window_close") and not sam_is_window_open("inventory"))
		-- a whole kind
		check("a kind of item", sam_customize_item("TOOL_TORCH", { label = "Lit", icon = "art/icon.png" }) == true and sam_customize_item("LIGHTS", { label = "x" }) == false)
		forget()
		for _, w in ipairs({ "spells", "sheet", "skills", "map", "log" }) do check("opens " .. w, sam_open_window(w) == true) end
		sam_open_window("skills")
	end, 10 },
	{ function()
		check("skills over everything", sam_is_window_open("skills") and not sam_is_window_open("log"))
		sam_open_window("inventory")
	end, 40 },
	{ function() check("the inventory again", sam_is_window_open("backpack") and not sam_is_window_open("skills") and not sam_is_window_open("spells")) end, 1 },
	{ function() hands("over nothing", "over item " .. torch.uid) end, 90 },
	{ function() look(torch.uid) end, 20 },
	{ function()
		check("every torch says so", saw("label") == "Lit" and (saw("icon") or ""):find("art/icon.png", 1, true), saw("label"))
		sam_customize_item("tool_torch", nil)
		look(torch.uid)
	end, 30 },
	{ function() look(torch.uid) end, 20 },
	{ function()
		check("and nil gives them back", saw("label") ~= "Lit" and not (saw("icon") or ""):find("icon.png"), saw("label"))
		sam_open_window(nil)
		sam_travel_to_level(1)
	end, 150 },
	{ function() sam_open_window("inventory") end, 60 },
	{ function() hands("over nothing", "over button tools/bless"); hands("over item " .. sword.uid) end, 120 },
	{ function() look(sword.uid) end, 30 },
	{ function()
		check("next floor: the button is still there", sam_ui_is_open("tools"))
		check("and the sword's box", saw("label") == "Sanctified" and saw("rows") == "3", saw("label"))
		forget()
		hands("over button tools/bless", "left")
	end, 60 },
	{ function()
		check("and it still takes a click", count("ui.on_click") == 1, count("ui.on_click"))
		sam_log(string.format("WINDOW RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end },
}

function on_event(e)
	if e.name == "on_packet" and e.tag == "look" then seen = e.payload
	elseif e.name == "windowtest:answer" then js = e.ok
	elseif e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 60
	else heard[#heard + 1] = e end
end

function on_tick()
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
