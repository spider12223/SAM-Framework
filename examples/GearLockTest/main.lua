-- Gear Lock Test: an ally keeps a locked slot's item, unattended.
--
--   tools/run_mod_test.sh GearLockTest   ->  PASS, exit code 0
--
--   1. B and C follow player 0 and each wear a leather helm (given, then equipped);
--   2. the refusals; B's helmet slot is locked, C's is not; an iron helm lands next to each;
--   3. ten seconds later C has swapped (the control) and B has not; unlock, and unequip, clear the lock;
--   4. a second helm equipped over a locked one keeps the slot locked, and so does the first one put back;
--   5. down one floor: B's slot is still locked, C's still is not; an iron helm dropped next to B is not swapped in
--      (the lock flag travels with the item, so this passes even without the per-tick reapply, which only
--      matters after a load); emptying B's slot drops its lock;
--   6. none of six freshly spawned monsters' own gear reads as locked (the locked field only: the engine flag fix
--      is proved by running the engine, not by this check).
--
-- The floor change needs a longer watchdog: tools/run_mod_test.sh GearLockTest --timeout 300

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local b, c, wild
local helms = {}            -- three leather helm uids, from player 0's backpack
local done = {}             -- by ticket
local waiting = {}          -- tickets the current stage waits for
local stage, ticksLeft = 0, nil
local waitLevel = false     -- floorChange waits for player 0 to arrive
local spawned = {}

local function worn(uid) local inv = sam_monster_get_inventory(uid); return inv and inv.worn.helmet or {} end
local function lock(uid, on) return sam_monster_lock_slot(uid, "helmet", on) or {} end
local function spawnNear(name, far)
	local px, py = sam_get_position(sam_get_player_uid(0))
	local r = far and 5 or 3
	for _, d in ipairs({ { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r }, { r, r }, { -r, -r }, { r, -r }, { -r, r } }) do
		local uid = sam_spawn_monster(px + d[1], py + d[2], name)
		if uid then return uid end
	end
