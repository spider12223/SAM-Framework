-- MPTest: proves a S.A.M mod really works across two machines, not just on the host.
--
-- HOW TO RUN IT. Put this folder in mods/ on ONE install and start that install twice:
--   1. first copy: Play Game -> Host LAN Party (port 57165)
--   2. second copy, started with  barony.exe -windowed -size=1280x720
--      Play Game -> Join LAN Party -> 127.0.0.1
-- Then read sam_log.txt (the host). The joiner writes its own sam_log_2.txt.
--
-- WHAT A SCRIPT CAN MEASURE HERE, AND WHAT IT CANNOT.
-- The host cannot see the joiner's screen, its backpack or its spell list directly, so a test
-- that only checked what the HOST asked for would pass on a framework that sends nothing at all.
-- Every two-machine check below is therefore decided by what the JOINER'S OWN SCRIPT reports
-- back: a client runs script code in on_packet, so the host asks a question with
-- sam_send_packet and the joiner answers with what its own machine can see (its own player's
-- stats, its own backpack, its own spells, its own open panels, entities its own game knows).
-- The evidence in every PASS/FAIL line below is that reply.
--
-- What no script can observe is logged as a "look for" line instead of asserted: whether a HUD
-- line is really drawn in the second window, whether the screen flash was visible, whether the
-- ping was audible once rather than twice. Two checks need a human to click and to press a key,
-- and are reported as SKIP with the instruction if nobody did.
--
-- NOTHING HERE ASSERTS A FORWARDED CALL'S RETURN VALUE. When the host calls a screen or owner
-- function for a player on another machine, the trampoline answers `true` the moment the call
-- has been HANDED TO THE CHANNEL -- before anything is sent, and whatever happens afterwards.
-- (It answers false when the framework could not even take it: arguments over 16 KB, or a queue
-- with no room. That IS worth checking in a real mod, but it is not evidence that anything
-- arrived.) A check written against that value passes on a framework where the whole feature
-- was deleted, so the screen calls below are logged as "accepted" and then proved (or not) by
-- the joiner's own reply, or by eye where no script can see them.
--
-- The sound is sounds/ping.wav with no JSON at all: a file in sounds/ is a sound, and it crosses
-- the network BY NAME ("mptest:ping"), so both machines resolve it through their own mod list.
-- models/marker.vox is this mod's own model, for the same reason: only a MOD model is announced
-- by name and only a mod model is what sam_get_model answers for.
--
-- WHAT THIS STILL DOES NOT COVER, so a green run is not read as covering it:
--   * A LATE JOINER's catch-up SNAPSHOT -- the state the host sends a client at HELLO. A script
--     cannot test it, and this is the honest reason rather than an excuse. The catch-up only
--     carries what was changed BEFORE that client said hello, and a script has no way to make a
--     machine join mid-run: everything this test changes, it changes while the joiner is already
--     connected, and (deliberately) puts every one of those changes back before the run ends, so
--     by the time any later HELLO could replay them there is nothing left to replay. Watching it
--     would mean a human joining a second copy halfway through, which no PASS line can force.
--     What IS covered: a client that joined late is measured like any other. The test re-runs
--     whenever a floor is entered with more players than the last run measured, so if the joiner
--     arrives after the run, TAKE ONE STAIRCASE and the whole two-machine section runs against
--     them. For the catch-up itself, read the joiner's own sam_log_2.txt: every module logs what
--     it received at HELLO ("Took the host's item patches (N slot(s))" and its neighbours).
--   * player.on_before_equip on the joiner's machine (it needs the joiner to equip something).
--   * sam_is_key_held / sam_is_action_held for a remote player: a press is momentary and the
--     host polls too rarely to catch it. The on_key_pressed event below covers the same wire.
--   * sam_set_tile replication, which would damage the dungeon this run is played in.

local ITEM   = "TOOL_TORCH"         -- a vanilla item, so a stock joiner would receive it too
local SPELL  = "SPELL_SALVAGE"      -- a vanilla spell few characters start with
local SOUND  = "mptest:ping"
local PANEL  = "mptest_panel"       -- opened for the joiner alone
local PANEL2 = "mptest_all_panel"   -- opened for player -1: every machine
local MODEL  = "mptest:marker"      -- THIS MOD'S model: the id is what crosses the network
local MODELV = "166"                -- an ordinary vanilla model index, the control
local RESIST = "unarmed"            -- the damage class the `all` check moves and puts back
local TARGET = 1                    -- the joiner we test against: connected player 1

local pass, fail, skip = 0, 0, 0
local failures = {}
-- game.on_game_start fires once for EVERY player, so it can arrive again after the run has
-- already begun. This stops a second fire from restarting the test halfway through it.
local inflight = false

-- The two `all` tables this test moves and puts back. A run that is ABANDONED in the middle
-- (the party takes the stairs, or quits to the menu) never reaches the line that restores them,
-- so what was changed is remembered here as well. These are file locals on purpose: they outlive
-- both `state` and the per-player store, which the engine clears when a game starts -- so the
-- quit-to-menu case, the one the per-player marker cannot cover, is covered too.
local leftoverRace = nil
local leftoverItemValue = nil

