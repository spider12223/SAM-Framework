# Worlds and Assets

Four things S.A.M mods can do that almost nobody knows about, because they were never
written down. Two of them need no framework support at all: they work because a mod folder
is mounted ahead of the game's own files, so anything you ship wins.

1. [Ship your own dungeon](#ship-your-own-dungeon)
2. [Replace any texture or font](#replace-any-texture-or-font)
3. [Your own walls, floors and skies](#your-own-walls-floors-and-skies-new-in-3190)
4. [Make your own lava and water](#make-your-own-lava-and-water)

At the end: [driving monsters from a script](#driving-monsters-from-a-script), which is new
in 1.10.2.

---

## Ship your own dungeon

Barony's level generator is simpler than it looks. To build a floor it does two things:

1. loads `maps/<set>.lmp` as an open, fully floored arena
2. stamps the prefab rooms `maps/<set>00.lmp`, `<set>01.lmp`, `<set>02.lmp` ... into that
   arena at random until it runs out of space

That is the whole algorithm. Which means **a mod can ship an entire procedurally generated
dungeon branch as data**, with no scripting and no engine support.

### The smallest possible branch

Three files in your mod folder:

```
maps/verdant.lmp      the arena: an open floored rectangle, nothing else
maps/verdant00.lmp    always placed first, so this is your entrance room
maps/verdant01.lmp    one more room
```

Two rooms is the minimum. Below that the generator refuses to run.

Build all three in Barony's own level editor. The arena is just a large empty floor: the
generator writes rooms on top of it, so anything you leave in there stays as background.

### Rooms repeat

A room is not consumed when it is used. The generator picks from your list over and over
until the arena is full, so adding rooms increases **variety**, not density. Ten rooms does
not mean ten rooms per floor.

Room sizes are free-form. They only have to be multiples of 7 if you set the adjacent-rooms
flag on the map.

### Reaching your dungeon

Place a **custom portal** in any map with the level editor and set its destination to your
levelset name (`verdant`). When a player steps through, S.A.M sees that `verdant00.lmp`
exists, recognises it as a generated set rather than a single map, and generates a floor.

This is the part that needed engine support, and it is the only part. Before 1.10.2 a portal
could only reach one fixed map, so a generated branch loaded its bare arena and looked like
an empty room.

You do **not** need to edit `levels.txt`. That matters, because `levels.txt` is one file:
if two mods both rewrote it, the last one to load would silently win.

Multi-floor branches chain naturally. Put a portal to the next levelset inside one of the
rooms.

### From a script: towns, exits and coming back (new in 3.17.0)

A script can do the same without the editor. `sam_travel_to_map("verdant")` takes the party
there, and `sam_spawn_exit` puts a way there on any tile:

```lua
sam_spawn_exit(x, y, { map = "verdant", label = "Go to town" })          -- a trap door
sam_spawn_exit(x, y, { floor = 7, seed = seed7, look = "portal" })       -- back to the floor 7 they left
```

- **The same floor again.** A floor is made anew each time, with new rooms unless the run was
  started from a seed. Keep `sam_get_map_seed()` while the
  party is there and pass it as `seed` to get the same rooms back. What was taken or killed is
  not remembered.
- **Safe places.** `sam_set_map_flag("no_digging")` and `sam_set_map_flag("no_hunger")` for the
  map, `sam_set_monster_allegiance(uid, "peaceful")` for its people.
- **Asking first.** `player.on_before_exit` may refuse any way off a floor, the game's own
  included, or send the party somewhere else instead.
- **Saves.** A run saved on a named map continues there.

[`examples/TownHub`](../examples/TownHub) is all of it in one small mod.

- **Floors past the last one (new in 3.18.0).** The game ends on floor 35, but `sam_travel_to_map` takes any
  map as any floor up to 250: `sam_travel_to_map("mine", { floor = 36 })`. Winning asks first as well, as
  `player.on_before_exit` with `kind` "victory". [`examples/EndlessMode`](../examples/EndlessMode) does both.

### A map that runs a script (new in 3.17.0)

In the level editor, put this in a **Text Source**:

```
@script @sam=mymod:ambush,3,goblin
```

When it gets power (a pressure plate, a switch, a signal timer), your script hears
`world.on_map_script`; add `@triggerif=always` to run it when the floor starts.

```lua
if e.name == "world.on_map_script" and e.script == "mymod:ambush" then
    local count, kind = e.args:match("(%d+),(%a+)")   -- "3,goblin"
    for i = 1, tonumber(count) do sam_spawn_monster(e.x, e.y, kind) end
end
```

There can be no spaces inside the tag. `@attached.sam=mymod:name` runs once for each thing the script is
attached to and gives its `uid`.

### What you get for free

- **Secret exits.** Add `secret%: N` and the engine looks for `<set>secret.lmp`.
- **Treasure vaults.** Files named `<set>_lockNN.lmp` are picked up automatically.
- **Which monsters spawn.** Add an entry to your `monstercurve.json`, keyed on the map name.
- **Shops, darkness, minotaurs.** All data, via `gameplaymodifiers.json`.
- **The ceiling and skybox.** Both are set in the map file itself.

### Traps to know about

**Name your levelset something neutral.** Several parts of the engine match on the *start*
of a map name to decide monsters and music. A branch called `Hell Something` will inherit
hell behaviour you did not ask for. `verdant` is fine; `Sanctum` is not.

**Keep the name short.** Under 100 characters. It travels to multiplayer clients in a fixed
buffer.

**Steam achievements switch off** on any floor built from a mod-supplied map. That is
Barony's normal modded-content behaviour, not a bug.

---

## Replace any texture or font

Your mod folder is mounted **ahead of** the game's own files. Anything you ship at the same
path as a game file is used instead of it, with no declaration and no framework support.

```
images/ui/HUD/hotbar/HUD_Quickbar_Slot_Box_02.png     replaces the hotbar's slot box
lang/en.ttf                                           replaces the game font
```

There are about 4,700 images under `images/ui` alone, and every one of them can be replaced
this way. There is no checksum anywhere in the pipeline to fight.

Two caveats:

- **Linux and Steam Deck are case-sensitive.** `Images/UI/Foo.png` and `images/ui/foo.png`
  are the same file on Windows and different files on a Deck. Match the game's casing
  exactly or your pack works for you and nobody else.
- Replacing art affects **every** mod and the base game, so keep a resource pack in its own
  mod rather than bundling it with content.

### Recolour it instead (new in 3.17.0)

If all you want is another colour, ship no art at all:

```lua
sam_set_ui_color("images/ui/HUD/hotbar/*", 0xFF33CCFF)   -- a neon pink action bar
```

That is a whole mod: see [`examples/NeonHotbar`](../examples/NeonHotbar). `sam_set_ui_image` swaps
a picture while the game runs. Both take one picture's path, or the start of one and `*`.

---

## Your own walls, floors and skies (new in 3.19.0)

Replacing `images/tiles/GrayBrick.png` changes that brick in the whole game. If you want walls that
only your own places have, add tiles instead. In `mod.json`:

```json
"tiles": [
  { "id": "mymod:canyon_wall", "file": "tiles/canyon_wall.png" },
  { "id": "mymod:canyon_sky", "file": "tiles/canyon_sky.png" },
  { "id": "mymod:pool", "frames": ["tiles/pool_a.png", "tiles/pool_b.png"], "liquid": "water" }
],
"paint_maps": {
  "canyon": { "GrayBrick": "mymod:canyon_wall", "sand": "mymod:canyon_sky", "water1": "mymod:pool" }
}
```

- **`tiles`** are your pictures: 32 by 32 pixels, any other size is scaled. `frames` (up to 8) makes one
  move. `liquid` is `"water"`, `"lava"` or `"none"`; left out, the file name decides, as for the game's own.
- **`paint_maps`** says what the game's tiles turn into on one map. Barony's editor does not know your
  tiles, so build the map with the game's, `GrayBrick` for the walls for example, and say here what they
  become. It covers walls, floors, ceilings and the sky, and the map's rooms too: `canyon` also paints
  `canyon00`, `canyon01` and `canyonsecret`. The game's own maps work as well: `"mine"` is the Mines.
- **From a script**, `sam_tile_id("mymod:canyon_wall")` is the number `sam_set_tile` takes, so a wall
  can change while people play.

A tile is named by its file in `images/tiles`, without the folder and `.png`. A name nobody has is
reported in `sam_log.txt`, and a picture that cannot be read is drawn pink. The game holds 1024 tiles
and has 456 itself; all mods share the rest, and every frame counts as one. Lava of your own burns and
bubbles, but does not get the extra glow the game draws over its own.

[`examples/WaveArena`](../examples/WaveArena) has two arenas made this way.

---

## Make your own lava and water

This one is unusual: **the behaviour comes from the filename**, not from any table.

When the game loads its tile list it looks at each tile's image path and decides:

| The filename contains | The tile becomes |
|---|---|
| `lava` | real lava: it burns, and monsters refuse to path across it |
| `water` or `swimtile` | real water: you swim, and it slows you |
| ends in a digit | an animation frame |

So a tile image you ship called `mytiles/green_lava_pool.png` is not lava-*coloured*. It is
lava, in about ninety-five places in the engine, including pathfinding. Monsters will walk
around it without a line of AI code.

That makes custom biomes far cheaper than they sound. An acid marsh is a water tile with
different art plus a script that damages anyone standing in it.

---

## Driving monsters from a script

New in 1.10.2, and worth understanding *why* it is shaped this way.

Barony has **no per-species AI**. There is one large shared state machine that every
creature runs, with occasional exceptions for particular types. A troll and a rat run the
same code. This is why a custom monster built on a bat moves like a bat: not because it
inherited a bat brain, but because there is only one brain and nobody could steer it.

These four functions are that steering. They are thin wrappers over machinery the engine
already had, so they behave exactly like the game's own movement.

```lua
sam_monster_path_to(uid, tileX, tileY)  -- real pathfinding, returns false if unreachable
sam_monster_face(uid, tileX, tileY)     -- turn to look at a tile
sam_monster_attack(uid)                 -- swing now, with the right pose for its weapon
sam_monster_charge(uid, ticks)          -- straight-line charge
```

Coordinates are **tile** coordinates, matching `sam_get_position`.

`sam_monster_charge` drives a charge behaviour that has been sitting in the engine fully
written and completely unreachable. It aims at the monster's target if it can see it, and
otherwise charges along its current facing, so face it first to aim. It stops on its own
when the time runs out or the instant it hits anything, so you cannot wedge a monster in a
wall with it.

A boss that lines up and charges, in nine lines:

```lua
local ME = 0

function on_tick(e)
  for _, uid in ipairs(sam_get_nearby_entities(sam_get_player_uid(ME), 20)) do
    if sam_monster_has_trait(uid, "boss") and math.random(120) == 1 then
      local px, py = sam_get_position(sam_get_player_uid(ME))
      sam_monster_face(uid, px, py)
      sam_monster_charge(uid, 60)
    end
  end
end
```

All four are host-only. In multiplayer they run on the host and the result replicates
normally. Use `sam_is_host()` to branch instead of letting a client spam the log:

```lua
if not sam_is_host() then return end
```

`sam_player_count()` and `sam_local_player()` are the other two halves of that. Note that
`sam_local_player()` is **not** always 0 on a client, which is the assumption most
mods tested only in singleplayer quietly bake in.
