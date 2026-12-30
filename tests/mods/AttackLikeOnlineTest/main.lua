-- Attack Like Online Test: the JOINER shoots a mod's bow and cracks a mod's whip ("attack_like"). Does it hit on the host,
-- and does each machine see the other player's weapon move?
--   tests/tools/run_mp_test.sh <host folder> <joiner folder> 57175 AttackLikeOnlineTest
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local function wait(n, ready) for _ = 1, n do coroutine.yield(); if ready and ready() then return true end end return not ready end

local X, Y
local R = 6
local function room()
	local l = sam_get_level_info()
	X, Y = l.width // 2, l.height // 2
	local under = sam_get_tile(sam_get_position(sam_get_player_uid(0)))
	for _, uid in ipairs(sam_find_entities(X, Y, 40, "monster")) do sam_remove_entity(uid) end
	for x = X - R - 1, X + R + 1 do for y = Y - R - 1, Y + R + 1 do
		local edge = math.abs(x - X) > R or math.abs(y - Y) > R
		sam_set_tile(x, y, 0, under.floor); sam_set_tile(x, y, 2, under.ceiling)
		sam_set_tile(x, y, 1, edge and under.floor or 0)
	end end
end
local function target(x, y)
	local uid = sam_spawn_monster(x, y, "goblin")
	sam_set_monster_stat(uid, "MAXHP", 5000); sam_set_monster_stat(uid, "HP", 5000)
	sam_apply_monster_effect(uid, "PARALYZED", 3000)
	sam_set_position(uid, x, y)
	return uid
end
local function hold(player, name)
	local function mine() for _, it in ipairs(sam_get_inventory(player) or {}) do if it.name:lower() == name:lower() then return it end end end
	sam_grant_item(player, name, 0, 4)
	if not wait(400, mine) then return false end
	sam_equip_item(mine().uid)
	return wait(400, function() return mine() and mine().equipped end)
end

-- Every model a player's weapon showed on this machine. on_tick runs on the host only, so the joiner looks when it is told to.
local shown = {}
local function look(player)
	local uid = sam_get_player_uid(player)
	local limb = uid and sam_get_limb(uid, "weapon")
	if limb and limb.visible then shown[limb.model and limb.model:match("([%w_]+)%.vox") or tostring(limb.sprite)] = true end
end
local function names(t) local n = {}; for k in pairs(t or {}) do n[#n + 1] = k end; table.sort(n); return table.concat(n, " ") end
local theirs

-- A player holds Attack; what the target lost, and what the host and the joiner saw of the weapon.
local function attack(player, foe, ticks)
	sam_set_monster_stat(foe, "HP", 5000)
	shown, theirs = {}, nil
	sam_send_packet(J, "forget", ""); wait(30)
	sam_hold_input(player, "Attack")
	for t = 1, ticks + 120 do
		if t == ticks then sam_release_input(player, "Attack") end
		look(player)
		if t % 3 == 0 then sam_send_packet(J, "look", tostring(player)) end
		wait(1)
	end
	sam_send_packet(J, "tell", ""); wait(400, function() return theirs end)
	return 5000 - sam_get_hp(foe), names(shown), tostring(theirs)
end

local function run()
	room()
	for p = 0, 1 do sam_set_damage_immune(sam_get_player_uid(p), true) end
	sam_set_position(sam_get_player_uid(J), X - 3, Y); sam_set_position(sam_get_player_uid(0), X - 3, Y + 3); wait(60)
	sam_set_facing(J, 0); sam_set_facing(0, 0)
	local far, hostFar = target(X + 2, Y), target(X + 2, Y + 3)
	check("both hold the bow", hold(J, "attackonline:bow") and hold(0, "attackonline:bow"))
	wait(60)
	local lost, here, there = attack(J, far, 200)
	check("the joiner's bow hits five tiles away", lost > 0, lost)
	check("the host sees the joiner's bow", here:find("bow", 1, true) ~= nil and there:find("bow", 1, true) ~= nil, here .. " | " .. there)
	lost, here, there = attack(0, hostFar, 200)
	check("the host's bow hits five tiles away", lost > 0, lost)
	check("the joiner sees the host's bow", here:find("bow", 1, true) ~= nil and there == here, here .. " | " .. there)

	local near = target(X - 1, Y)
	check("the joiner holds the whip", hold(J, "attackonline:whip")); wait(60)
	sam_set_position(sam_get_player_uid(J), X - 3, Y); wait(30); sam_set_facing(J, 0)
	lost, here, there = attack(J, near, 200)   -- only a swing that was wound up shows it
	check("the joiner's whip reaches two tiles", lost > 0, lost)
	check("both machines see it crack", here == "whip whip_crack" and there == here, here .. " | " .. there)
	sam_log(string.format("ATTACK LIKE ONLINE RESULT: %d passed, %d FAILED", pass, fail))
	sam_send_packet(J, "over", ""); wait(50)
	sam_test_done(pass, fail)
end

local co
function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "forget" then shown = {}
		elseif e.tag == "look" then look(tonumber(e.payload))
		elseif e.tag == "tell" then sam_send_packet(0, "told", names(shown))
		elseif e.tag == "told" then theirs = e.payload
		elseif e.tag == "over" then sam_test_done(1, 0) end   -- the verdict is the host's
	elseif sam_is_host() and e.name == "game.on_game_start" and not co then
		co = coroutine.create(function() wait(100); run() end)
	end
end
function on_tick()
	if not co or coroutine.status(co) == "dead" then return end
	local ok, why = coroutine.resume(co)
	if not ok then check("the test ran to its end", false, why); sam_test_done(pass, fail) end
end
