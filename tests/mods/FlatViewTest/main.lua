-- The flat view and everything beside it (sam_view.cpp, sam_world_images.cpp), looked at through what it does:
-- where places land on the screen, where the body goes when a key is pushed, what the pointer is over.
-- Run: --probe hands --floor 3

local pass, fail = 0, 0
local function check(name, ok, seen)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. (seen and ("   [" .. tostring(seen) .. "]") or ""))
end
local function hands(s) sam_log("HANDS " .. s) end
local function me() return sam_get_player_uid(0) end
local function near(a, b, by) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= by end
local function where(u) local x, y = sam_get_position_precise(u); return x / 16, y / 16 end
local function f(n) return type(n) == "number" and string.format("%.2f", n) or tostring(n) end
local function turned(a, b) local d = (a - b) % (2 * math.pi); return math.min(d, 2 * math.pi - d) end

-- 18 tiles across a wide screen of this height; with big pixels the view rounds to whole pixels of the art
local function wide(c) return c.y * 2 * 16 / 9 / 18 end

local tick, bx, by, pressed, swings = 0, nil, nil, 0, 0
function on_event(e) if e.name == "on_action_pressed" and e.action == "Attack" then pressed = pressed + 1 end end

-- a place with floor all around, so nothing stops a walk
local function open_spot()
	local l = sam_get_level_info(); local best, x0, y0 = -1
	for x = 6, l.width - 7, 2 do for y = 6, l.height - 7, 2 do
		local n = 0
		for i = -4, 4 do for j = -4, 4 do local u = sam_get_tile(x + i, y + j); if u and u.walkable and not u.water and not u.lava then n = n + 1 end end end
		local c = sam_get_tile(x, y)
		if n > best and c and c.walkable and #(sam_find_entities(x, y, 1.5) or {}) == 0 then best, x0, y0 = n, x, y end
	end end
	return x0 + 0.5, y0 + 0.5, best
end

local steps = {}
local function at(t, fn) steps[t] = fn end

at(20, function()
	check("a tilt that is no number is refused", not sam_set_camera_flat(0, { tilt = "a lot" }))
	check("a misspelt option too", not sam_set_camera_flat(0, { tile = 20 }))
	check("so are too many tiles", not sam_set_camera_flat(0, { tiles = 500 }))
	check("nothing of a refused call stays", sam_get_camera(0).mode == "vanilla")
	check("an unknown way to aim is refused", not sam_set_controls(0, { aim = "nose" }))
	check("a pointer picture that is not there too", not sam_set_controls(0, { aim = "pointer", pointer = "nope.png" }))
	check("an unknown HUD part too", not sam_set_hud_visible("hat", false))
	check("an unknown shape too", not sam_world_image("a", "shape:pear", 1, 1))
	check("a picture that is not there too", not sam_world_image("a", "nope.png", 1, 1))
	check("an unknown option too", not sam_world_image("a", "dot.png", 1, 1, { colour = 1 }))
	check("an action nobody can block too", not sam_block_input(0, "Pause Game"))
	local n; bx, by, n = open_spot()
	sam_log("spot " .. bx .. "," .. by .. " with " .. n .. " open tiles around")
	sam_set_position(me(), math.floor(bx), math.floor(by)); sam_set_facing(0, 0)
	for _, u in ipairs(sam_get_nearby_entities(me(), 12) or {}) do if u ~= me() then sam_remove_entity(u) end end
end)

-- from the eyes: a small field of view pushes things outward
local seen
at(40, function() seen = sam_world_to_screen(0, bx + 4, by + 1, 0.5); check("ahead and to the right is right of the middle", seen.x > 660 and seen.on_screen, f(seen.x)); check("a narrow view is taken", sam_set_camera_fov(0, 25)) end)
at(44, function() hands("mark spyglass") end)
at(46, function()
	local close = sam_world_to_screen(0, bx + 4, by + 1, 0.5)
	check("and pushes it further out", close.x - 640 > (seen.x - 640) * 1.8, f(seen.x) .. " to " .. f(close.x))
	check("what is behind is behind", sam_world_to_screen(0, bx - 4, by, 0.5).behind == true)
	check("the player's own view comes back", sam_set_camera_fov(0))
end)
at(52, function() check("exactly", near(sam_world_to_screen(0, bx + 4, by + 1, 0.5).x, seen.x, 3)); hands("mark eyes") end)