local function check(name, ok, saw)
	if ok then
		pass = pass + 1
		sam_log("PASS  " .. name .. "   (" .. tostring(saw) .. ")")
	else
		fail = fail + 1
		failures[#failures + 1] = name
		sam_log("FAIL  " .. name .. "   (" .. tostring(saw) .. ")")
	end
end

local function note(why)
	skip = skip + 1
	sam_log("SKIP  " .. why)
end

local function look(what)
	sam_log("....  LOOK FOR: " .. what)
end

local function nilable(v)
	if v == nil then return "nil" end
	return tostring(v)
end

local function has(list, want)
	for _, v in ipairs(list or {}) do if v == want then return true end end
	return false
end

-- "step=base;lp=1;str=12" -> { step = "base", lp = "1", str = "12" }
local function parse(payload)
	local t = {}
	for kv in string.gmatch(tostring(payload or ""), "[^;]+") do
		local k, v = string.match(kv, "^([^=]+)=(.*)$")
		if k then t[k] = v end
	end
	return t
end

local function num(s, fallback)
	local n = tonumber(s)
	if n == nil then return fallback end
	return n
end

local function near(a, b) return a ~= nil and b ~= nil and math.abs(a - b) < 0.01 end

-- Put back anything an abandoned run left changed, from either record. Safe to call as often as
-- you like: each source is cleared the moment it is used, and both are already empty after a run
-- that finished normally.
local function restoreLeftovers()
	local race = leftoverRace
	if race == nil then
		local marked = sam_get_player_data(0, "mptest_resist_race")
		if marked ~= nil and marked ~= "" then race = marked end
	end
	if race ~= nil then
		sam_clear_species_damage_resist(race, RESIST)
		leftoverRace = nil
		sam_set_player_data(0, "mptest_resist_race", "")
		sam_log("mptest: an earlier run left " .. race .. "'s " .. RESIST
			.. " resist changed; it has been put back.")
	end

	local value = leftoverItemValue
	if value == nil then value = num(sam_get_player_data(0, "mptest_item_value") or "") end
	if value ~= nil then
		sam_patch_item(ITEM, { value = value })
		leftoverItemValue = nil
		sam_set_player_data(0, "mptest_item_value", "")
		sam_log("mptest: an earlier run left " .. ITEM .. "'s value changed; it is back to "
			.. tostring(value) .. ".")
	end
end

--------------------------------------------------------------------------------
-- The joiner's half. A client runs script code in on_packet, and nowhere else during play,
-- so this is the whole client-side program: answer the host with what THIS machine can see.
--------------------------------------------------------------------------------
local function clientSnapshot(step, uid, uidv)
	local me = sam_local_player()
	local parts = {}
	local function put(k, v) parts[#parts + 1] = k .. "=" .. nilable(v) end

	put("step", step)
	put("lp", me)
	put("host", sam_is_host() and 1 or 0)
	put("pc", sam_player_count())
	-- The mod's own sound, by name, in this machine's registry.
	put("snd", has(sam_list_sounds(), SOUND) and 1 or 0)
	-- sam_play_sound is a host function: on a client it must be REFUSED, which is what stops
	-- an event that fires on both machines from playing the same sound twice.
	put("sndplay", sam_play_sound(SOUND) == true and 1 or 0)
	-- Naming the player, and then NOT naming it. Inside on_packet there is no "player this
	-- event is about" (on_packet carries no player field), so the default has to fall back to
	-- this machine's own player -- which is the whole of the optional-player default on a
	-- client. The host compares the two answers, so a default that resolved to somebody else
	-- shows up as a mismatch instead of passing quietly.
	put("panel", sam_ui_is_open(PANEL, me) and 1 or 0)
	put("paneldef", sam_ui_is_open(PANEL) and 1 or 0)
	put("panelall", sam_ui_is_open(PANEL2, me) and 1 or 0)
	put("str", sam_get_stat(me, "STR"))
	put("lvl", sam_get_stat(me, "LVL"))
	put("spd", sam_get_move_speed(me))
	put("spell", sam_player_knows_spell(me, SPELL))
	put("inv", sam_get_inventory_count(me, ITEM))
	-- This machine's OWN copy of the species resist table, which is what an `all` call has to
	-- reach. It is read through this player's own uid, the one thing a client may read.
	put("race", sam_get_race(me))
	local myUid = sam_get_player_uid(me)
	put("res", myUid ~= nil and sam_get_damage_resist(myUid, RESIST) or nil)
	-- The OTHER table an `all` call has to reach, and the one its late-joiner replay was built
	-- for: this machine's own copy of the item table. sam_get_item_info reads the live slot the
	-- host's sam_patch_item writes, it needs no entity and no particular race, so unlike the
	-- resist figure above it can be read whoever the joiner turns out to be.
	local info = sam_get_item_info(ITEM)
	put("ival", info ~= nil and info.value or nil)
	-- A client may read only its own player. Player 0 is the host, so these two must be refused,
	-- each with a value the real answer could never be: sam_get_stat gives back NO VALUE AT ALL
	-- (nil here, undefined in JavaScript), because 0 is a perfectly real max HP and a script that
	-- read a refusal as 0 would act on it; the backpack gives back nil and NOT an empty list,
	-- which would read as "the host carries nothing".
	put("other", sam_get_stat(0, "MAXHP"))
	put("invother", sam_get_inventory(0) == nil and "nil" or "table")
	if uid ~= nil then
		put("ent", sam_get_entity_type(uid))
		put("entmodel", sam_get_model(uid))
	end
	if uidv ~= nil then
		put("entv", sam_get_entity_type(uidv))
		put("entvmodel", sam_get_model(uidv))
	end
	return table.concat(parts, ";")
end

--------------------------------------------------------------------------------
-- The host's half.
--------------------------------------------------------------------------------
local state = {}
local replies = {}
local seen = {}          -- events raised by the joiner and received here

-- Timers survive the stairs and `state` does not: each timer remembers the run that set it.
local function later(id, ticks, fn)
	local run = state
	sam_set_timer(id, ticks, function() if state == run then fn() end end)
end

-- Ask the joiner what it can see -- a moment AFTER whatever the host just changed. Everything
-- the host carries to another machine travels on S.A.M's own ordered channel, and this question
-- travels on Barony's packet; nothing orders one against the other. Sent in the same tick as the
-- change, the question could overtake it and the joiner would honestly report the old value,
-- failing a check that is right. A message Barony lost for good is asked for again by S.A.M after
-- five seconds, so seven cover a bad connection too (SAMLP_LOSS in tests/tools/loopback_net).
local LATE = 250
local PROBE_DELAY = 100 + LATE
local function probe(step, uid, uidv)
	replies[step] = nil
	local body = "step=" .. step
	if uid ~= nil then body = body .. ";uid=" .. tostring(uid) end
	if uidv ~= nil then body = body .. ";uidv=" .. tostring(uidv) end
	later("mptest_ask_" .. step, PROBE_DELAY, function() sam_send_packet(TARGET, "mpprobe", body) end)
end

local function spotNear(px, py, rmin, rmax)
	for r = rmin, rmax do
		for dx = -r, r do
			for dy = -r, r do
				if (math.abs(dx) == r or math.abs(dy) == r) and sam_is_spawnable(px + dx, py + dy) then
					return px + dx, py + dy
				end
			end
		end
	end
	return nil, nil
end

-- The host's own copy of a remote player's backpack: every uid it returns names a real item
-- on that player's machine, and every item function accepts it.
local function mirrorUidsOfType(player, itemType)
	local out = {}
	local rows = sam_get_inventory(player)
	if rows == nil then return nil end
	for _, row in ipairs(rows) do
		if row.type == itemType then out[#out + 1] = row.uid end
	end
	return out
end

local function contains(list, v)
	for _, x in ipairs(list or {}) do if x == v then return true end end
	return false
end

--------------------------------------------------------------------------------
-- Section 1: singleplayer sanity. Runs on the host whether or not anyone joined, so a
-- failure here means the mod itself is broken and the co-op results mean nothing.
--------------------------------------------------------------------------------
local function sanity(player)
	sam_log("======== MPTest section 1: singleplayer sanity (player " .. tostring(player) .. ") ========")

	check("this machine is the host while its events run", sam_is_host() == true, tostring(sam_is_host()))
	check("sam_local_player() names this machine's own player", sam_local_player() == 0, tostring(sam_local_player()))
	local me = sam_get_player_uid(player)
	check("the running player has an entity uid", me ~= nil, nilable(me))
	check("the mod's sound is registered under its namespaced name", has(sam_list_sounds(), SOUND), SOUND)
	check("sam_play_sound accepts the mod's sound", sam_play_sound(SOUND) == true, SOUND)
	check("BOUNDARY an unknown sound is refused, not played as silence", sam_play_sound("mptest:nope") == false, "mptest:nope")

	local itemType = sam_item_id(ITEM)
	check("the test item resolves to a real item id", itemType ~= nil, nilable(itemType))

	-- Grant, find the NEW uid in this player's own backpack, remove it by that uid.
	local before = mirrorUidsOfType(player, itemType) or {}
	sam_grant_item(player, ITEM)
	local after = mirrorUidsOfType(player, itemType) or {}
	local fresh = nil
	for _, uid in ipairs(after) do if not contains(before, uid) then fresh = uid end end
	check("an item granted here appears in this player's backpack with a new uid",
		fresh ~= nil, #before .. " -> " .. #after .. " of type " .. nilable(itemType))
	state.sanityItem = fresh
	if fresh ~= nil then
		check("the granted item is readable by that uid", sam_get_item_name(fresh) ~= nil, nilable(sam_get_item_name(fresh)))
		check("sam_remove_item accepts the uid the backpack listed", sam_remove_item(fresh) == true, tostring(fresh))
	else
		note("no fresh uid, so removing it by uid was not checked")
	end

	-- Screen calls for this machine's own player.
	check("a HUD line for this player is accepted", sam_hud_text("mptest_hud", 40, 40, "MPTest running", 0xFFFFFFFF, player) == true, "hud")
	check("the HUD line can be cleared again", sam_hud_clear("mptest_hud", player) == true, "cleared")
	check("a panel opens for this player", sam_ui_open(PANEL, 320, 180, 360, 150, "MPTest", false, player) == true, PANEL)
	check("CONSEQUENCE the panel this machine opened reads as open here", sam_ui_is_open(PANEL, player) == true, "open")
	check("the panel closes again", sam_ui_close(PANEL, player) == true, "closed")
	check("BOUNDARY a panel that is not open reads as closed", sam_ui_is_open(PANEL, player) == false, "closed")

	-- Move speed: set, read back, restore. The read is the same on every machine (kind any).
	local spd0 = sam_get_move_speed(player)
	sam_set_move_speed(player, 1.6)
	check("CONSEQUENCE a move speed the host set reads back as that number", near(sam_get_move_speed(player), 1.6), tostring(sam_get_move_speed(player)))
	sam_set_move_speed(player, spd0 or 1.0)
	check("and restoring it puts the old number back", near(sam_get_move_speed(player), spd0 or 1.0), tostring(sam_get_move_speed(player)))

	-- Spells. A removal is queued to the end of the tick, so it is checked in the next step.
	state.knewSpell = sam_player_knows_spell(player, SPELL)
	if state.knewSpell == true then
		note("this character already knows " .. SPELL .. ", so the local grant was not checked")
	else
		check("a spell granted here is known here", sam_grant_spell(player, SPELL) == true and sam_player_knows_spell(player, SPELL) == true, SPELL)
	end

	later("mptest_sp2", 80, function()
		if state.knewSpell ~= true then
			sam_remove_spell(player, SPELL)
			later("mptest_sp3", 60, function()
				check("CONSEQUENCE a removed spell is no longer known once the removal drains",
					sam_player_knows_spell(player, SPELL) == false, tostring(sam_player_knows_spell(player, SPELL)))
				later("mptest_mp0", 200, function() state.mp0() end)
			end)
		else
			later("mptest_mp0", 200, function() state.mp0() end)
		end
	end)
end

--------------------------------------------------------------------------------
-- Section 2: two machines. Everything here is decided by the joiner's own reply.
--------------------------------------------------------------------------------
local function finish()
	for _, p in ipairs({ 0, TARGET }) do sam_set_damage_immune(sam_get_player_uid(p) or 0, false) end
	inflight = false
	sam_log("================================================")
	sam_log(string.format("MPTEST RESULT: %d passed, %d FAILED, %d skipped", pass, fail, skip))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_log("================================================")
	sam_log("Nothing above can see the joiner's screen. In the second window you should have seen:")
	look("TWO white HUD lines in the top left: one addressed to that player, one sent to -1")
	look("a panel titled MPTest with a CLICK ME button, and a second one lower down for -1")
	look("one green screen flash")
	look("one chat line beginning with a space: 'MPTest says hello to player 1'")
	look("one short ping, heard ONCE (twice would mean the sound played on both machines)")
	look("the spawned marker standing beside you, and vanishing again")
	sam_log("")
	sam_log("NOT covered by this run, whatever it says above:")
	sam_log("  * A client that joined AFTER the run started. Nothing re-enters a level for a late"
		.. " joiner, so the test cannot fire for them by itself -- take one staircase once they"
		.. " are in and the whole two-machine section runs again against them.")
	sam_log("  * The HELLO catch-up (the tables the host sends a joiner that arrives mid-run). No"
		.. " script can test it: everything above is changed while the joiner is already connected"
		.. " and put back before the run ends, so nothing is left for a later HELLO to replay."
		.. " Read the joiner's own sam_log_2.txt for the lines each module writes when it takes"
		.. " the host's state.")
	-- An unattended run (-samtesthost / -samtestjoin) ends here on both machines; in a real game
	-- sam_test_done does nothing.
	if sam_player_count() > 1 then sam_send_packet(TARGET, "mpdone", "") end
	later("mptest_end", 100, function() sam_test_done(pass, fail) end)
end

local function mpStart(player)
	sam_log("======== MPTest section 2: two machines ========")
	local count = sam_player_count()
	sam_log("....  sam_player_count() on the host says " .. tostring(count))
	if count < 2 or sam_get_player_uid(TARGET) == nil then
		note("no second player is connected, so the whole two-machine section did not run."
			.. " Start a second copy of the game (barony.exe -windowed -size=1280x720), Join LAN Party,"
			.. " 127.0.0.1, port 57165, with this mod installed, and enter a floor.")
		finish()
		return
	end
	sam_log("....  this section changes player " .. TARGET .. ": it grants and removes one "
		.. ITEM .. " and one " .. SPELL .. ", raises STR by 3 and puts it back, and LEVELS THEM UP"
		.. " ONCE (which cannot be undone). Use a throwaway character for the joiner.")
	sam_log("....  it also moves two tables every machine keeps its own copy of -- that race's "
		.. RESIST .. " resist and " .. ITEM .. "'s gold value -- and puts both back a few seconds"
		.. " later, including after a run abandoned halfway.")
	state.player = player
	-- the run takes two minutes, and the monsters of the floor killed the joiner in one of five
	for _, p in ipairs({ 0, TARGET }) do sam_set_damage_immune(sam_get_player_uid(p), true) end
	probe("base")
	later("mptest_r1", 220 + LATE, function() state.r1() end)
end

-- R1: the joiner answered at all, and what a client may and may not read.
local function r1()
	local r = replies["base"]
	if r == nil then
		note("player " .. TARGET .. " never answered the host's packet, so no two-machine check ran."
			.. " Their game is not running S.A.M with this mod, or they have not entered the floor yet."
			.. " Install this mod on BOTH copies and try again.")
		finish()
		return
	end
	check("a client's script runs on_packet and can answer the host with sam_send_packet",
		r.step == "base", "reply for step " .. nilable(r.step))
	check("the joiner's own sam_local_player() is " .. TARGET .. " while the host's is 0",
		num(r.lp, -1) == TARGET and sam_local_player() == 0, "joiner " .. nilable(r.lp) .. ", host " .. tostring(sam_local_player()))
	check("the joiner's sam_is_host() is false, not the true it answered while mods loaded",
		r.host == "0", "host flag " .. nilable(r.host))
	check("both machines count the same players", num(r.pc, -1) == sam_player_count(), nilable(r.pc) .. " vs " .. tostring(sam_player_count()))
	check("the joiner's game has the mod's sound under the same name", r.snd == "1", SOUND .. " present=" .. nilable(r.snd))
	check("sam_play_sound is REFUSED on the joiner, so a shared event cannot play it twice",
		r.sndplay == "0", "joiner's call returned " .. (r.sndplay == "1" and "true" or "false"))
	local hostMaxHp = sam_get_stat(0, "MAXHP")
	check("a client reading ANOTHER player's stat is refused with NO VALUE, while the host reads the real one",
		r.other == "nil" and hostMaxHp > 0,
		"joiner saw " .. nilable(r.other) .. " (0 would be a real max HP, so a refusal must not look like one),"
			.. " host sees " .. tostring(hostMaxHp))
	check("a client reading another player's backpack is refused with nil, not an empty list",
		r.invother == "nil", "joiner saw " .. nilable(r.invother))
	check("BOUNDARY before anything is opened, the joiner reports both its named and its"
		.. " defaulted panel as closed",
		r.panel == "0" and r.paneldef == "0" and r.panelall == "0",
		"named " .. nilable(r.panel) .. ", default " .. nilable(r.paneldef) .. ", -1 " .. nilable(r.panelall))

	state.strBefore = num(r.str)
	state.lvlBefore = num(r.lvl)
	state.invBefore = num(r.inv)
	state.spellBefore = r.spell

	-- The `all` kind: a table every machine keeps its OWN copy of, which the host must run
	-- everywhere rather than only here. It is the one kind with its own late-joiner replay.
	-- BOTH halves are exercised, because they fail separately: a species damage resist, which
	-- the joiner reads through its own uid, and an item patch, which the joiner reads out of
	-- the item table with no entity involved. The resist half is skipped for a joiner whose
	-- race is not a vanilla species (a custom race is not one), so the item half is the one
	-- that always runs.
	sam_log("---- `all` calls: tables every machine keeps its own copy of ----")
	state.race = r.race
	state.resBefore = num(r.res)
	state.resSet = false
	if state.race == nil or state.race == "nil" or state.resBefore == nil then
		note("the joiner did not report a race and a resist figure, so the `all` check did not run")
	else
		local hostRace = sam_get_race(TARGET)
		check("both machines name the same race for player " .. TARGET,
			tostring(hostRace) == state.race, "host says " .. nilable(hostRace) .. ", joiner says " .. state.race)
		state.resSet = sam_set_species_damage_resist(state.race, RESIST, 0.5) == true
		-- Remember what was moved, so an abandoned run (the party takes the stairs between
		-- here and r2) cannot leave a live game with a species taking half damage.
		if state.resSet then
			leftoverRace = state.race
			sam_set_player_data(0, "mptest_resist_race", state.race)
		end
		if not state.resSet then
			note("sam_set_species_damage_resist did not take for race '" .. state.race
				.. "' (a custom race is not a vanilla species), so the resist half did not run")
		end
	end

	-- The item-table half. The number restored at the end is the HOST's own reading, not the
	-- joiner's, so the host's table ends exactly where it started. A joiner whose mod list gave
	-- a different starting value ends on the host's number instead, which is what an `all` call
	-- means; the check below says so out loud rather than letting it pass unnoticed.
	local hostInfo = sam_get_item_info(ITEM)
	state.itemValue = hostInfo ~= nil and hostInfo.value or nil
	state.itemPatched = false
	if state.itemValue == nil or num(r.ival) == nil then
		note("the joiner or the host did not report a value for " .. ITEM
			.. ", so the item-patch half of the `all` check did not run")
	else
		check("both machines start with the same value for " .. ITEM,
			num(r.ival) == state.itemValue, "joiner " .. nilable(r.ival) .. ", host " .. tostring(state.itemValue))
		state.itemPatched = sam_patch_item(ITEM, { value = state.itemValue + 1000 }) == true
		-- The same insurance the resist half takes: an abandoned run must not leave a vanilla
		-- item worth 1000 more for the rest of the session.
		if state.itemPatched then
			leftoverItemValue = state.itemValue
			sam_set_player_data(0, "mptest_item_value", tostring(state.itemValue))
		end
		if not state.itemPatched then
			note("sam_patch_item did not take for " .. ITEM .. ", so the item half did not run")
		end
	end

	-- Screen calls, aimed at a player on another machine. THESE ARE NOT ASSERTED. What the
	-- host gets back from a forwarded screen call is `true` the moment the call is handed to
	-- the channel, before anything leaves this machine, so a check on it would pass with the
	-- network unplugged. (False means only that the framework could not take the call at all:
	-- arguments over 16 KB, or a queue with no room.)
	-- The two panels are proved by the joiner's own sam_ui_is_open below; the HUD line, the
	-- flash and the chat line are eye-checked, and the log says so.
	sam_log("---- screen calls carried to player " .. TARGET .. " ----")
	sam_hud_text("mptest_hud", 40, 40, "MPTest: this line is drawn on YOUR machine", 0xFFFFFFFF, TARGET)
	sam_screen_flash(TARGET, 60, 255, 60, 0.6, 250)
	sam_message(TARGET, "MPTest says hello to player " .. TARGET)
	sam_log("....  a HUD line, a green flash and a chat line were accepted for player " .. TARGET
		.. " (accepted only means queued: delivery is eye-checked at the end)")

	-- The panel the human has to click. MODAL on purpose: the cursor is freed only while some
	-- panel is modal (SAMUi::modalActive), so a non-modal panel leaves the joiner in
	-- first-person with the mouse captured and NOTHING TO CLICK -- the ui.on_click check below
	-- could then never run however well the framework worked, and the run would always end in
	-- a skip that reads like tester error.
	sam_ui_open(PANEL, 320, 180, 380, 170, "MPTest", true, TARGET)
	sam_ui_label(PANEL, "l1", 14, 14, 350, "Click the button, then press the K key.", 0xFFFFFFFF, TARGET)
	sam_ui_button(PANEL, "go", 14, 70, 160, 30, "CLICK ME", TARGET)

	-- And one panel for EVERY player (-1), which is a different route: the host runs the call
	-- for itself AND carries it to each remote machine. The joiner reports this one too, so -1
	-- is proved to have crossed rather than merely returning true. Not modal: it must not take
	-- the host's own mouse away for the rest of the run.
	if sam_player_count() > 1 then
		sam_ui_open(PANEL2, 320, 370, 380, 64, "MPTest: everyone", false, -1)
		sam_ui_label(PANEL2, "l1", 14, 14, 350, "Opened for player -1, on every machine.", 0xFFFFFFFF, -1)
		sam_hud_text("mptest_all", 40, 62, "MPTest: everyone sees this", 0xFFFFFFFF, -1)
	end
	sam_log("")
	sam_log("****  DO THIS NOW in the second window: click the CLICK ME button, then press the K key.")
	sam_log("")
	probe("screen")
	later("mptest_r2", 190 + LATE, function() state.r2() end)
end

-- R2: did the panel really open on the joiner's machine, and does the host's copy agree?
local function r2()
	local r = replies["screen"]
	if r == nil then
		note("the joiner did not answer the screen probe, so the panel checks did not run")
	else
		check("CONSEQUENCE the panel the host opened for player " .. TARGET .. " is open on THAT player's own machine",
			r.panel == "1", "joiner's sam_ui_is_open said " .. nilable(r.panel))
		check("and the host's copy of that player's panels agrees",
			sam_ui_is_open(PANEL, TARGET) == true, tostring(sam_ui_is_open(PANEL, TARGET)))
		check("CONSEQUENCE a panel opened for EVERY player (-1) reached player " .. TARGET .. "'s machine too",
			r.panelall == "1", "joiner's sam_ui_is_open said " .. nilable(r.panelall))
		check("and the host ran the same -1 call for itself", sam_ui_is_open(PANEL2, 0) == true,
			tostring(sam_ui_is_open(PANEL2, 0)))
		check("CONSEQUENCE naming no player at all answers for the machine asking, not player 0",
			r.paneldef == r.panel, "joiner's defaulted answer " .. nilable(r.paneldef)
				.. " vs its named answer " .. nilable(r.panel))
		if state.resSet then
			-- The joiner's own copy of the table, read through its own uid.
			check("CONSEQUENCE an `all` call changed player " .. TARGET .. "'s OWN copy of the species resist table",
				num(r.res, 99) < state.resBefore - 0.001,
				"joiner reads " .. nilable(r.res) .. " for " .. RESIST .. ", was " .. tostring(state.resBefore))
			sam_clear_species_damage_resist(state.race, RESIST)
			leftoverRace = nil
			sam_set_player_data(0, "mptest_resist_race", "")
		end
		if state.itemPatched then
			-- The joiner's own copy of the item table. No entity is involved, so this half runs
			-- whoever the joiner is, and the number is copied verbatim rather than folded into
			-- an engine calculation -- an exact equality, not a direction.
			check("CONSEQUENCE an `all` item patch changed player " .. TARGET .. "'s OWN copy of the item table",
				num(r.ival, -1) == state.itemValue + 1000,
				"joiner reads " .. nilable(r.ival) .. " for " .. ITEM .. ", was " .. tostring(state.itemValue))
			-- Put the host's own number back. patchItem snapshots an item's originals only the
			-- FIRST time that slot is patched, so patching back to the old value is a real
			-- restore on both machines and leaves nothing for the unload to undo wrongly.
			sam_patch_item(ITEM, { value = state.itemValue })
			leftoverItemValue = nil
			sam_set_player_data(0, "mptest_item_value", "")
		end
	end

	-- Owner call: grant an item that lives in the joiner's own backpack.
	sam_log("---- an item granted to player " .. TARGET .. " ----")
	local itemType = sam_item_id(ITEM)
	state.itemType = itemType
	state.mirrorBefore = mirrorUidsOfType(TARGET, itemType)
	check("the host can see player " .. TARGET .. "'s backpack at all (their game reports it)",
		state.mirrorBefore ~= nil, state.mirrorBefore == nil and "nil" or (#state.mirrorBefore .. " of this type"))
	check("sam_grant_item to a player on another machine is accepted", sam_grant_item(TARGET, ITEM) == true, ITEM)
	probe("item1")
	later("mptest_r3", 190 + LATE, function() state.r3() end)
end

-- R3: the granted item on both sides, then removed through the host's mirror uid.
local function r3()
	local r = replies["item1"]
	if r == nil then
		note("the joiner did not answer the item probe, so the grant was not verified on their machine")
	elseif state.invBefore == nil then
		note("the joiner's first reply carried no backpack count, so the grant was not verified")
	else
		check("CONSEQUENCE the granted item is in player " .. TARGET .. "'s OWN backpack",
			num(r.inv, -1) == state.invBefore + 1, "joiner counts " .. nilable(r.inv) .. ", was " .. tostring(state.invBefore))
	end

	-- The controls for both `all` calls: a table that never changed at all would have passed the
	-- checks in r2 only if it happened to start at the changed value, and fails here.
	if r ~= nil and state.resSet then
		check("CONTROL clearing the `all` resist table on the host puts player " .. TARGET .. "'s own number back",
			near(num(r.res), state.resBefore), "joiner reads " .. nilable(r.res)
				.. ", baseline " .. tostring(state.resBefore))
	end
	if r ~= nil and state.itemPatched then
		check("CONTROL patching " .. ITEM .. "'s value back on the host puts player " .. TARGET .. "'s copy back too",
			num(r.ival, -1) == state.itemValue, "joiner reads " .. nilable(r.ival)
				.. ", baseline " .. tostring(state.itemValue))
	end

	local after = mirrorUidsOfType(TARGET, state.itemType)
	local fresh = nil
	for _, uid in ipairs(after or {}) do if not contains(state.mirrorBefore, uid) then fresh = uid end end
	check("the host's copy of that backpack shows the new item with a uid the host can use",
		fresh ~= nil, "before " .. #(state.mirrorBefore or {}) .. ", after " .. #(after or {}))
	state.remoteItem = fresh

	if fresh ~= nil then
		check("an item function answers for a remote player's item through that uid",
			sam_get_item_name(fresh) ~= nil, nilable(sam_get_item_name(fresh)))
		-- Not asserted: an owner call carried to another machine answers true as soon as it is
		-- handed to the channel, and false only when the framework could not take it at all.
		-- What it DID is the check in r4, against the joiner's own count.
		sam_remove_item(fresh)
		sam_log("....  sam_remove_item was accepted for uid " .. tostring(fresh)
			.. " (queued for that player's machine; the result is checked below)")
	else
		note("the host never saw the granted item in its copy, so removing it was not checked")
	end
	probe("item2")
	later("mptest_r4", 220 + LATE, function() state.r4() end)
end

-- R4: the removal landed on the owner's machine, and the host's copy caught up.
local function r4()
	local r = replies["item2"]
	if state.remoteItem == nil then
		note("no remote item uid, so the removal was not verified")
	elseif r == nil then
		note("the joiner did not answer the removal probe")
	elseif state.invBefore == nil then
		note("no baseline backpack count, so the removal was not verified")
	else
		check("CONSEQUENCE the item the host removed by its mirror uid is gone from player " .. TARGET .. "'s OWN backpack",
			num(r.inv, -1) == state.invBefore, "joiner counts " .. nilable(r.inv) .. ", baseline " .. tostring(state.invBefore))
		local now = mirrorUidsOfType(TARGET, state.itemType)
		check("and the host's copy of that backpack no longer lists that uid",
			not contains(now, state.remoteItem), "uid " .. tostring(state.remoteItem) .. " in " .. #(now or {}) .. " row(s)")
	end

	-- Stats, level and move speed, all set on the host, all read back on the joiner's machine.
	sam_log("---- stats, level and move speed for player " .. TARGET .. " ----")
	if state.strBefore ~= nil then
		sam_set_stat(TARGET, "STR", state.strBefore + 3)
	end
	sam_set_move_speed(TARGET, 1.6)
	sam_level_up(TARGET)
	probe("stat1")
	-- The JavaScript half is asked HERE, not at the start of the run: its one question is
	-- whether the joiner's other runtime reads the same move speed multiplier, and at the start
	-- both machines still hold the default 1.0, so "the two agree" was true no matter how
	-- broken the replication was. It is asked once a multiplier has actually been set, and it
	-- is told which number to expect so the two halves cannot drift apart.
	later("mptest_js", PROBE_DELAY, function()
		sam_send_packet(TARGET, "mpjs_probe", "step=js;want_spd=1.6")
	end)
	later("mptest_r5", 220 + LATE, function() state.r5() end)
end

local function r5()
	local r = replies["stat1"]
	if r == nil then
		note("the joiner did not answer the stat probe, so stat, level and move speed were not verified")
	else
		if state.strBefore == nil then
			note("no baseline STR from the joiner, so the stat change was not verified")
		else
			check("CONSEQUENCE a stat the host set for player " .. TARGET .. " reads back changed on THEIR machine",
				-- at least +3: the level up below rolls stats too, and may add to STR
				num(r.str, -1) >= state.strBefore + 3 and num(r.str, -1) == sam_get_stat(TARGET, "STR"),
				"joiner reads STR " .. nilable(r.str) .. ", host " .. tostring(sam_get_stat(TARGET, "STR")) .. ", was " .. tostring(state.strBefore))
		end
		if state.lvlBefore == nil then
			note("no baseline level from the joiner, so sam_level_up was not verified")
		else
			check("CONSEQUENCE sam_level_up on a remote player shows as a new level on THEIR machine",
				num(r.lvl, -1) == state.lvlBefore + 1, "joiner reads LVL " .. nilable(r.lvl) .. ", was " .. tostring(state.lvlBefore))
		end
		check("CONSEQUENCE the move speed multiplier reached player " .. TARGET .. "'s own machine",
			near(num(r.spd), 1.6), "joiner reads " .. nilable(r.spd))
		check("and the host reads the same multiplier for that player",
			near(sam_get_move_speed(TARGET), 1.6), tostring(sam_get_move_speed(TARGET)))
	end

	-- Put it back, and prove the joiner sees the restore too: a value that never changes
	-- would pass the first half of this pair and fail here.
	if state.strBefore ~= nil then sam_set_stat(TARGET, "STR", state.strBefore) end
	sam_set_move_speed(TARGET, 1.0)
	probe("stat2")
	later("mptest_r6", 220 + LATE, function() state.r6() end)
end

local function r6()
	local r = replies["stat2"]
	if r == nil then
		note("the joiner did not answer the restore probe")
	else
		if state.strBefore ~= nil then
			check("CONTROL restoring the stat on the host puts the joiner's number back too",
				num(r.str, -1) == state.strBefore, "joiner reads STR " .. nilable(r.str))
		end
		check("CONTROL restoring the move speed puts the joiner's multiplier back to 1.0",
			near(num(r.spd), 1.0), "joiner reads " .. nilable(r.spd))
	end

	-- Spells live on the owner's machine too.
	sam_log("---- a spell granted to player " .. TARGET .. " ----")
	if state.spellBefore == "true" then
		note("player " .. TARGET .. " already knows " .. SPELL .. ", so the remote spell grant was not checked")
		later("mptest_r8", 10, function() state.r8() end)
		return
	end
	seen.spellLearned = nil
	-- Not asserted, for the same reason as the item: an owner call carried to another machine
	-- answers true the moment it is handed to the channel. The proof is the joiner's own
	-- answer in r7.
	sam_grant_spell(TARGET, SPELL)
	sam_log("....  sam_grant_spell was accepted for player " .. TARGET
		.. " (queued for that player's machine; the result is checked below)")
	probe("spell1")
	later("mptest_r7", 220 + LATE, function() state.r7() end)
end

local function r7()
	local r = replies["spell1"]
	if r == nil then
		note("the joiner did not answer the spell probe")
	else
		check("CONSEQUENCE the spell the host granted is known on player " .. TARGET .. "'s OWN machine",
			r.spell == "true", "joiner's sam_player_knows_spell said " .. nilable(r.spell))
		check("and the host's copy of that player's spell list has it too",
			sam_player_knows_spell(TARGET, SPELL) == true, tostring(sam_player_knows_spell(TARGET, SPELL)))
	end
	check("player.on_spell_learned fired ON THE HOST for player " .. TARGET,
		seen.spellLearned == TARGET, "event player " .. nilable(seen.spellLearned))

	sam_remove_spell(TARGET, SPELL)
	probe("spell2")
	later("mptest_r8", 220 + LATE, function() state.r8() end)
end

local function r8()
	local r = replies["spell2"]
	if r ~= nil and state.spellBefore ~= "true" then
		check("CONTROL the spell the host removed is no longer known on that player's machine",
			r.spell == "false", "joiner's sam_player_knows_spell said " .. nilable(r.spell))
	end

	-- A sound by name, and an entity this script owns.
	sam_log("---- a sound and a script entity ----")
	check("sam_play_sound is accepted on the host and goes out by name",
		sam_play_sound(SOUND) == true, SOUND)
	look("exactly one ping in the second window (the joiner's sndplay above proves it cannot play it itself)")

	local tuid = sam_get_player_uid(TARGET)
	local tx, ty = nil, nil
	if tuid ~= nil then tx, ty = sam_get_position(tuid) end
	local sx, sy = nil, nil
	if tx ~= nil then sx, sy = spotNear(tx, ty, 1, 5) end
	if sx == nil then sx, sy = tx, ty end
	-- TWO entities: one wearing THIS MOD'S OWN model and one wearing a vanilla model index.
	-- Only a mod model is announced by name, and sam_get_model only ever answers for a mod
	-- model -- so spawned with a vanilla index (which is what this used to do) the host's own
	-- sam_get_model was nil, the by-name comparison below could never run, and every run
	-- reported it as a skip while the feature went untested. The vanilla one stays as the
	-- control: it must replicate too, and it must still have no model id anywhere.
	state.entity  = (sx ~= nil) and sam_spawn_entity(sx, sy, "mptest_marker", MODEL) or nil
	state.entityV = (sx ~= nil) and sam_spawn_entity(sx, sy, "mptest_marker", MODELV) or nil
	check("the host spawned a script entity beside player " .. TARGET, state.entity ~= nil, nilable(state.entity))
	state.hostModel = state.entity and sam_get_model(state.entity) or nil
	check("the host's own sam_get_model answers the mod model id it spawned with",
		state.hostModel == MODEL, "host says " .. nilable(state.hostModel) .. ", spawned with " .. MODEL)
	probe("ent1", state.entity, state.entityV)
	later("mptest_r9", 220 + LATE, function() state.r9() end)
end

local function r9()
	local r = replies["ent1"]
	if state.entity == nil then
		note("nothing was spawned, so entity replication was not checked")
	elseif r == nil then
		note("the joiner did not answer the entity probe")
	else
		check("CONSEQUENCE the entity the host spawned exists on player " .. TARGET .. "'s machine under the SAME uid",
			r.ent ~= nil and r.ent ~= "nil", "joiner's sam_get_entity_type said " .. nilable(r.ent))
		check("CONSEQUENCE its MOD model crossed BY NAME: the joiner answers the same model id",
			r.entmodel == MODEL, "joiner " .. nilable(r.entmodel) .. ", host " .. nilable(state.hostModel)
				.. " (both should be " .. MODEL .. ")")
		if state.entityV ~= nil then
			check("CONTROL the entity spawned with a VANILLA model index reached that machine too",
				r.entv ~= nil and r.entv ~= "nil", "joiner's sam_get_entity_type said " .. nilable(r.entv))
			check("CONTROL and it has no model id on either machine, because only a mod model has one",
				r.entvmodel == "nil" and sam_get_model(state.entityV) == nil,
				"joiner " .. nilable(r.entvmodel) .. ", host " .. nilable(sam_get_model(state.entityV)))
		end
		sam_remove_entity(state.entity)
		if state.entityV ~= nil then sam_remove_entity(state.entityV) end
		probe("ent2", state.entity, state.entityV)
		later("mptest_r10", 220 + LATE, function() state.r10() end)
		return
	end
	later("mptest_r10", 10, function() state.r10() end)
end

local function r10()
	local r = replies["ent2"]
	if r ~= nil and state.entity ~= nil then
		check("CONTROL the entity the host removed is gone on player " .. TARGET .. "'s machine too",
			r.ent == "nil", "joiner's sam_get_entity_type said " .. nilable(r.ent))
		if state.entityV ~= nil then
			check("CONTROL and so is the vanilla-model one", r.entv == "nil",
				"joiner's sam_get_entity_type said " .. nilable(r.entv))
		end
	end

	-- Events raised by the joiner. Nobody can fake these: they need a human in the other window.
	sam_log("---- events raised by player " .. TARGET .. " ----")
	if seen.click == nil or seen.key == nil then
		sam_log("****  still waiting: click the CLICK ME button and press K in the second window (15 seconds).")
		later("mptest_r11", 750, function() state.r11() end)
	else
		state.r11()
	end
end

local function r11()
	if seen.click ~= nil then
		check("ui.on_click from the joiner's panel fired ON THE HOST with player = " .. TARGET,
			seen.click == TARGET, "event player " .. nilable(seen.click) .. ", widget " .. nilable(seen.clickWidget))
	else
		note("nobody clicked the CLICK ME button in the second window, so the panel click was not"
			.. " checked. The panel is modal, so the joiner does have a cursor: if there was no"
			.. " cursor to click with, that is itself the bug.")
	end
	if seen.key ~= nil then
		check("on_key_pressed from the joiner fired ON THE HOST with player = " .. TARGET,
			seen.key == TARGET, "event player " .. nilable(seen.key) .. ", key " .. nilable(seen.keyName))
	else
		note("nobody pressed a key in the second window, so the remote key press was not checked")
	end

	-- The JavaScript half of this mod answered the same packet from the joiner's JS runtime.
	local ran = sam_get_player_data(0, "mptest_js_ran")
	if ran == "yes" then
		check("PARITY the joiner's JavaScript runtime answered the same questions the same way",
			sam_get_player_data(0, "mptest_js_ok") == "yes",
			nilable(sam_get_player_data(0, "mptest_js_why")))
	else
		note("the JavaScript half did not report, so the Lua/JS parity check did not run")
	end

	sam_ui_close(PANEL, TARGET)
	sam_ui_close(PANEL2, -1)
	sam_hud_clear("mptest_hud", TARGET)
	sam_hud_clear("mptest_all", -1)
	-- Tidy up whatever an abandoned round left standing in the dungeon: the entities are
	-- removed in r9, but only on the path where the joiner answered.
	if state.entity ~= nil then sam_remove_entity(state.entity) end
	if state.entityV ~= nil then sam_remove_entity(state.entityV) end
	finish()
end

state.mp0 = function() mpStart(state.player or 0) end
state.r1, state.r2, state.r3, state.r4, state.r5 = r1, r2, r3, r4, r5
state.r6, state.r7, state.r8, state.r9, state.r10, state.r11 = r6, r7, r8, r9, r10, r11

--------------------------------------------------------------------------------
-- A body for the spawned marker. It needs no brain; the point is that the entity itself
-- reaches the other machine. Registered on every machine, which is where behaviours live.
--------------------------------------------------------------------------------
sam_register_behavior("mptest_marker", function(uid) end)

--------------------------------------------------------------------------------
function on_event(e)
	-- THE CLIENT'S ONLY ENTRY POINT during play.
	if e.name == "on_packet" then
		if e.tag == "mpprobe" and not sam_is_host() then
			local q = parse(e.payload)
			sam_log("mptest: the host asked for step " .. nilable(q.step))
			sam_send_packet(0, "mpreport", clientSnapshot(q.step or "?", tonumber(q.uid), tonumber(q.uidv)))
		elseif e.tag == "mpdone" and not sam_is_host() then
			sam_test_done(1, 0)   -- the verdict is the host's
		elseif e.tag == "mpreport" and sam_is_host() then
			local r = parse(e.payload)
			if r.step then
				r.from = tostring(e.from)
				replies[r.step] = r
			end
		end
		return
	end

	if e.name == "player.on_death" then sam_log("mptest: player " .. nilable(e.player) .. " DIED; what follows about them is worthless") return end
	if e.name == "player.on_spell_learned" then
		seen.spellLearned = e.player
		return
	end
	if e.name == "ui.on_click" then
		seen.click = e.player
		seen.clickWidget = e.widget
		sam_log("mptest: ui.on_click from player " .. nilable(e.player) .. " widget " .. nilable(e.widget))
		return
	end
	if e.name == "on_key_pressed" then
		if e.player ~= nil and e.player ~= 0 then
			seen.key = e.player
			seen.keyName = e.key_name
			sam_log("mptest: on_key_pressed from player " .. nilable(e.player) .. " key " .. nilable(e.key_name))
		end
		return
	end

	if e.name == "game.on_game_start" then
		-- It fires once per player, so it can arrive again while the test is already running.
		if not inflight then
			sam_set_player_data(0, "mptest_done", "")
			sam_set_player_data(0, "mptest_js_ran", "")
			-- A run abandoned by quitting to the menu rather than by the stairs: the per-player
			-- markers are gone by now, so this is where the file locals earn their keep.
			restoreLeftovers()
		end
		return
	end

	if e.name == "game.on_level_entered" then
		-- The latch remembers HOW MANY players the last run measured, not merely that a run
		-- happened. A client that joins mid-game can never make this test fire by itself:
		-- game.on_level_entered does not fire again for the party when somebody joins, and a
		-- client runs no timers, so a latch that just said "done" meant a late joiner could
		-- never be measured at all -- which is the whole "players who join late" half of the
		-- design. Now one staircase after they arrive runs the two-machine section against
		-- them. A floor change that brings NO new player does not re-run it, because the run
		-- levels the joiner up and that cannot be undone.
		local ranWith = num(sam_get_player_data(0, "mptest_done") or "", 0)
		local now = sam_player_count()
		if ranWith > 0 and now <= ranWith then return end
		if ranWith > 0 then
			sam_log("mptest: player count is now " .. tostring(now) .. " (the last run measured "
				.. tostring(ranWith) .. "), so the whole test runs again -- this pass is the late-join path.")
		end
		sam_set_player_data(0, "mptest_done", tostring(now))
		inflight = true
		pass, fail, skip, failures = 0, 0, 0, {}
		replies, seen = {}, {}
		-- Clear the JavaScript half's verdict too, or a re-run would fold in the LAST run's.
		sam_set_player_data(0, "mptest_js_ran", "")
		sam_set_player_data(0, "mptest_js_ok", "")
		sam_set_player_data(0, "mptest_js_why", "")
		-- And put back anything an ABANDONED run left changed. A run that never reached r2
		-- (the party took the stairs in the middle of it) would otherwise leave that species
		-- taking half damage, and that item worth 1000 more, for the rest of the session.
		restoreLeftovers()
		local keep = { mp0 = state.mp0, r1 = state.r1, r2 = state.r2, r3 = state.r3, r4 = state.r4,
			r5 = state.r5, r6 = state.r6, r7 = state.r7, r8 = state.r8, r9 = state.r9,
			r10 = state.r10, r11 = state.r11 }
		state = keep
		sanity(e.player or 0)
	end
end
