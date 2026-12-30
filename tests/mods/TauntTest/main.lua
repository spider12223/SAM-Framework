-- TauntTest: a human or shopkeeper who turns on a player of a custom race calls it by the race's own name
-- ("Foul Whiskerkin! En Guarde!"), not its body's ("Foul human!").
--
--   touch /tmp/tt.start
--   tools/run_mod_test.sh TauntTest --race taunttest:whiskerkin --class rogue --keep-log /tmp/tt.log
--   bash tests/TauntTest/check_log.sh /tmp/tt.log /tmp/tt.start
--
-- A taunt is a speech bubble, which a script cannot read, so the verdict is check_log.sh's: the game writes
-- every line it shows the player to its own log.txt too. This script sets the scene and checks it was set:
-- a human and a shopkeeper next to the player, each made to turn on the player with sam_set_monster_target
-- (the engine's own monsterAcquireAttackTarget, where the taunt is said). Each is paralysed straight after,
-- so neither lands a blow before the run ends.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local px, py
local usedTiles = {}

-- sam_is_spawnable ignores creatures, so each monster gets a tile of its own.
local function spawnNear(name)
	for r = 2, 6 do
		for dx = -r, r do for dy = -r, r do
			if math.abs(dx) == r or math.abs(dy) == r then
				local x, y = px + dx, py + dy
				local key = x .. "," .. y
				if not usedTiles[key] and sam_is_spawnable(x, y) then
					local uid = sam_spawn_monster(x, y, name)
					if uid then usedTiles[key] = true; return uid end
				end
			end
		end end
	end
	return nil
end

local function turnOn(name)
	local uid = spawnNear(name)
	check("a " .. name .. " was spawned near the player", uid ~= nil, uid)
	if not uid then return end
	local ok = sam_set_monster_target(uid, 0)
	local target = sam_get_monster_target(uid)
	sam_apply_monster_effect(uid, "PARALYZED", 3000)
	check("the " .. name .. " turned on the player", ok == true and target == 0, tostring(ok) .. ", target " .. tostring(target))
end

local function finish()
	sam_log(string.format("TAUNT RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function run()
	local me = sam_get_player_uid(0)
	if not me then check("a player body exists", false, "nil"); finish(); return end
	px, py = sam_get_position(me)
	turnOn("human")
	turnOn("shopkeeper")
	sam_set_timer("taunttest_finish", 25, finish)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then sam_set_timer("taunttest_run", 50, run) end
end