at(55, function() check("the flat view is taken", sam_set_camera_flat(0, { tiles = 18, walls = 0x141822FF, edges = 0x8894B8FF })); check("big pixels too", sam_set_pixel_size(0, 3)) end)
at(65, function()
	local c, e, s, h, far = sam_world_to_screen(0, bx, by), sam_world_to_screen(0, bx + 1, by), sam_world_to_screen(0, bx, by + 1), sam_world_to_screen(0, bx, by, 1), sam_world_to_screen(0, bx + 5, by - 3)
	check("the player is in the middle", near(c.x, 640, 4) and near(c.y, c.y > 400 and 450 or 360, 4), f(c.x) .. "," .. f(c.y))
	local w = e.x - c.x
	check("18 tiles fit across the screen", near(w, wide(c), wide(c) * 0.2), f(w))
	check("east is right and south is down, as far", near(e.y, c.y, 0.5) and near(s.x, c.x, 0.5) and near(s.y - c.y, w, 0.5))
	check("no perspective: five tiles are five times one", near(far.x - c.x, 5 * w, 0.5) and near(c.y - far.y, 3 * w, 0.5))
	check("a tile of height goes a tile up the screen", near(c.y - h.y, w, 0.5), f(c.y - h.y))
	hands("mark flat")
end)
at(70, function() check("half the tilt", sam_set_camera_flat(0, { tilt = 0.5, turn = math.pi / 4 })) end)
at(76, function()
	local c, e, h = sam_world_to_screen(0, bx, by), sam_world_to_screen(0, bx + 1, by), sam_world_to_screen(0, bx, by, 1)
	local w = math.sqrt((e.x - c.x) ^ 2 + (e.y - c.y) ^ 2)
	check("shows half the height, and the tiles stayed", near((c.y - h.y) / w, 0.5, 0.02) and near(w, wide(c), wide(c) * 0.2), f((c.y - h.y) / w))
	check("turned: east goes half down", near(e.x - c.x, w * 0.707, 1) and near(math.abs(e.y - c.y), w * 0.707, 1), f(e.x - c.x) .. "," .. f(e.y - c.y))
	hands("mark turned")
end)
at(80, function() sam_set_camera_flat(0, { tilt = 1, turn = 0 }); check("controls for the screen", sam_set_controls(0, { move = "screen", aim = "pointer", pointer = "dot.png", pointer_size = 24 })) end)

-- the pointer
at(90, function() hands("aim " .. bx .. " " .. (by - 3)) end)
at(94, function() hands("aim " .. bx .. " " .. (by - 3)) end)
at(100, function()
	check("looking where the pointer is: north", turned(sam_get_facing(0) or 9, -math.pi / 2) < 0.1, f(sam_get_facing(0)))
	check("the pointer's angle says the same", turned(sam_get_pointer(0).angle, -math.pi / 2) < 0.1)
	sam_hold_input(0, "Move Right")
	sam_world_image("w", "shape:ring", bx, by, { radius = 2, color = 0xFF4030FF })
	sam_world_image("c", "shape:cone", 0, 0, { follow = me(), turn_with = true, radius = 3, arc = 1.2, color = 0xFFD040A0, fill = 0.5 })
end)
at(130, function()
	local x, y = where(me())
	check("the right key goes right while they look north", x - bx > 1.2 and near(y, by, 0.35), f(x - bx) .. "," .. f(y - by))
	hands("mark walk")
	sam_release_input(0)
end)
at(150, function() local x, y = where(me()); hands("aim " .. (x - 2) .. " " .. (y + 2)) end)
at(154, function() local x, y = where(me()); hands("aim " .. (x - 2) .. " " .. (y + 2)) end)
at(160, function()
	local x, y = where(me()); local p = sam_get_pointer(0)
	-- the hands aim at a spot 0.35 above the floor, which the floor behind it is drawn at too
	check("the pointer is where the mouse put it", near(p.x, x - 2, 0.15) and near(p.y, y + 2 - 0.35, 0.2), f(p.x - x) .. "," .. f(p.y - y))
	local s = sam_world_to_screen(0, p.x, p.y)
	check("and its pixels are that place's pixels", near(p.screen_x, s.x, 1.5) and near(p.screen_y, s.y, 1.5), p.screen_x .. "," .. p.screen_y)
end)

-- a creature under the pointer
local rat
at(165, function() local x, y = where(me()); rat = sam_spawn_monster(math.floor(x) - 2, math.floor(y) - 1, "rat"); sam_apply_monster_effect(rat, "PARALYZED", 3000) end)
at(172, function() local x, y = where(rat); hands("aim " .. x .. " " .. y) end)
at(176, function() local x, y = where(rat); hands("aim " .. x .. " " .. y) end)
at(182, function()
	check("the pointer names the creature under it", sam_get_pointer(0).uid == rat, tostring(sam_get_pointer(0).uid))
	hands("mark rat")
	check("Attack is kept from the game", sam_block_input(0, "Attack"))
	pressed = 0
	hands("now hold")
end)
at(188, function()
	check("the script still hears the key", pressed == 1 and sam_is_action_held(0, "Attack"), pressed)
	check("the game does not swing", sam_get_hp(rat) == sam_get_max_hp(rat))
	hands("now release")
end)
at(192, function() check("let go is heard too", not sam_is_action_held(0, "Attack")); check("and given back", sam_block_input(0, "all", false)) end)

