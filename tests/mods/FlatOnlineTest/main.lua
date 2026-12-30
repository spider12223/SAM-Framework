-- The host changes the JOINER's picture and controls, and hears where the joiner points.
--   online FlatOnlineTest --probe hands -- --probe hands
-- The joiner's copy of this script moves its own mouse when told to and says what it sees ("aimed", "saw").
local J = 1
local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   [" .. tostring(saw) .. "]")
end
local function where(p) local x, y = sam_get_position_precise(sam_get_player_uid(p)); if x then return x / 16, y / 16 end end
local function near(a, b, by) return a and b and math.abs(a - b) <= by end
local function turned(a, b) local d = (a - b) % (2 * math.pi); return math.min(d, 2 * math.pi - d) end
local function f(n) return n and string.format("%.2f", n) or "nil" end

-- the joiner
local function joiner(e)
	if e.tag == "aim" then
		local dx, dy = e.payload:match("(%S+) (%S+)")
		local x, y = where(J)
		sam_log("HANDS aim " .. x + dx .. " " .. y + dy)
	elseif e.tag == "look" then
		local x, y = where(J)
		local a, b, p = sam_world_to_screen(J, x, y), sam_world_to_screen(J, x + 1, y), sam_get_pointer(J)
		sam_send_packet(0, "saw", string.format("%s %.3f %.3f %.3f %.3f %.3f %d", sam_get_camera(J).mode, (b.x - a.x) / (a.y * 2 / 9), p and p.x or -1, p and p.y or -1, p and p.angle or -1, sam_get_facing(J), sam_world_image_clear("ring")))
	elseif e.tag == "press" then sam_log("HANDS now hold")
	elseif e.tag == "let go" then sam_log("HANDS now release")
	elseif e.tag == "over" then sam_test_done(1, 0) end
end

-- the host
local saw, pressed, released, x0, y0 = nil, 0, 0, nil, nil
local function tell(tag, text) sam_send_packet(J, tag, text or "") end
local steps, n, turn, wrong = nil, 1, 0, {}
steps = {
	function()
		sam_set_damage_immune(sam_get_player_uid(J), true); sam_set_damage_immune(sam_get_player_uid(0), true)
		check("a bad option is refused before it travels or there", not sam_set_hud_visible("hat", false, 0))
		check("the joiner gets a flat view", sam_set_camera_flat(J, { tiles = 16, walls = 0x202020FF }))
		check("big pixels", sam_set_pixel_size(J, 3))
		check("and a pointer", sam_set_controls(J, { move = "screen", aim = "pointer" }))
		local x, y = where(J)
		check("and a ring around them", sam_world_image("ring", "shape:ring", x, y, { radius = 2 }, J))
		return 40
	end,
	function()   -- round and round, and the host hears every place
		if turn > 1 then   -- the first one goes out before the joiner's picture has settled
			local p, a = sam_get_pointer(J), (turn - 1) * math.pi / 4
			if not (p and turned(p.angle, a) < 0.2) then wrong[#wrong + 1] = f(a) .. "/" .. f(p and p.angle) end
		end
		turn = turn + 1
		if turn > 26 then check("25 places heard one after the other", #wrong == 0, table.concat(wrong, " ")); return 1 end
		local a = (turn - 1) * math.pi / 4
		tell("aim", string.format("%.3f %.3f", 2.5 * math.cos(a), 2.5 * math.sin(a)))
		n = n - 1
		return 30
	end,
	function() tell("aim", "0 -2.5"); return 20 end,
	function() tell("aim", "0 -2.5"); return 40 end,   -- once more, now that the picture has settled
	function() tell("look"); return 40 end,
	function()
		local mode, tile, px, py, angle, facing, rings = saw:match("(%S+) (%S+) (%S+) (%S+) (%S+) (%S+) (%S+)")
		check("16 tiles across on their screen", near(tonumber(tile), 1, 0.22), tile)
		check("they have the ring", tonumber(rings) == 1, rings)
		local p = sam_get_pointer(J)
		check("the host hears where they point", p and near(p.x, tonumber(px), 0.05) and near(p.y, tonumber(py), 0.05), p and f(p.x) .. "," .. f(p.y) .. " they say " .. px .. "," .. py)
		check("which is north of them", p and turned(p.angle, -math.pi / 2) < 0.15, p and f(p.angle))
		check("where they look, here too", turned(sam_get_facing(J), -math.pi / 2) < 0.15, f(sam_get_facing(J)))
		check("the host's own view is the old one", sam_get_camera(0).mode == "vanilla" and sam_world_image_clear("ring", 0) == 0)
		x0, y0 = where(J)
		-- toward the side with more room
		local right = sam_can_stand(sam_get_player_uid(J), math.floor(x0) + 1, math.floor(y0)) and 1 or -1
		sam_hold_input(J, right == 1 and "Move Right" or "Move Left")
		steps.right = right
		return 40
	end,
	function()
		sam_release_input(J)
		local x, y = where(J)
		check("the key goes sideways while they look north", (x - x0) * steps.right > 0.25 and near(y, y0, 0.3), f(x - x0) .. "," .. f(y - y0))
		check("Attack is kept from their game", sam_block_input(J, "Attack"))
		return 30
	end,
	function() tell("press"); return 40 end,
	function() check("the host still hears it", pressed == 1 and sam_is_action_held(J, "Attack"), pressed); tell("let go"); return 40 end,
	function()
		check("and that it was let go", released == 1 and not sam_is_action_held(J, "Attack"), released)
		check("a flat view for everybody", sam_set_camera_flat(-1, true))
		return 20
	end,
	function()
		check("is one for the host too", near(sam_world_to_screen(0, 11, 10).y, sam_world_to_screen(0, 12, 10).y, 0.01))
		check("everything goes back", sam_set_camera_flat(-1, false) and sam_set_controls(J) and sam_block_input(J, "all", false) and sam_set_pixel_size(-1, 1))
		tell("over")
		return 60
	end,
	function() sam_test_done(pass, fail) end,
}

local wait = 80
function on_tick()
	if n < #steps and not where(J) then return end
	wait = wait - 1
	if wait <= 0 and steps[n] then local s = steps[n]; n = n + 1; wait = s() or 1 end
end
function on_event(e)
	if e.name == "on_packet" then
		if e.tag == "saw" then saw = e.payload elseif not sam_is_host() then joiner(e) end
	elseif e.player == J and e.action == "Attack" then
		if e.name == "on_action_pressed" then pressed = pressed + 1 elseif e.name == "on_action_released" then released = released + 1 end
	end
end
