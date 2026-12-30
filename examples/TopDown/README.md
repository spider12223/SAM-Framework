# Top Down

Barony as a 2D game, in about 50 lines. You see the dungeon from above, walk with the movement keys,
aim with the mouse, and one swing hits everything in front of you.

It is a starting point. Three calls do most of the work:

```lua
sam_set_camera_flat(player, { tiles = 20, tilt = 1 })
sam_set_controls(player, { move = "screen", aim = "pointer" })
sam_block_input(player, "Attack")
```

The first draws the game flat, the second steers it like a 2D game, and the third takes the Attack
key away from Barony so the script can answer it. Magic, items, doors and shops go on working: they
use the pointer too.

Things to try:

- `tilt = 0` for a plan straight from above, `turn = math.pi / 4, tilt = 0.7` for the isometric look.
- `sam_set_camera_position(player, x, y)` with `sam_get_room` for a screen that stands still in each room.
- `sam_set_monster_tactics(uid, { attacks = false })` and `sam_show_attack(uid)` to write the enemies' attacks as well.
- `sam_world_image` with `"shape:circle"` and `fill` for a warning on the floor before a blow lands.
