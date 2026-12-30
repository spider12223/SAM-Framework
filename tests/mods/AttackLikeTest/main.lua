-- Attack Like Test: a mod's weapon with "attack_like" does what the vanilla weapon it names does.
--   tests/tools/run_mod_test.sh AttackLikeTest --probe hands
-- Each vanilla weapon and its twin from this mod do the same thing in the same room. The test build writes down,
-- tick by tick, what the weapon does in first person and on the body ("HANDS now watch"), and the two must match.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end

local me, X, Y
local packets, struck, hurt = {}, {}, 0
local function wait(n) for _ = 1, n do coroutine.yield() end end
local function packet(tag) packets[tag] = nil; for _ = 1, 400 do if packets[tag] then return packets[tag] end; coroutine.yield() end; return "" end

local function room()
	local l = sam_get_level_info()
	X, Y = math.floor(l.width / 2), math.floor(l.height / 2)
	local under = sam_get_tile(sam_get_position(me))
	for _, uid in ipairs(sam_find_entities(X, Y, 40)) do if uid ~= me then sam_remove_entity(uid) end end
	for x = X - 11, X + 11 do for y = Y - 5, Y + 5 do
		local edge = math.abs(x - X) == 11 or math.abs(y - Y) == 5
		sam_set_tile(x, y, 0, under.floor); sam_set_tile(x, y, 2, under.ceiling)
		sam_set_tile(x, y, 1, edge and under.floor or 0)
	end end
end
local function rat(x, y, kind)
	local uid = sam_spawn_monster(x, y, kind or "rat")
	sam_set_position(uid, x, y)   -- a spawn may land on the tile beside it
	sam_set_monster_stat(uid, "MAXHP", 5000); sam_set_monster_stat(uid, "HP", 5000)
	sam_apply_monster_effect(uid, "PARALYZED", 3000)
	return uid
end
local function clear() for _, uid in ipairs(sam_find_entities(X, Y, 40, "monster")) do if uid ~= me then sam_remove_entity(uid) end end end

local given = {}   -- item name -> its uid
local function give(name)
	if given[name] then return given[name] end
	local had = {}
	for _, it in ipairs(sam_get_inventory(0)) do had[it.uid] = true end
	sam_grant_item(0, name, 0, 4)
	wait(5)
	for _, it in ipairs(sam_get_inventory(0)) do if not had[it.uid] then given[name] = it.uid end end
	return given[name]
end
local function hold(name)
	for _, it in ipairs(sam_get_inventory(0)) do if it.equipped then sam_equip_item(it.uid, false) end end
	wait(10)
	local uid = give(name)
	check(name .. " goes in the hand", sam_equip_item(uid) == true, uid)
	wait(70)
	return uid
end

