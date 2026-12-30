-- Party Carry Test: party members carrying the run on, unattended.
--
--   tools/run_mod_test.sh PartyCarryTest   ->  PASS, exit code 0
--
-- Every player is brought down while carry_on members stand, so the run must go on. If it ends
-- instead (game.on_game_end), that is a defect in carrying the run, and the test fails.
--
-- Part 1, breaking off a fight:
--   Ash fights a monster it cannot hurt (sam_set_damage_immune). After 10 s without landing a hit
--   it must break off and head for the exit.
--   Birch, far away, fights a normal 400 HP monster. Its hits land, so it must stay in the fight.
-- Both members are made immune themselves, only so that nothing kills them during the test.
--
-- Part 2, no exit in reach (runs first, while the player still stands, then alongside part 1):
--   Elm and Cedar are each walled into a one-tile cell. With the player standing, Elm must stay
--   put for 25 s. Once the run is carried, Elm (move_to_exit by default) must be moved to the exit
--   after 20 s with no exit in reach; Cedar (move_to_exit = false) must still be in its cell at 25 s.
--
-- Part 3, a member waiting to come back and the floor's save (after part 1):
--   Ash is killed (respawn on) and the party is sent down. The player stands up there, so Ash must
--   already be back when game.on_level_entered fires, which is before the floor's save. Then the
--   player and Ash are brought down again and the player's revive is refused: the player's body is
--   only taken down after the floor is set up, so Ash must be back on that floor too while the
--   player stays down. A member that still cannot be placed is written into the save with its
--   leader's followers; no script can make that happen (a crowd does not: creatures placed while a
--   floor is set up do not block each other yet) or load a save, so that part is checked by hand.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local TPS = 50
local phase, tick = nil, 0
local gameEnded = false
local ash, birch, ashFoe, birchFoe, birchFoeHp
local ash11
local birchLetGo   -- the first second Birch was seen without its living foe as its target
local ashHeld, ashLongestHold = 0, 0   -- from 11 s: ticks in a row Ash has had its foe as target, and the most
local elm, cedar, elmCell, cedarCell   -- part 2: the walled-in members and their cells { x, y }
local refuseRevive = false   -- part 3: the player is kept dead on the next floor load
local entered = nil          -- part 3: { fallen, ash, hp } seen when game.on_level_entered fired

local function tilePos(uid)
	local x, y = sam_get_position_precise(uid)
	if not x then return nil end
	return x / 16, y / 16
end
local function dist(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function apart(a, b)
	local ax, ay = tilePos(a)
	local bx, by = tilePos(b)
	if not ax or not bx then return 999 end
	return dist(ax, ay, bx, by)
end

-- A monster (a new one by name, or an existing one by uid) on a free tile beside the member, on the side away from the exit, so that it does
-- not stand in the member's way out.
local function foeBeside(member, name)
	local mx, my = sam_get_position(member)
	if not mx then return nil end
	local ex, ey = sam_get_exit_position()
	local around = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }
	if ex then
		table.sort(around, function(p, q) return dist(mx + p[1], my + p[2], ex, ey) > dist(mx + q[1], my + q[2], ex, ey) end)
	end
	for _, d in ipairs(around) do
		if type(name) == "number" then   -- an existing monster: move it there
			if sam_can_stand(name, mx + d[1], my + d[2]) and sam_set_position(name, mx + d[1], my + d[2]) then return name end
		else
			local uid = sam_spawn_monster(mx + d[1], my + d[2], name)
			if uid then return uid end
		end
	end
	return nil
end

-- A tile in the open: it and all eight around it are floor.
local function isOpen(x, y)
	local t = sam_get_tile(x, y)
	return t and t.walkable and not t.solid
end
local function inTheOpen(x, y)
	for dx = -1, 1 do for dy = -1, 1 do if not isOpen(x + dx, y + dy) then return false end end end
	return true
end
-- The open tile nearest (fx, fy) at least `min` tiles from each { x, y, min } in `away`, where
-- `uid` can stand.
local function openTile(uid, fx, fy, away)
	local best, bx, by = nil, nil, nil
	for dx = -30, 30 do
		for dy = -30, 30 do
			local x, y = fx + dx, fy + dy
			local ok = inTheOpen(x, y)
			for _, a in ipairs(away) do ok = ok and dist(x, y, a[1], a[2]) >= a[3] end
			if ok and sam_can_stand(uid, x, y) then
				local d = dist(x, y, fx, fy)
				if not best or d < best then best, bx, by = d, x, y end
			end
		end
	end
	return bx, by
