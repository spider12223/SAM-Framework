# 2D games in Barony (new in 3.20.0)

A mod can turn Barony into a 2D game: the picture, the steering and the fighting. Every piece works
by itself, so take one or all of them. [`examples/TopDown`](../examples/TopDown) is all of it in about
50 lines, ready to copy.

## The picture

```lua
sam_set_camera_flat(player, { tiles = 20, tilt = 1 })
```

The dungeon is drawn without perspective, so a tile is the same size anywhere on the screen.

| Look | Options |
|---|---|
| 2D adventure: you see the front of every wall | `tilt = 1` |
| Plan from straight above | `tilt = 0` |
| Isometric | `tilt = 0.7, turn = math.pi / 4` |
| A fixed screen for each room | any of these, then `sam_set_camera_position(player, x, y)` |

`tiles` is how much you see: 12 is close, 30 is far. `outline = 0x120C16FF` draws a thin line around
every creature, which makes small bodies stand out from the floor.

`sam_set_pixel_size(player, 3)` draws the world in big square pixels. Text and menus stay sharp.

`sam_set_ambient_light(player, 0x707890FF)` keeps dark places from being black. Monsters still see
the player exactly as well as before.

## The steering

```lua
sam_set_controls(player, { move = "screen", aim = "pointer" })
```

The movement keys push up, down, left and right on the screen, and the mouse moves a pointer. The
player turns to it, and attacks, throws, casts and uses things toward it. On a controller the right
stick points. `sam_get_pointer(player)` tells your script the place, the angle and the creature under
it.

## Your own attacks

Take the key away from the game and answer it yourself:

```lua
sam_block_input(player, "Attack")

function on_event(e)
	if e.name == "on_action_pressed" and e.action == "Attack" then
		sam_show_attack(sam_get_player_uid(e.player), "swing")   -- the move alone, it hurts nobody
		-- now find who stands in front and call sam_deal_damage
	end
end
```

Enemies can do the same. `sam_set_monster_tactics(uid, { attacks = false })` lets one hunt and walk as
always without striking, so your script decides when it strikes and what that looks like.

## Pictures and warnings in the world

`sam_world_image` puts a picture or a shape on the floor or in the air: a bullet, a slash, a shadow, or a
warning before a blow lands.

```lua
-- a circle that fills up for 0.6 seconds, and then the blow
sam_world_image("slam", "shape:circle", x, y, { radius = 2, color = 0xFF5030A0, fill = 0.6, life = 0.65 }, -1)
```

It is only a picture. Check who stands in it with your own numbers when the time is up. It moves by
itself, so give a bullet its `vx`, `vy` and `life` once instead of moving it every tick.

## Rooms

`sam_get_room(x, y)` answers with the room a place is in: its corners, its doors, its openings and its
floor. In a doorway or a passage one tile wide there is no room.

Before you send a player somewhere, ask whether they can walk there:

```lua
sam_tiles_connected(x1, y1, x2, y2, false, true)   -- the last true: shut gates and locked iron doors count
```

## Online

The host's script does all of this for every player: name the player, and the call travels to their
machine. Each player can have another view of the same game. Players who join need S.A.M, as always.

## Good to know

- Everything goes back to normal when a new run starts or the mod unloads, so set it up again for each run.
- `sam_set_hud_visible("hp", false)` hides one of the game's own bars, to draw yours in its place.
- `sam_play_music("game:minotaur")` plays Barony's own music, so a boss needs no music file of yours.
- One call of your script may take 500,000 steps. Looking through a whole floor in one tick can pass
  that: spread it over a few ticks.