-- pictures and the HUD
at(196, function()
	check("the same picture twice is one", sam_world_image("w", "dot.png", bx, by, { size = 1 }) and sam_world_image_clear("w") == 1)
	check("one that is not there is none", sam_world_image_clear("w") == 0)
	sam_world_image("a", "dot.png", bx, by, { life = 0.2, frames = 2, fps = 20, stand = true }); sam_world_image("b", "shape:line", bx, by, { length = 3, width = 0.5, angle = 1 })
	for _, p in ipairs { "hp", "mp", "xp", "hotbar", "minimap", "effects", "enemy_bar", "prompts", "log" } do check("the " .. p .. " can go", sam_set_hud_visible(p, false)) end
end)
at(225, function()
	check("a picture leaves when its life is over", sam_world_image_clear("a") == 0)
	hands("mark bare")
	check("all of them at once: the line and the cone", sam_world_image_clear() == 2)
	check("the HUD comes back", sam_set_hud_visible("all", true))
	check("the least light is taken", sam_set_ambient_light(0, 0x586080FF))
end)
at(232, function() hands("mark light"); check("and given up", sam_set_ambient_light(0)) end)

-- rooms
at(235, function()
	local x, y = where(me()); local r = sam_get_room(x, y, 300)
	local inside, walk = false, true
	for _, t in ipairs(r.floor) do
		if t.x == math.floor(x) and t.y == math.floor(y) then inside = true end
		local u = sam_get_tile(t.x, t.y); if not u or not u.walkable or t.x < r.x1 or t.x > r.x2 or t.y < r.y1 or t.y > r.y2 then walk = false end
	end
	check("the player's room holds the player", inside, r.tiles .. " tiles, " .. #r.doors .. " doors, " .. #r.gaps .. " gaps, closed " .. tostring(r.closed))
	check("and only floor inside its corners", walk and #r.floor > 10)
	check("no more than asked for", #sam_get_room(x, y, 12).floor <= 12 and sam_get_room(x, y, 12).closed == false)
	check("there is no room inside a wall", sam_get_room(0, 0) == nil)
	check("the view goes back", sam_set_camera_flat(0, false) and sam_set_pixel_size(0, 1) and sam_set_controls(0))
end)
at(245, function()
	check("with perspective again", sam_get_pointer(0) ~= nil and sam_get_camera(0).pitch < 1.2, f(sam_get_camera(0).pitch))
	hands("mark back")
end)
-- the hint beside something you can use: "prompts" is that too, and only that
local hint, chat, gx, gy
at(247, function()
	sam_set_controls(0, { aim = "pointer", reach = 6 }); sam_set_camera_flat(0, { tiles = 18 })
	sam_set_position(me(), math.floor(bx), math.floor(by)); sam_set_ambient_light(0, 0xA0A0A0FF)
	gx, gy = math.floor(bx) + 1, math.floor(by); sam_spawn_item(gx, gy, "GEM_RUBY")
end)
for _, t in ipairs { 262, 266, 270 } do at(t, function() local it = sam_find_entities(gx, gy, 1.4, "item")[1]; if it then local u, v = where(it); hands(("aim %.2f %.2f"):format(u, v)) end end) end
at(280, function() hands("look"); hands("mark hint") end)
at(290, function() check("the hint is there first", (hint or ""):find("ick up") ~= nil, hint); hint = nil; check("the messages show", chat == "shown", chat); sam_set_hud_visible("prompts", false); sam_set_hud_visible("log", false) end)
at(294, function() hands("look") end)
at(304, function() check("and gone with the prompts", hint == "", hint); hint = nil; check("the messages are gone too", chat == "hidden", chat); sam_set_hud_visible("all", true) end)
at(308, function() hands("look") end)
at(318, function() check("and back", (hint or ""):find("ick up") ~= nil, hint); sam_set_camera_flat(0, false); sam_set_controls(0) end)
at(322, function() sam_test_done(pass, fail) end)
local pressed_event = on_event
function on_event(e) if e.name == "on_packet" and e.tag == "look" then hint, chat = e.payload:match("hint=([^\n]*)") or "no line", e.payload:match("log=([^\n]*)") else pressed_event(e) end end

function on_tick()
	if sam_get_floor() ~= 3 then return end
	tick = tick + 1
	if tick < 20 then return end
	if steps[tick] then steps[tick]() end
end