end

-- Part 2: Elm and Cedar, each walled into a one-tile cell near the player, far from the exit.
local function wallIn(uid, x, y, wall)
	for dx = -1, 1 do for dy = -1, 1 do
		if dx ~= 0 or dy ~= 0 then sam_set_tile(x + dx, y + dy, 1, wall) end
	end end
	for dx = -1, 1 do for dy = -1, 1 do
		local t = sam_get_tile(x + dx, y + dy)
		if (dx ~= 0 or dy ~= 0) and not (t and t.solid) then return false end
	end end
	return sam_set_position(uid, x, y) == true
end

local function setupWalled()
	elm = sam_party_spawn(0, { name = "Elm", class = "warrior", carry_on = true })
	cedar = sam_party_spawn(0, { name = "Cedar", class = "warrior", carry_on = true, move_to_exit = false })
	check("two walled-in members spawn", elm ~= nil and cedar ~= nil, tostring(elm) .. " " .. tostring(cedar))
	if not (elm and cedar) then return false end
	sam_set_damage_immune(elm, true)
	sam_set_damage_immune(cedar, true)
	sam_set_damage_immune(sam_get_player_uid(0), true)   -- nothing may end the player's 25 s early
	local px, py = sam_get_position(sam_get_player_uid(0))
	local ex, ey = sam_get_exit_position()
	local wall
	for dx = -15, 15 do for dy = -15, 15 do
		local t = sam_get_tile(px + dx, py + dy)
		if not wall and t and t.wall and t.wall ~= 0 then wall = t.wall end
	end end
	local ax, ay = openTile(elm, px, py, { { px, py, 3 }, { ex or px, ey or py, 10 } })
	local bx, by
	if ax then bx, by = openTile(cedar, px, py, { { px, py, 3 }, { ex or px, ey or py, 10 }, { ax, ay, 3 } }) end
	local ok = ex and wall and ax and bx and wallIn(elm, ax, ay, wall) and wallIn(cedar, bx, by, wall)
	check("each walled into a cell", ok, string.format("exit %s,%s wall %s Elm %s,%s Cedar %s,%s",
		tostring(ex), tostring(ey), tostring(wall), tostring(ax), tostring(ay), tostring(bx), tostring(by)))
	if not ok then return false end
	elmCell, cedarCell = { ax, ay }, { bx, by }
	local ei, ci = sam_party_get_info(elm), sam_party_get_info(cedar)
	check("get_info reports it", ei and ei.move_to_exit == true and ci and ci.move_to_exit == false,
		tostring(ei and ei.move_to_exit) .. " " .. tostring(ci and ci.move_to_exit))
	return true
end
local function inCell(uid, cell)
	local x, y = sam_get_position(uid)
	return x == cell[1] and y == cell[2], tostring(x) .. "," .. tostring(y)
end

-- Part 1's members are spawned after part 2's. The order matters: a member thinks once a second
-- on a beat set by its uid, and with Ash spawned after Elm and Cedar its beat used to let the
-- foe pull it back into the fight it had broken off (the case this order keeps tested).
local function spawnPart1()
	ash = sam_party_spawn(0, { name = "Ash", class = "warrior", carry_on = true })
	birch = sam_party_spawn(0, { name = "Birch", class = "warrior", carry_on = true })
	check("two carry_on members spawn", ash ~= nil and birch ~= nil, tostring(ash) .. " " .. tostring(birch))
	if not (ash and birch) then return false end
	sam_set_damage_immune(ash, true)
	sam_set_damage_immune(birch, true)
	return true
end

