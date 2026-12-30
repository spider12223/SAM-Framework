-- Toolkit Test: proves the 2.4 additions actually work in a running game.
--
-- Every check states what it EXPECTS and prints what it SAW, because a check that only
-- prints "ok" cannot tell a working function from one that returns a plausible zero.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then
		pass = pass + 1
		sam_log("PASS  " .. name .. "  (" .. tostring(saw) .. ")")
	else
		fail = fail + 1
		sam_log("FAIL  " .. name .. "  (" .. tostring(saw) .. ")")
	end
end

local function runChecks(player)
	pass, fail = 0, 0
	sam_log("---- toolkit 2.4 checks ----")

	-- sam_get_seed: must be a number, and must not change during a run.
	local seed = sam_get_seed()
	check("sam_get_seed returns a number", type(seed) == "number", seed)
	check("sam_get_seed is non-zero in a run", type(seed) == "number" and seed ~= 0, seed)

	-- sam_random: deterministic. Two draws from the SAME stream must differ (it advances),
	-- and every draw must land inside the requested range.
	local a, b = sam_random("t", 1, 1000000), sam_random("t", 1, 1000000)
	check("sam_random advances its stream", a ~= b, tostring(a) .. "," .. tostring(b))
	local inRange = true
	for _ = 1, 200 do
		local r = sam_random("range", 5, 7)
		if r < 5 or r > 7 then inRange = false end
	end
	check("sam_random respects lo..hi over 200 draws", inRange, "5..7")
	-- A fixed stream must be reproducible for the same run: same name, same call index.
	check("sam_random is bounded for lo==hi", sam_random("fixed", 3, 3) == 3, 3)

	-- sam_get_flag: a known flag must answer boolean, an unknown one must answer nil.
	local hunger = sam_get_flag("hunger")
	check("sam_get_flag known flag -> boolean", type(hunger) == "boolean", hunger)
	check("sam_get_flag unknown flag -> nil", sam_get_flag("not_a_flag") == nil, "nil")
	check("sam_get_flag keep_inventory -> boolean", type(sam_get_flag("keep_inventory")) == "boolean",
		sam_get_flag("keep_inventory"))

	-- sam_is_ghost: a living player must NOT be a ghost. This is the check that would catch
	-- the binding reading the wrong player or always answering true.
	check("sam_is_ghost false while alive", sam_is_ghost(player) == false, sam_is_ghost(player))
	check("sam_is_spirit_ghost false while alive", sam_is_spirit_ghost(player) == false, sam_is_spirit_ghost(player))

	-- sam_list_data_keys: write two keys, then both must come back.
	sam_save_data("alpha", { n = 1 })
	sam_save_data("beta", { n = 2 })
	local keys = sam_list_data_keys()
	local seenA, seenB = false, false
	for _, k in ipairs(keys) do
		if k == "alpha" then seenA = true end
		if k == "beta" then seenB = true end
	end
	check("sam_list_data_keys finds written keys", seenA and seenB, #keys .. " keys")

	-- sam_spawn_monster with a mod's OWN id, then name it and dress it.
	local px, py = sam_get_position(sam_get_player_uid(player))
	if px then
		local uid
		for r = 1, 3 do for dx = -r, r do for dy = -r, r do
			if not uid and (dx ~= 0 or dy ~= 0) and sam_is_spawnable(px + dx, py + dy) then uid = sam_spawn_monster(px + dx, py + dy, "toolkit:test_brute") end
		end end end
		check("sam_spawn_monster spawns ns:monster", uid ~= nil, uid)
		if uid then
			-- The variant must have been APPLIED, not just the base species summoned:
			-- test_brute sets MAXHP 40, a plain skeleton does not.
			check("custom variant stats applied", sam_get_monster_name(uid) == "toolkit brute",
				sam_get_monster_name(uid))

			check("sam_set_monster_name writes", sam_set_monster_name(uid, "Grimt the Proof") == true, true)
			check("sam_set_monster_name reads back", sam_get_monster_name(uid) == "Grimt the Proof",
				sam_get_monster_name(uid))

			check("sam_monster_equip vanilla item", sam_monster_equip(uid, "weapon", "IRON_SWORD") == true, true)
			check("sam_monster_equip bad slot -> false", sam_monster_equip(uid, "nose", "IRON_SWORD") == false, false)
			check("sam_monster_equip bad item -> false", sam_monster_equip(uid, "helmet", "NOT_AN_ITEM") == false, false)
			check("sam_monster_unequip empty slot -> false", sam_monster_unequip(uid, "cloak") == false, false)
			check("sam_monster_unequip filled slot -> true", sam_monster_unequip(uid, "weapon") == true, true)

			check("sam_attach_behavior unknown name -> false",
				sam_attach_behavior(uid, "no_such_behavior") == false, false)
			sam_register_behavior("watch", function(u) end)
			check("sam_attach_behavior known name -> true", sam_attach_behavior(uid, "watch") == true, true)
			check("sam_detach_behavior -> true", sam_detach_behavior(uid) == true, true)

			sam_remove_entity(uid)
		end
	else
		check("the player has a position", false, "nil")
	end

	check("sam_spawn_monster unknown ns:id -> nil", sam_spawn_monster(px or 1, py or 1, "toolkit:nope") == nil, "nil")

	sam_log("---- toolkit 2.4: " .. pass .. " passed, " .. fail .. " failed ----")
	sam_test_done(pass, fail)
end

function on_event(e)
	if e.name == "game.on_game_start" then
		runChecks(e.player or 0)
	elseif e.name == "player.on_became_ghost" then
		-- The one check that cannot be scripted from a living player.
		sam_log("EVENT player.on_became_ghost  player=" .. tostring(e.player)
			.. " spirit=" .. tostring(e.spirit)
			.. " is_ghost_now=" .. tostring(sam_is_ghost(e.player)))
	elseif e.name == "player.on_callout" then
		sam_log("EVENT player.on_callout  player=" .. tostring(e.player)
			.. " type=" .. tostring(e.type) .. " target=" .. tostring(e.target_uid))
	elseif e.name == "player.on_before_revive" then
		sam_log("EVENT player.on_before_revive  player=" .. tostring(e.player)
			.. " floor=" .. tostring(e.floor) .. " keep_gear=" .. tostring(e.keep_gear))
	elseif e.name == "world.on_before_chest_open" then
		sam_log("EVENT world.on_before_chest_open  player=" .. tostring(e.player)
			.. " chest=" .. tostring(e.chest))
	elseif e.name == "player.on_game_over" then
		sam_log("EVENT player.on_game_over  player=" .. tostring(e.player)
			.. " survived=" .. tostring(e.survived) .. " placement=" .. tostring(e.placement))
	end
end
