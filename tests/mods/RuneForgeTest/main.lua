-- Plays examples/RuneForge with a scripted mouse: the button, the right-click entry, a drag, no money, and a hit.
--   tools/run_mod_test.sh RuneForgeTest,RuneForge --probe hands
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function hands(...) for _, s in ipairs({ ... }) do sam_log("HANDS " .. s) end end
local seen
local function look(uid) seen = nil; hands("look " .. (uid or "")) end
local function saw(key) return seen and seen:match("%f[^\n\0]" .. key .. "=([^\n]*)") end
local function has(name, nth) for _, it in ipairs(sam_get_inventory(0)) do if it.name == name then nth = nth - 1; if nth == 0 then return it.uid end end end end
local function runed(uid) return sam_get_item_data(uid, "runeforge:rune") == true end
local function gold() return sam_get_stat(0, "GOLD") end

local a, b, c, foe, swing, hits = nil, nil, nil, nil, 0, {}
local function average() local n = 0; for _, d in ipairs(hits) do n = n + d end; return #hits > 0 and n / #hits or 0 end
local with
local stage, wait = 0, nil
local stages = {
	{ function()
		sam_set_damage_immune(sam_get_player_uid(0), true)
		for i = 1, 3 do sam_grant_item(0, "IRON_SWORD") end
		sam_grant_gold(0, -gold()); sam_grant_gold(0, 250)
		sam_open_window("inventory")
		a, b, c = has("iron_sword", 1), has("iron_sword", 2), has("iron_sword", 3)
	end, 50 },
	{ function() hands("over button forge/carve"); look() ; hands("left", "over item " .. a, "left", "over nothing", "over item " .. a) end, 160 },
	{ function() check("the button's words", saw("sam_ui_tip") == "Carve a rune: 100 gold", saw("sam_ui_tip")); look(a) end, 20 },
	{ function()
		check("click, then choose", runed(a) and gold() == 150, gold())
		check("its box", saw("rows") == "1" and saw("label") == "Runed" and (saw("row") or ""):find("^%+3 damage|") and saw("row"):find("art/rune.png", 1, true) and (saw("badge") or ""):find("art/badge.png", 1, true), saw("row"))
		hands("over item " .. b, "right hold", "over menu Carve a rune", "right release")
	end, 100 },
	{ function()
		check("from the right-click menu", runed(b) and gold() == 50, gold())
		hands("over item " .. c, "hold", "over button forge/carve", "release")
	end, 100 },
	{ function()
		check("no gold, no rune", not runed(c) and gold() == 50, gold())
		sam_grant_gold(0, 100)
		hands("over item " .. c, "hold", "over button forge/carve", "release")
	end, 100 },
	{ function()
		check("dragged onto the button", runed(c) and gold() == 50, gold())
		sam_grant_gold(0, 100)
		hands("over item " .. c, "hold", "over button forge/carve", "release")
	end, 100 },
	{ function()
		check("one rune each", gold() == 150, gold())
		hands("over item " .. a, "right hold", "over menu Wield", "right release")
	end, 100 },
	{ function()
		sam_open_window(nil)
		local px, py = sam_get_position(sam_get_player_uid(0)); px, py = math.floor(px), math.floor(py)
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			if not foe and sam_is_spawnable(px + d[1], py + d[2]) then
				foe = sam_spawn_monster(px + d[1], py + d[2], "goblin")
				sam_apply_monster_effect(foe, "PARALYZED", 100000)
				sam_set_monster_stat(foe, "MAXHP", 30000); sam_set_monster_stat(foe, "HP", 30000)
				sam_set_facing(0, math.atan(d[2], d[1]))
			end
		end
		swing = 500
	end, 500 },
	{ function()
		with, hits = average(), {}
		sam_set_item_data(a, "runeforge:rune", nil)   -- the same sword without it
		swing = 500
	end, 500 },
	{ function()
		check("the weapon hits 3 harder", #hits >= 5 and math.abs(with - average() - 3) < 1, average() .. " -> " .. with .. " in " .. #hits .. " hits")
		sam_log(string.format("RUNE FORGE RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end },
}

function on_event(e)
	if e.name == "on_packet" and e.tag == "look" then seen = e.payload
	elseif e.name == "player.on_hit" and e.target_uid == foe then hits[#hits + 1] = e.damage
	elseif e.name == "game.on_game_start" then stage, wait = 1, 60 end
end
function on_tick()
	if swing > 0 then swing = swing - 1; if swing % 20 == 0 then sam_press_input(0, "Attack", 3) end end
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