local function setup()
	local ex, ey = sam_get_exit_position()
	check("the floor has an exit", ex ~= nil, tostring(ex) .. "," .. tostring(ey))
	if not ex then return false end
	-- Each in the open, 6 tiles or more from the exit but as near it as that allows (a member only
	-- plans a path so long); the two 8 or more apart, so neither walks into the other's fight
	local ax, ay = openTile(ash, ex, ey, { { ex, ey, 6 } })
	check("an open tile for Ash", ax ~= nil and sam_set_position(ash, ax, ay) == true, tostring(ax) .. "," .. tostring(ay))
	local bx, by
	if ax then bx, by = openTile(birch, ex, ey, { { ex, ey, 6 }, { ax, ay, 8 } }) end
	check("and one for Birch", bx ~= nil and sam_set_position(birch, bx, by) == true, tostring(bx) .. "," .. tostring(by))
	if not (ax and bx) then return false end

	ashFoe = foeBeside(ash, "skeleton")
	birchFoe = foeBeside(birch, "skeleton")
	check("a monster beside each", ashFoe ~= nil and birchFoe ~= nil, tostring(ashFoe) .. " " .. tostring(birchFoe))
	if not (ashFoe and birchFoe) then return false end
	sam_set_damage_immune(ashFoe, true)   -- Ash cannot win this one
	sam_set_monster_stat(birchFoe, "MAXHP", 400)
	sam_set_monster_stat(birchFoe, "HP", 400)
	birchFoeHp = sam_get_monster_stat(birchFoe, "HP")
	-- each pair is told to fight: being beside each other alone did not always start one
	for _, pair in ipairs({ { ash, ashFoe }, { birch, birchFoe } }) do
		sam_set_monster_target_uid(pair[1], pair[2], true)
		sam_set_monster_target_uid(pair[2], pair[1], true)
	end

	-- A warrior's INT (-2) is too low for a monster to open a door, so a member could not get
	-- through one on its own way out: the doors are opened, as that is not what part 1 tests.
	for _, d in ipairs(sam_find_entities(ex, ey, 40, "door") or {}) do sam_set_door(d, true) end
	sam_set_damage_immune(sam_get_player_uid(0), false)
	sam_set_stat(0, "HP", 0)   -- every player down: the members carry the run on
	return true
end

