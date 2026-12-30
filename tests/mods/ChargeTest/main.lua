-- ChargeTest: the charge, max_charge and fully_charged fields of player.on_before_hit and
-- player.on_hit (asked for on the Workshop page: "a way to tell if a hit was fully charged or the
-- charge amount").
--
--   tools/run_mod_test.sh ChargeTest,ChargeTestJS
--
-- A paralysed, very sturdy goblin stands in front of the player, who is turned to it and swings by scripted
-- input: quick taps until one lands, then swings held until they are fully charged. Every one is checked as it lands:
--
--   * on_before_hit and on_hit report the same three numbers for it;
--   * charge is within 0..max_charge, and max_charge is the vanilla 30 (no Ensemble flute here);
--   * fully_charged is exactly "charge reached max_charge";
--   * the JavaScript on_hit (ChargeTestJS) sees the same three numbers as Lua.
--
-- The run needs both kinds of swing to pass, so a fully_charged that is always 0, or always 1,
-- cannot get through.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local me, px, py
local goblin
local before = nil      -- the on_before_hit of the swing in flight
local lastLuaHit = nil   -- what Lua's on_hit saw, until the JavaScript copy arrives
local hits = 0
local sawTap, sawFull = false, false
local waitLeft = nil
local startIn = nil

local function finish()
	if goblin then sam_remove_entity(goblin) end
	if not sawTap then sam_log("NOT SEEN  a swing that was not fully charged (a quick tap)") end
	if not sawFull then sam_log("NOT SEEN  a fully charged swing (hold attack until the charge is full)") end
	check("both kinds of swing were seen (a tap and a full charge)", sawTap and sawFull,
		"tap " .. tostring(sawTap) .. ", full " .. tostring(sawFull) .. ", " .. hits .. " hit(s)")
	sam_log(string.format("CHARGE RESULT: %d passed, %d FAILED, %d hit(s)", pass, fail, hits))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

local function startChecks()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)
	for r = 1, 4 do
		for dx = -r, r do for dy = -r, r do
			if not goblin and (math.abs(dx) == r or math.abs(dy) == r) and sam_is_spawnable(px + dx, py + dy) then
				goblin = sam_spawn_monster(px + dx, py + dy, "goblin")
			end
		end end
	end
	check("a goblin to hit", goblin ~= nil, tostring(goblin))
	if not goblin then finish(); return end
	sam_apply_monster_effect(goblin, "PARALYZED", 100000)
	sam_set_monster_stat(goblin, "MAXHP", 30000)
	sam_set_monster_stat(goblin, "HP", 30000)
	waitLeft = 3000
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then startIn = 50 end

	if e.name == "player.on_before_hit" and e.player == 0 then
		before = { charge = e.charge, max_charge = e.max_charge, fully_charged = e.fully_charged }
	end

	if e.name == "player.on_hit" and e.player == 0 and goblin and e.target_uid == goblin then
		hits = hits + 1
		local tag = "swing " .. hits .. " "
		local saw = string.format("charge %s / max %s, fully_charged %s, damage %s", tostring(e.charge),
			tostring(e.max_charge), tostring(e.fully_charged), tostring(e.damage))
		sam_log("  " .. tag .. saw)
		check(tag .. "on_hit carries all three fields", type(e.charge) == "number" and type(e.max_charge) == "number"
			and type(e.fully_charged) == "number", saw)
		check(tag .. "max_charge is the vanilla 30", e.max_charge == 30, saw)
		check(tag .. "charge is within 0..max_charge", e.charge and e.max_charge and e.charge >= 0 and e.charge <= e.max_charge, saw)
		check(tag .. "fully_charged is exactly 'charge reached max_charge'",
			e.fully_charged == ((e.charge and e.max_charge and e.charge >= e.max_charge) and 1 or 0), saw)
		check(tag .. "on_before_hit reported the same swing the same way", before ~= nil and before.charge == e.charge
			and before.max_charge == e.max_charge and before.fully_charged == e.fully_charged,
			before and string.format("before: %s / %s, %s", tostring(before.charge), tostring(before.max_charge),
				tostring(before.fully_charged)) or "no on_before_hit")
		before = nil
		if e.fully_charged == 1 then sawFull = true elseif e.fully_charged == 0 then sawTap = true end
		lastLuaHit = { charge = e.charge, max_charge = e.max_charge, fully_charged = e.fully_charged }
	end

	-- ChargeTestJS forwards its own on_hit for the same swing; JS runs after Lua.
	if e.name == "chargetest:js_hit" and lastLuaHit then
		check("swing " .. hits .. " JavaScript on_hit saw the same three numbers", e.charge == lastLuaHit.charge
			and e.max_charge == lastLuaHit.max_charge and e.fully_charged == lastLuaHit.fully_charged,
			string.format("js %s / %s, %s", tostring(e.charge), tostring(e.max_charge), tostring(e.fully_charged)))
		lastLuaHit = nil
	end
end

function on_tick(e)
	if startIn then
		startIn = startIn - 1
		if startIn == 0 then startIn = nil; startChecks() end
		return
	end
	if not waitLeft then return end
	waitLeft = waitLeft - 1
	local gx, gy = sam_get_position_precise(goblin)
	local mx, my = sam_get_position_precise(me)
	if gx and mx then sam_set_facing(0, math.atan(gy - my, gx - mx)) end
	if waitLeft % 150 == 100 then sam_press_input(0, "Attack", sawTap and 100 or 3) end
	if (sawTap and sawFull) or waitLeft <= 0 then
		waitLeft = nil
		finish()
	end
end
