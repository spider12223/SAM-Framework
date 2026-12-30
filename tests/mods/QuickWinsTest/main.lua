-- QuickWinsTest: a race's "recruits" list, checked in the running game.
--
--   tools/run_mod_test.sh QuickWinsTest --race quickwins:ratkin --class rogue --keep-log <file>
--   bash QuickWinsTest/check_log.sh <file>
--
-- This script covers what the engine can be ASKED while it runs: the Ratkin is human-bodied, and
-- vanilla makes rats and spiders its ENEMIES. "recruits" must turn a listed type into an ALLY
-- (sam_is_friend / sam_is_enemy ask the engine's own checkFriend and checkEnemy), a type listed under
-- recruits AND enemies must stay an enemy, and a type nobody listed must be left as vanilla has it.
-- Pressing Use on a monster cannot be done from a script, so the recruit itself (and the Leadership
-- cap, and Legendary Leadership) needs a person: stand next to a rat as the Ratkin and press Use.
--
-- THE REST is read from the log by check_log.sh: spell icons (found / missing / escaping), a spell's
-- school and learn_requirements as the game took them, the on-hit line a weapon's tooltip gets, and
-- the warnings a race gets for a recruits entry that can never be a follower.
--
-- BY HAND (not automated, there is no script call that reads a book): start a game as the Ratkin,
-- type  /sam_give quickwins:book_gated  and  /sam_give quickwins:book_open  and read each. The open
-- book teaches "Open Bolt"; the gated one must refuse with "You need 99 Charisma to learn Gated Bolt".

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local me, px, py
local spawned = {}
local function spawnNear(name)
	for r = 2, 6 do
		for dx = -r, r do for dy = -r, r do
			if (math.abs(dx) == r or math.abs(dy) == r) and sam_is_spawnable(px + dx, py + dy) then
				local uid = sam_spawn_monster(px + dx, py + dy, name)
				if uid then spawned[#spawned + 1] = uid; return uid end
			end
		end end
	end
	return nil
end

local function finish()
	for _, uid in ipairs(spawned) do sam_remove_entity(uid) end
	sam_log(string.format("QUICKWINS RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function startChecks()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)
	local who = sam_get_race(0)
	check("playing as a recruits race (use --race quickwins:ratkin or --race quickwins:skelkin)",
		who == "quickwins:ratkin" or who == "quickwins:skelkin", tostring(who))

	local rat, spider = spawnNear("rat"), spawnNear("spider")
	local goblin, troll = spawnNear("goblin"), spawnNear("troll")
	check("a rat, a spider, a goblin and a troll to ask", rat and spider and goblin and troll,
		tostring(rat) .. " " .. tostring(spider) .. " " .. tostring(goblin) .. " " .. tostring(troll))
	if not (rat and spider and goblin and troll) then finish(); return end

	-- A human body's vanilla relation to a rat is hostile; only the recruits list can make it a friend.
	check("RECRUITS: a rat is my friend", sam_is_friend(me, rat) == true, tostring(sam_is_friend(me, rat)))
	check("RECRUITS: and I am the rat's friend", sam_is_friend(rat, me) == true, tostring(sam_is_friend(rat, me)))
	check("RECRUITS: a rat is not my enemy", sam_is_enemy(rat, me) == false, tostring(sam_is_enemy(rat, me)))
	check("RECRUITS: a spider is my friend", sam_is_friend(me, spider) == true, tostring(sam_is_friend(me, spider)))
	check("RECRUITS: a spider is not my enemy", sam_is_enemy(spider, me) == false, tostring(sam_is_enemy(spider, me)))

	-- Listed under recruits AND enemies: the enemy list wins, and the type is taken off recruits.
	check("ENEMIES BEATS RECRUITS: the goblin is my enemy", sam_is_enemy(goblin, me) == true, tostring(sam_is_enemy(goblin, me)))
	check("ENEMIES BEATS RECRUITS: and not my friend", sam_is_friend(me, goblin) == false, tostring(sam_is_friend(me, goblin)))

	-- The control: a type nobody listed is as vanilla has it.
	check("CONTROL: a troll is not my friend", sam_is_friend(me, troll) == false, tostring(sam_is_friend(me, troll)))
	finish()
end

local startIn = nil
function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then startIn = 50 end
end

function on_tick(e)
	if startIn then
		startIn = startIn - 1
		if startIn == 0 then startIn = nil; startChecks() end
	end
end