local function finish()
	sam_log(string.format("PARTY CARRY RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
	phase = "done"
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and phase == nil then
		phase, tick = "start", 0
	elseif e.name == "game.on_game_end" then
		gameEnded = true
	elseif e.name == "player.on_before_revive" and refuseRevive then
		return false
	elseif e.name == "game.on_level_entered" and e.player == 0 and phase and phase:sub(1, 4) == "down" then
		local ash = nil
		for _, m in ipairs(sam_party_list() or {}) do if m.name == "Ash" then ash = m.uid end end
		entered = { fallen = #(sam_party_fallen() or {}), ash = ash, hp = sam_get_stat(0, "HP"), at = tick }
	end
end

-- Part 3: Ash dies (respawn on); its death is handled on its next think, so the trip down waits for it.
local nextDown
local function killAsh(next)
	sam_set_damage_immune(ash, false)
	sam_kill_monster(ash)
	nextDown, phase, tick = next, "dying", 0
end
local function sendDown()
	local waiting = sam_party_fallen() or {}
	check(nextDown == "down1" and "Ash waits to come back" or "and waits again", #waiting == 1 and waiting[1].name == "Ash",
		#waiting .. " waiting")
	entered = nil
	if #waiting ~= 1 or not sam_travel_to_level(sam_get_floor() + 1) then finish() return end
	phase, tick = nextDown, 0
end

function on_tick()
	if phase == nil or phase == "done" then return end
	tick = tick + 1
	if phase == "start" then
		if tick < TPS then return end
		if setupWalled() and spawnPart1() then phase, tick = "stand", 0 else finish() end
		return
	end
	if phase == "dying" then
		if tick >= TPS then sendDown() end
		return
	end
	if phase == "down1" or phase == "down2" then
		if not entered then
			if tick > 15 * TPS then check("the party reaches the next floor", false, "no game.on_level_entered in 15 s") finish() end
			return
		end
		if phase == "down1" then
			check("no member is left waiting before the floor's save", entered.fallen == 0 and entered.ash ~= nil,
				entered.fallen .. " waiting, Ash " .. tostring(entered.ash))
			if not entered.ash then finish() return end
			-- again with the player kept dead
			ash = entered.ash
			sam_set_damage_immune(sam_get_player_uid(0), false)
			sam_set_stat(0, "HP", 0)
			refuseRevive = true
			killAsh("down2")
		else
			if tick < entered.at + TPS then return end   -- the body is taken down after the floor is set up
			local hp, ghost = sam_get_stat(0, "HP"), sam_is_ghost(0)
			check("and none with the player kept dead", entered.fallen == 0 and entered.ash ~= nil and entered.hp <= 0 and hp <= 0,
				string.format("%d waiting, Ash %s, player hp %s on arrival and %s a second later, ghost %s",
					entered.fallen, tostring(entered.ash), tostring(entered.hp), tostring(hp), tostring(ghost)))
			finish()
		end
		return
	end
	if phase == "stand" then   -- part 2: the player stands; Elm must not be moved
		if tick < 25 * TPS then return end
		local stayed, at = inCell(elm, elmCell)
		check("no move while a player stands", stayed and sam_get_stat(0, "HP") > 0, at .. ", player hp " .. tostring(sam_get_stat(0, "HP")))
		if setup() then phase, tick = "fight", 0 else finish() end
		return
	end

	-- phase "fight": t counts from the moment every player went down
	if gameEnded then
		sam_log("carry did not start: the run ended with carry_on members standing")
		check("the run is carried on", false, "game.on_game_end fired")
		finish()
		return
	end
	-- the clock is checked once a second; a member that broke off lets go of its target then,
	-- if only until the foe's next blow, so Birch is watched on every tick
	local birchFoeAlive = sam_get_monster_stat(birchFoe, "HP") > 0
	if tick >= 2 * TPS and tick <= 12 * TPS and not birchLetGo and birchFoeAlive and sam_get_monster_target_uid(birch) ~= birchFoe then
		birchLetGo = tick / TPS
	end
	-- once broken off, Ash must stay broken off: its foe may grab it again between checks, but
	-- not hold it for a fresh 10 s
	if tick >= 11 * TPS and tick <= 30 * TPS then
		ashHeld = sam_get_monster_target_uid(ash) == ashFoe and ashHeld + 1 or 0
		if ashHeld > ashLongestHold then ashLongestHold = ashHeld end
	end
	if tick == 2 * TPS then
		check("the run is carried on", sam_get_stat(0, "HP") <= 0 and sam_party_is_member(ash) and sam_party_is_member(birch),
			"player hp " .. tostring(sam_get_stat(0, "HP")))
	elseif tick == 5 * TPS then
		check("Ash is in its fight", sam_get_monster_target_uid(ash) == ashFoe and apart(ash, ashFoe) <= 1.6,
			string.format("target %s, %.2f tiles away", tostring(sam_get_monster_target_uid(ash)), apart(ash, ashFoe)))
	elseif tick == 11 * TPS then
		ash11 = { tilePos(ash) }
	elseif tick == 12 * TPS then
		local hp = sam_get_monster_stat(birchFoe, "HP")
		local target = sam_get_monster_target_uid(birch)
		local stayed = birchFoeAlive and target == birchFoe and apart(birch, birchFoe) <= 1.6
		check("a landed hit resets the clock", not birchLetGo and (stayed or not birchFoeAlive) and hp < birchFoeHp,
			string.format("let go at %s s, target %s, %.2f tiles from its foe, foe hp %s of %s", tostring(birchLetGo), tostring(target),
				apart(birch, birchFoe), tostring(hp), tostring(birchFoeHp)))
	elseif tick == 16 * TPS then
		local ex, ey = sam_get_exit_position()
		local x, y = tilePos(ash)
		local gained = (ex and x and ash11[1]) and (dist(ash11[1], ash11[2], ex, ey) - dist(x, y, ex, ey)) or -999
		check("it breaks off after 10 s without a hit", gained >= 2,
			string.format("%.2f tiles nearer the exit between 11 s and 16 s", gained))
		-- Ash gets clear of its foe for a while (the foe held still), then the foe catches up
		sam_clear_monster_target(ashFoe, true)
		sam_apply_monster_effect(ashFoe, "PARALYZED", 5 * TPS)
	elseif tick == 22 * TPS then
		local ex, ey = sam_get_exit_position()
		local x, y = sam_get_position(elm)
		check("no exit in reach: moved after 20 s", ex and x and math.abs(x - ex) <= 1 and math.abs(y - ey) <= 1,
			string.format("Elm at %s,%s, exit at %s,%s", tostring(x), tostring(y), tostring(ex), tostring(ey)))
	elseif tick == 25 * TPS then
		local stayed, at = inCell(cedar, cedarCell)
		check("the option can turn it off", stayed, at)
	elseif tick == 21 * TPS then
		local caught = foeBeside(ash, ashFoe) == ashFoe
		sam_set_monster_target_uid(ashFoe, ash, true)
		sam_set_monster_target_uid(ash, ashFoe, true)
		check("its foe catches up with it", caught, apart(ash, ashFoe))
	elseif tick == 30 * TPS then
		check("and does not go back to that fight", ashLongestHold < 3 * TPS,
			string.format("held its foe at most %.2f s in a row between 11 s and 30 s", ashLongestHold / TPS))
		killAsh("down1")
	end
end