-- "attack": hold it, let go; "defend" the same with the other button. Returns the runs { what, how many ticks }.
local function watch(button, ticks, after, parry)
	sam_set_position(me, X, Y); sam_set_facing(0, 0)
	wait(15)
	struck = {}
	sam_log("HANDS now watch")
	wait(2)
	sam_hold_input(0, button)
	wait(ticks)
	if parry then sam_press_input(0, "Defend", 5); wait(20) end
	sam_release_input(0, button)
	wait(after)
	sam_log("HANDS watched")
	local runs, models, bolt = {}, {}, {}
	for look in packet("watched"):gmatch("([^;]+);") do
		local chop, model, shown, on, body = look:match("^(%-?%d+) (%-?%d+) (%S+) (%d) | (.+)$")
		if model == "985" then model = "986" end   -- the heavy crossbow's step in between, which a mod's model has no file for
		local what = chop .. " " .. model .. " " .. on .. " | " .. body
		models[shown], bolt[on] = true, true
		if #runs > 0 and runs[#runs][1] == what then runs[#runs][2] = runs[#runs][2] + 1 else runs[#runs + 1] = { what, 1 } end
	end
	local hit = {}
	for uid in pairs(struck) do hit[#hit + 1] = uid end
	return { runs = runs, models = models, bolt = bolt, hits = #hit }
end
local function same(a, b)
	if #a.runs ~= #b.runs then return false, #a.runs .. " steps and " .. #b.runs end
	for i, r in ipairs(a.runs) do
		if r[1] ~= b.runs[i][1] then return false, "step " .. i .. ": " .. r[1] .. " and " .. b.runs[i][1] end
		if math.abs(r[2] - b.runs[i][2]) > 2 then return false, "step " .. i .. " took " .. r[2] .. " and " .. b.runs[i][2] end
	end
	return #a.runs > 1, #a.runs .. " steps"
end
local function list(t) local n = {}; for k in pairs(t) do n[#n + 1] = k end; table.sort(n); return table.concat(n, " ") end

-- One button's worth of a vanilla weapon and its twin. "shows" is every model of the mod the twin must have shown.
local plain
local function twins(vanilla, mod, button, ticks, after, shows, parry)
	local a = (hold(vanilla) and watch(button, ticks, after, parry))
	local b = (hold(mod) and watch(button, ticks, after, parry))
	local ok, saw = same(a, b)
	check(mod .. " moves like " .. vanilla .. " (" .. button .. ")", ok, saw)
	check("...and hits as many", a.hits == b.hits, a.hits .. " " .. b.hits)
	if shows then check("...with its own models", list(b.models) == shows, list(b.models)) end
	return a, b
end

local function details(uid)
	sam_log("HANDS over item " .. uid); sam_log("HANDS wait"); sam_log("HANDS wait"); sam_log("HANDS look")
	return packet("look"):match("details=(.*)") or "?"
end

local function run()
	me = sam_get_player_uid(0)
	sam_set_damage_immune(me, true)
	room(); wait(20)
	sam_set_position(me, X, Y); wait(20)

	-- one next to the player on each side of the middle, one two tiles off
	local function melee() clear(); rat(X + 1, Y); rat(X + 1, Y + 1); rat(X + 1, Y - 1); wait(20) end
	local function far() clear(); rat(X + 2, Y); wait(20); return sam_get_position_precise(sam_find_entities(X, Y, 40, "monster")[1]) end
	local at = "models/attacklike/"

	melee()
	hold("attacklike:plain")
	plain = watch("Attack", 60, 60)
	twins("IRON_SPEAR", "attacklike:spear", "Attack", 60, 60, "-")
	twins("CLAYMORE_SWORD", "attacklike:claymore", "Attack", 150, 60, at .. "claymore.vox")
	local rapier = twins("RAPIER", "attacklike:rapier", "Attack", 60, 60, at .. "rapier.vox")
	check("a rapier is not a plain sword", same(plain, rapier) == false)
	local parry, parried = twins("RAPIER", "attacklike:rapier", "Attack", 40, 80, nil, true), 0
	for _, r in ipairs(parry.runs) do if r[1]:match("^21 ") then parried = parried + r[2] end end
	check("the rapier really parried", parried > 0, parried .. " ticks")
	twins("STEEL_FLAIL", "attacklike:flail", "Attack", 60, 80, at .. "flail.vox")

	local ratX = far()
	hold("attacklike:plain")
	local short = watch("Attack", 60, 60)
	local whip = twins("TOOL_WHIP", "attacklike:whip", "Attack", 60, 80, at .. "whip.vox " .. at .. "whip_crack.vox")
	check("a whip reaches where a sword does not", whip.hits == 1 and short.hits == 0, whip.hits .. " " .. short.hits .. ", " .. ratX - sam_get_position_precise(me) .. " away")

	-- bows: how long the string takes, and that something flies and lands
	clear(); local target = rat(X + 6, Y, "goblin"); wait(20)
	local function shot(vanilla, mod, ticks, shows)
		sam_set_monster_stat(target, "HP", 5000)
		local a, b = twins(vanilla, mod, "Attack", ticks, 60, shows)
		check("..." .. mod .. " hurts from afar", sam_get_hp(target) < 5000, sam_get_hp(target))
		return a, b
	end
	local bow = shot("LONGBOW", "attacklike:bow", 200, at .. "bow.vox " .. at .. "bow_drawn.vox")
	check("the bow is pulled back", #bow.runs > 2, #bow.runs)
	shot("CROSSBOW", "attacklike:crossbow", 120, "-")
	local heavy = shot("HEAVY_CROSSBOW", "attacklike:heavy", 260, at .. "heavy.vox " .. at .. "heavy_shot.vox")
	check("the bolt comes and goes", heavy.bolt["0"] and heavy.bolt["1"], list(heavy.bolt))

	-- what the player reads: the same lines, word for word
	clear()
	sam_open_window("inventory", 0); wait(40)
	for _, p in ipairs({ { "TOOL_WHIP", "whip" }, { "RAPIER", "rapier" }, { "LONGBOW", "bow" }, { "HEAVY_CROSSBOW", "heavy" }, { "STEEL_FLAIL", "flail" }, { "CLAYMORE_SWORD", "claymore" }, { "IRON_SPEAR", "spear" } }) do
		local a, b = details(give(p[1])), details(give("attacklike:" .. p[2]))
		local other = {}
		for part in (a .. "/<>/" .. b):gmatch("[^/]+") do if not (a:find(part, 1, true) and b:find(part, 1, true)) then other[#other + 1] = part end end
		check("the box says the same of " .. p[1], a == b and #a > 10, #a .. " letters; " .. table.concat(other, "/"))
	end
	local axe = details(give("attacklike:axelike"))
	check("its own weapon_skill wins", axe:find("Axe") ~= nil, axe)
	sam_open_window(nil, 0); wait(20)

	-- a word that is no weapon: the weapon still works, as a plain one
	melee()
	hold("attacklike:typo")
	local ok, saw = same(plain, watch("Attack", 60, 60))
	check("a mistake leaves a plain weapon", ok, saw)

	-- a creature shoots it
	clear()
	sam_set_damage_immune(me, false); sam_set_stat(0, "MAXHP", 5000); sam_set_stat(0, "HP", 5000)
	hurt = 0
	local archer = sam_spawn_monster(X + 7, Y, "attacklike:archer")
	sam_set_monster_target_uid(archer, me, true, true)
	for _ = 1, 1000 do if hurt > 0 then break end; coroutine.yield() end
	local x = sam_get_position(archer)
	check("a creature shoots it from afar", hurt > 0 and x and x - X >= 4, hurt .. " damage, " .. tostring(x and x - X) .. " tiles away")

	sam_log(string.format("ATTACK LIKE RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

local co
function on_event(e)
	if e.name == "on_packet" then packets[e.tag] = e.payload
	elseif e.name == "game.on_game_start" and not co then co = coroutine.create(function() wait(60); run() end)
	elseif e.name == "player.on_hit" then struck[e.target_uid] = true
	elseif e.name == "player.on_damage_taken" then hurt = hurt + e.damage end
end
function on_tick()
	if not co or coroutine.status(co) == "dead" then return end
	local ok, why = coroutine.resume(co)
	if not ok then check("the test ran to its end", false, why); sam_test_done(pass, fail) end
end
