-- Usable Test: Use on a thing a mod made, on a creature that already had a use, out of reach, and taken back.
--   tools/run_mod_test.sh UsableTest,UsableTestJS   ->  PASS, exit code 0

sam_register_behavior("bench", function(uid) end)

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local stand   -- where the shopkeeper is kept: without a shop to mind he walks off
local bench, keeper, used, heard, shopOpened = nil, nil, {}, nil, false
local stage, wait = 0, nil

-- puts player 0 `far` tiles from a thing, facing it
local dir
local function openWay()
	local me = sam_get_player_uid(0)
	local px, py = sam_get_position(me)
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
		if sam_can_stand(me, px + d[1], py + d[2]) and sam_can_stand(me, px + 2 * d[1], py + 2 * d[2])
			and sam_can_stand(me, px + 3 * d[1], py + 3 * d[2]) then return d end
	end
end
local function use()
	used, heard = {}, nil
	sam_set_facing(0, math.atan(dir[2], dir[1]))
	sam_press_input(0, "Use", 10)
end

local stages = {
	{ function()
		sam_set_damage_immune(sam_get_player_uid(0), true)
		dir = openWay()
		check("there is room to stand", dir ~= nil, dir)
		local px, py = sam_get_position(sam_get_player_uid(0))
		bench = sam_spawn_entity(px + dir[1], py + dir[2], "usabletest:bench", "273")
		check("a thing is made", bench ~= nil, bench)
	end, 30 },
	{ use, 40 },
	{ function()
		check("without a prompt, Use on it does nothing", #used == 0, #used)
		check("the prompt is set", sam_set_usable(bench, "Work at the bench") == true)
		check("a uid that is not here is refused", sam_set_usable(999999999, "x") == false)
		check("a player is refused", sam_set_usable(sam_get_player_uid(0), "x") == false)
	end, 30 },
	{ use, 40 },
	{ function()
		check("Use on it fires the event once", #used == 1, #used)
		local e = used[1] or {}
		check("with who, what and which kind", e.player == 0 and e.uid == bench and e.target == "usable" and e.shift == 0, tostring(e.player) .. " " .. tostring(e.uid) .. " " .. tostring(e.target))
		check("a JavaScript mod hears it too", heard ~= nil and heard.uid == bench, heard and heard.uid)
		local px, py = sam_get_position(sam_get_player_uid(0))
		sam_set_position(bench, px + 3 * dir[1], py + 3 * dir[2])
	end, 30 },
	{ use, 40 },
	{ function()
		check("out of reach, nothing fires", #used == 0, #used)
		local px, py = sam_get_position(sam_get_player_uid(0))
		sam_set_position(bench, px + dir[1], py + dir[2])
		sam_set_usable(bench)
	end, 30 },
	{ use, 40 },
	{ function()
		check("taken back, nothing fires", #used == 0, #used)
		sam_fire_hook("usabletest:please", { uid = bench })
	end, 30 },
	{ use, 40 },
	{ function()
		check("set again from JavaScript, it works again", #used == 1 and heard ~= nil and heard.set == 1, #used)
		sam_remove_entity(bench)
		local px, py = sam_get_position(sam_get_player_uid(0))
		keeper = sam_spawn_monster(px + dir[1], py + dir[2], "shopkeeper")
		check("a shopkeeper stands there, and can be made usable at once", keeper ~= nil and sam_set_usable(keeper, "Ask about the quest") == true, keeper)
		stand = { px + dir[1], py + dir[2] }
	end, 60 },
	{ use, 60 },
	{ function()
		check("Use on the shopkeeper asks the mod", #used == 1 and used[1].uid == keeper and used[1].target == "usable", #used)
		check("and does not open the shop", shopOpened ~= true, shopOpened)
		sam_log(string.format("USABLE RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end },
}

function on_event(e)
	if e.name == "game.on_game_start" and stage == 0 then stage, wait = 1, 60
	elseif e.name == "player.on_use_entity" then used[#used + 1] = { player = e.player, uid = e.uid, target = e.target, shift = e.shift }
	elseif e.name == "usabletest:heard" then heard = { uid = e.uid, set = e.set }
	elseif e.name == "player.on_shop_entered" then shopOpened = true end
end

function on_tick()
	if stand then sam_set_position(keeper, stand[1], stand[2]) end
	if stage == 0 or not wait or not stages[stage] then return end
	wait = wait - 1
	if wait > 0 then return end
	local s = stages[stage]
	stage, wait = stage + 1, s[2]
	s[1]()
end
