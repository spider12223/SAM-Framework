-- Every function, with arguments that make no sense. A mistake in a mod may cost it an error in the
-- log, never the player's game, so what is checked is that the last line is reached.

-- These end the run, change the level or change how fast it all goes.
local LEAVE = { sam_test_done = true, sam_travel_to_level = true, sam_travel_to_map = true, sam_set_game_speed = true }

local BAD = {
	{},
	{ nil, nil, nil, nil, nil, nil, nil, nil },
	{ "x", "x", "x", "x", "x", "x", "x", "x" },
	{ true, true, true, true, true, true, true, true },
	{ {}, {}, {}, {}, {}, {}, {}, {} },
	{ -1, -1, -1, -1, -1, -1, -1, -1 },
	{ 0 / 0, 0 / 0, 0 / 0, 0 / 0, 0 / 0, 0 / 0 },
	{ math.huge, math.huge, math.huge, math.huge, math.huge },
	{ 0, "x", {}, -1, true, "", 2.5, "x" },
	{ "", 0, "x", {}, -1, true, 2.5, 0 },
	{ 0, print, print, print, print },
}

local names, at, calls = {}, 1, 0
for name, value in pairs(_G) do
	if name:sub(1, 4) == "sam_" and type(value) == "function" and not LEAVE[name] then names[#names + 1] = name end
end
table.sort(names)

function on_tick()
	for _ = 1, 12 do
		local name = names[at]
		if not name then
			if at == #names + 1 then
				at = at + 1
				sam_log(("[PASS] %d functions took %d senseless calls and the game still runs"):format(#names, calls))
				sam_test_done(#names > 400 and 1 or 0, #names > 400 and 0 or 1)
			end
			return
		end
		sam_log("calling " .. name)   -- after a crash, the last line of the log names the function
		for _, arguments in ipairs(BAD) do
			calls = calls + 1
			pcall(_G[name], table.unpack(arguments, 1, 8))
		end
		at = at + 1
	end
end
