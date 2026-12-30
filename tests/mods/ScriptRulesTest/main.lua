-- What a script may rely on. The old_knight half is a script from before 2.7.0: it quotes the class's
-- display name and never its id (so this file must not contain that id in quotes either).
local pass, fail, tick, step, mob = 0, 0, 0, 0, nil
local calls, inner, js = {}, nil, {}

local function check(name, ok, got)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log(string.format("%s  %s   (%s)", ok and "PASS" or "FAIL", name, tostring(got)))
end
local function hp() return sam_get_monster_stat(mob, "HP") end
local function lost(damage) local before = hp(); sam_deal_damage(mob, damage); return before - hp() end
local function fire(name, times) for _ = 1, times do sam_fire_hook(name, {}) end end

function on_event(e)
	calls[e.name] = (calls[e.name] or 0) + 1
	if e.name == "scriptrules:js" then js[e.what] = e.n end
	if e.name == "scriptrules:boom" then local nothing = nil; nothing.x = 1 end
	if e.name == "on_monster_damaged" and e.monster_uid == mob and e.damage == 12 and not inner then
		inner = 0
		inner = lost(5)
	end
end

local steps = {
	function()   -- whose class is it
		if sam_is_class(0, "New Mage") then
			check("a script that knows the class's id gets the id", sam_get_class(0) == "scriptrules:new_mage", sam_get_class(0))
			check("sam_is_class takes the id, in any case", sam_is_class(0, "ScriptRules:New_Mage"))
		else
			check("an old script gets the display name it compares with", sam_get_class(0) == "Old Knight", sam_get_class(0))
			check("sam_is_class takes the display name, in any case", sam_is_class(0, "old knight"))
		end
		check("sam_is_class is false for another class", sam_is_class(0, "monk") == false)
		check("sam_is_class is false for no class at all", sam_is_class(0, "scriptrules:nobody") == false)
		check("sam_is_class is false for a player who is not there", sam_is_class(99, "monk") == false)
		sam_fire_hook("scriptrules:ask", {})
		check("another mod gets the id", js.id == 1, js.id)
		check("sam_is_class in JavaScript", js.is == 1, js.is)

		sam_set_stat(0, "GOLD", 41.9)
		check("a fraction where a whole number is meant is cut", sam_get_stat(0, "GOLD") == 41, sam_get_stat(0, "GOLD"))

		local x, y = sam_get_position(sam_get_player_uid(0))
		for _, d in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do mob = mob or sam_spawn_monster(math.floor(x) + d[1], math.floor(y) + d[2], "troll") end

		-- The first-person hands are entities the game draws at the corner of the map and keeps pointers to.
		local found = #sam_find_entities(0, 0, 1)
		check("a search never finds the first-person hands", found == 0, found)
		local hands, gone = 0, 0
		for uid = 1, mob do
			local hx, hy = sam_get_position(uid)
			if hx and math.abs(hx) < 1 and math.abs(hy) < 1 then
				hands = hands + 1
				if sam_remove_entity(uid) then gone = gone + 1 end
			end
		end
		check("and no script can remove one", hands >= 3 and gone == 0, hands .. " there, " .. gone .. " removed")
	end,
	function()   -- one event inside another
		check("12 is 12", lost(12) == 12 + (inner or 0), inner)
		check("5 dealt from inside that hit is 5, not 12", inner == 5, inner)
		check("a JavaScript handler that fires an event of its own leaves the hit alone", lost(7) == 7)

		fire("scriptrules:boom", 5)   -- errors
		check("the first three errors skip a call each, then that event is off", calls["scriptrules:boom"] == 3, calls["scriptrules:boom"])
		fire("scriptrules:fine", 2)
		check("the script's other events still arrive", calls["scriptrules:fine"] == 2, calls["scriptrules:fine"])
		fire("scriptrules:boom_js", 5)
		sam_fire_hook("scriptrules:ask", {})
		check("the same in JavaScript", js.booms == 3, js.booms)
		fire("scriptrules:loop", 2)
		check("a script that never ends is stopped at once", calls["scriptrules:looping"] == 1, calls["scriptrules:looping"])
		sam_travel_to_level(2)
	end,
	function()   -- a new floor
		fire("scriptrules:boom", 1)
		check("on the next floor the event is back", calls["scriptrules:boom"] == 4, calls["scriptrules:boom"])
		fire("scriptrules:boom_js", 1)
		sam_fire_hook("scriptrules:ask", {})
		check("and in JavaScript", js.booms == 4, js.booms)
		fire("scriptrules:loop", 1)
		check("the endless script stays stopped", calls["scriptrules:looping"] == 1, calls["scriptrules:looping"])
		sam_log(string.format("SCRIPT RULES RESULT: %d passed, %d FAILED", pass, fail))
		sam_test_done(pass, fail)
	end,
}

function on_tick()
	tick = tick + 1
	if tick % 60 ~= 0 or not steps[step + 1] then return end
	if step == 2 and sam_get_floor() ~= 2 then return end
	step = step + 1
	steps[step]()
end
