-- Barony as a 2D game, in one short script. Three parts: the view, the controls, and a swing of our own.

local REACH, WIDE, REST = 2.2, 1.1, 18   -- tiles, radians to each side, ticks between two swings (50 a second)
local ready = {}                         -- when each player may swing again
local now = 0

local function start(player)
	-- The view: straight lines, no perspective. tilt 0 is a plan from above, 1 shows the front of every wall.
	sam_set_camera_flat(player, { tiles = 20, tilt = 1, outline = 0x120C16FF })
	sam_set_pixel_size(player, 3)
	sam_set_ambient_light(player, 0x707890FF)   -- so nobody walks through a black screen
	-- The controls: the keys push along the screen, the mouse moves a pointer and the player turns to it.
	sam_set_controls(player, { move = "screen", aim = "pointer" })
	-- The Attack key is ours now. The game no longer hears it; on_action_pressed below still does.
	sam_block_input(player, "Attack")
	ready[player] = 0
end

local function swing(player)
	local me, pointer = sam_get_player_uid(player), sam_get_pointer(player)
	if not me or not pointer or now < (ready[player] or 0) or (sam_get_hp(me) or 0) <= 0 then return end
	ready[player] = now + REST
	sam_show_attack(me, "swing")
	local x, y = sam_get_position_precise(me)
	x, y = x / 16, y / 16
	-- The picture hurts nobody. It only shows where the blow lands; the numbers below decide.
	sam_world_image("swing" .. player, "shape:cone", x, y, { radius = REACH, arc = WIDE * 2, angle = pointer.angle,
		color = 0xFFF0C080, life = 0.18, fade_out = 0.15, height = 0.4 }, -1)
	for _, uid in ipairs(sam_find_entities(math.floor(x), math.floor(y), REACH + 1, "monster")) do
		local ex, ey = sam_get_position_precise(uid)
		if ex and sam_is_enemy(me, uid) then
			ex, ey = ex / 16 - x, ey / 16 - y
			local off = (math.atan(ey, ex) - pointer.angle + math.pi) % (2 * math.pi) - math.pi
			if ex * ex + ey * ey < REACH * REACH and math.abs(off) < WIDE then
				sam_deal_damage(uid, math.max(1, sam_get_attack(me) - (sam_get_ac(uid) or 0) // 2), player)
			end
		end
	end
end

function on_event(e)
	if e.name == "on_action_pressed" and e.action == "Attack" then swing(e.player)
	elseif e.name == "game.on_game_start" then ready = {} end   -- a new run begins with the game's own view
end

function on_tick()
	now = now + 1
	for player = 0, 3 do
		if not sam_get_player_uid(player) then ready[player] = nil
		elseif not ready[player] then start(player)   -- also for a friend who joins later
		elseif sam_is_action_held(player, "Attack") then swing(player) end   -- keep the key down to keep swinging
	end
end