end
local function give(ally, uid)
	local r = sam_give_item_to_ally(0, ally, uid, 0)
	if r and r.ticket then waiting[#waiting + 1] = r.ticket end
	return r
end

local function setup()
	b, c, wild = spawnNear("human"), spawnNear("human"), spawnNear("goblin", true)
	check("three monsters spawn", b and c and wild, tostring(b) .. " " .. tostring(c) .. " " .. tostring(wild))
	check("B and C follow player 0", sam_make_follower(0, b) == true and sam_make_follower(0, c) == true)
	for _ = 1, 3 do sam_grant_item(0, "LEATHER_HELM") end
	for _, it in ipairs(sam_get_inventory(0) or {}) do
		if it.name == "leather_helm" and not it.equipped then helms[#helms + 1] = it.uid end
	end
	check("three leather helms in the backpack", #helms >= 3, #helms)
	check("one handed to B", (give(b, helms[1]) or {}).ok == true)
	check("one handed to C", (give(c, helms[3]) or {}).ok == true)
end

local function lockAndBait()
	-- The game sets a spawned human up on one of its first ticks (setup waits 50 for that): it gives
	-- it starting gear and, one time in ten, puts it to sleep. A sleeping monster never looks at the
	-- ground for items, so a sleeping C would never swap helms and the control would fail.
	for _, m in ipairs({ b, c }) do sam_remove_monster_effect(m, "ASLEEP") end
	check("B and C are awake", not sam_monster_has_effect(b, "ASLEEP") and not sam_monster_has_effect(c, "ASLEEP"))
	check("B wears its helm", (sam_monster_equip_item(b, "helmet", helms[1]) or {}).ok == true and worn(b).uid == helms[1])
	check("C wears its helm", (sam_monster_equip_item(c, "helmet", helms[3]) or {}).ok == true and worn(c).uid == helms[3])
	check("a fresh item reads unlocked", worn(b).locked == false and worn(c).locked == false, tostring(worn(b).locked))
	check("lock a wild monster: no_ally", lock(wild, true).reason == "no_ally", lock(wild, true).reason)
	sam_kill_monster(wild)   -- left alive it fights B and C through the ten-second wait below
	check("lock a player: no_monster", lock(sam_get_player_uid(0), true).reason == "no_monster")
	check("a slot that does not exist: bad_slot", (sam_monster_lock_slot(b, "hat", true) or {}).reason == "bad_slot")
	local bInv, empty = sam_monster_get_inventory(b) or {}, nil   -- its starting gear varies: find a free slot
	for _, s in ipairs({ "shoes", "gloves", "cloak", "amulet", "ring", "mask" }) do
		if not (bInv.worn and bInv.worn[s]) then empty = s; break end
	end
	check("an empty slot: empty_slot", empty and (sam_monster_lock_slot(b, empty, true) or {}).reason == "empty_slot", empty)
	check("lock B's helmet", lock(b, true).ok == true and worn(b).locked == true, tostring(worn(b).locked))
	check("locking twice is fine", lock(b, true).ok == true)
	check("C stays unlocked", worn(c).locked == false)
	for _, m in ipairs({ b, c }) do
		local x, y = sam_get_position(m)
		check("an iron helm next to " .. m, sam_spawn_item(x, y, "IRON_HELM") ~= nil, x .. "," .. y)
	end
end

local function verdict()
	check("CONTROL: unlocked C swapped to the iron helm", worn(c).name == "iron_helm", worn(c).name)
	check("locked B still wears the same leather helm", worn(b).uid == helms[1], worn(b).name)
	-- everything below runs in this one tick, so B is never unlocked while a tick passes near the iron helm
	check("unlock works", lock(b, false).ok == true and worn(b).locked == false)
	lock(b, true)
	check("unequip is allowed on a locked slot", (sam_monster_unequip_to_inventory(b, "helmet") or {}).ok == true)
	sam_monster_equip_item(b, "helmet", helms[1])
	check("unequip clears the lock", worn(b).uid == helms[1] and worn(b).locked == false, tostring(worn(b).locked))
	lock(b, true)
	check("the second helm handed to B", (give(b, helms[2]) or {}).ok == true)
end

local function replaced()
	check("B still has the first helm on, locked", worn(b).uid == helms[1] and worn(b).locked == true)
	check("a new helm equipped over a locked one", (sam_monster_equip_item(b, "helmet", helms[2]) or {}).ok == true)
	check("equipping into a locked slot keeps the lock", worn(b).uid == helms[2] and worn(b).locked == true, tostring(worn(b).locked))
	sam_monster_equip_item(b, "helmet", helms[1])
	check("re-equipping the first helm keeps the slot locked", worn(b).uid == helms[1] and worn(b).locked == true, tostring(worn(b).locked))
end

local function floorChange()
	waitLevel = true
	sam_travel_to_level(1)
end

-- uids change on a floor change: find player 0's followers again
local function followersNow()
	local b2, c2
	for _, uid in ipairs(sam_get_nearby_entities(0, 20) or {}) do
		if sam_get_follower_leader(uid) == 0 then
			if worn(uid).name == "leather_helm" then b2 = uid else c2 = uid end
		end
	end
	return b2, c2
end

local function newFloor()
	local b2, c2 = followersNow()
	check("B and C came along", b2 ~= nil and c2 ~= nil, tostring(b2) .. " " .. tostring(c2))
	check("B's helmet slot is still locked on the new floor", worn(b2).locked == true, tostring(worn(b2).locked))
	check("C's slot is still unlocked", worn(c2).locked == false, tostring(worn(c2).name) .. " " .. tostring(worn(c2).locked))
	if b2 then
		-- the AI must still refuse the swap here (the flag came across with the item on the floor change)
		local x, y = sam_get_position(b2)
		check("an iron helm next to B on the new floor", sam_spawn_item(x, y, "IRON_HELM") ~= nil, x .. "," .. y)
	end
end

local function newFloorAfterBait()
	local b2 = followersNow()
	check("B keeps its locked helm on the new floor", b2 ~= nil and worn(b2).name == "leather_helm" and worn(b2).locked == true,
		tostring(b2 and worn(b2).name) .. " " .. tostring(b2 and worn(b2).locked))
	if b2 then
		local helm = worn(b2).uid
		sam_monster_unequip_to_inventory(b2, "helmet")
		check("emptying the slot drops its lock", (sam_monster_lock_slot(b2, "helmet", false) or {}).reason == "empty_slot")
		sam_monster_equip_item(b2, "helmet", helm)
		check("an item worn in a slot that lost its lock is unlocked", worn(b2).uid == helm and worn(b2).locked == false, tostring(worn(b2).locked))
	end
	for _, name in ipairs({ "human", "goblin", "human", "goblin", "skeleton", "human" }) do
		spawned[#spawned + 1] = spawnNear(name, true)
	end
end

local function noRandomLocks()
	local seen, locked = 0, 0
	for _, m in ipairs(spawned) do
		local inv = sam_monster_get_inventory(m)
		for _, it in pairs(inv and inv.worn or {}) do
			seen = seen + 1
			if it.locked ~= false then locked = locked + 1 end
		end
	end
	sam_log("worn items on fresh monsters: " .. seen .. ", read as locked by the game itself: " .. locked)
	check("no game-made item reads as locked (guards the locked field, i.e. the slot lock; the engine flag is proved by the engine build)", locked == 0 and seen > 0, seen .. " worn, " .. locked .. " locked")
	sam_log(string.format("GEAR LOCK RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

-- { stage function, ticks to wait after it (nil: wait for the transfers it started) }
local stages = { { setup, 50 }, { lockAndBait, 600 }, { verdict }, { replaced, 30 }, { floorChange }, { newFloor, 600 }, { newFloorAfterBait, 30 }, { noRandomLocks } }

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 and stage == 0 then
		stage, ticksLeft = 1, 50
	elseif e.name == "game.on_level_entered" and e.player == 0 and waitLevel then
		waitLevel, ticksLeft = false, 50
	elseif e.name == "item.on_ally_transfer_done" or e.name == "item.on_ally_transfer_failed" then
		done[e.ticket] = e
	end
end

local ticksRun = 0
function on_tick()
	ticksRun = ticksRun + 1
	if stage == 0 or not stages[stage] or waitLevel then return end
	if ticksRun > 4000 then
		check("the test finished in time", false, "stuck at stage " .. stage)
		stages = {}
		sam_log(string.format("GEAR LOCK RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
		return
	end
	if ticksLeft ~= nil then
		ticksLeft = ticksLeft - 1
		if ticksLeft > 0 then return end
		ticksLeft = nil
	end
	for _, t in ipairs(waiting) do if not done[t] then return end end
	waiting = {}
	local s = stages[stage]
	stage = stage + 1
	s[1]()
	ticksLeft = s[2]
end
