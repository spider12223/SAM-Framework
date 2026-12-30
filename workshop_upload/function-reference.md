# S.A.M function reference

Every script function the framework exposes: **442 functions** and **119 events**.
All of them work identically in Lua, JavaScript and TypeScript.

This page is generated from the API definition, so it cannot fall behind the code. If a
function is missing here it is missing from the framework.

## Multiplayer

Your script's runtime code (its events, on_tick and timers) runs on the **host**. You name
players by index, and S.A.M carries each call to the machine it has to run on. Every function
below ends with a **Multiplayer:** line that starts with one of seven kinds. The game enforces
the kind, so the line is always what really happens:

| kind | what it means for your script |
|---|---|
| `host` (205) | Runs on the host, where your events and timers already run. A client's call is refused with a one-time warning. The result reaches every player. |
| `owner` (18) | Changes something that lives on the player's own machine (their backpack, their spells). Call it on the host; S.A.M carries it to that player's machine. |
| `screen` (47) | Shows something on one player's screen. Name the player, or leave it out inside an event about a player; -1 means every player. S.A.M carries it to their machine. |
| `read` (53) | Reads a player. The host can read everyone; a client can read only its own player. |
| `all` (17) | Changes a table every machine keeps (class and item patches, species resists). A host call runs everywhere and reaches players who join later. |
| `local` (32) | Answers for the machine running it: its clock, its files, its music. |
| `any` (70) | The same answer on every machine. Safe anywhere. |

Every event ends with a **Multiplayer:** line that says which machine it fires on and for
whom. The whole model, with examples, and how to test co-op on one computer:
[multiplayer.md](multiplayer.md).

For guides and worked examples, see [scripting-reference.md](scripting-reference.md).

## Contents

- [Camera](#camera) (13)
- [Combat](#combat) (21)
- [Context](#context) (13)
- [Custom events](#custom-events) (2)
- [Damage](#damage) (10)
- [Entities](#entities) (11)
- [Game content](#game-content) (5)
- [HUD](#hud) (5)
- [Hooks](#hooks) (2)
- [Input](#input) (14)
- [Inventory](#inventory) (40)
- [Live patching](#live-patching) (6)
- [Lobby](#lobby) (4)
- [Logging](#logging) (3)
- [Loot](#loot) (12)
- [Mechanisms](#mechanisms) (4)
- [Monsters](#monsters) (40)
- [Multiplayer](#multiplayer) (3)
- [Networking](#networking) (1)
- [Panels](#panels) (22)
- [Party](#party) (22)
- [Persistence](#persistence) (13)
- [Pictures](#pictures) (27)
- [Player state](#player-state) (22)
- [Presentation](#presentation) (9)
- [Rewards](#rewards) (5)
- [Rules](#rules) (15)
- [Settings](#settings) (4)
- [Sound & music](#sound-music) (6)
- [Spells](#spells) (10)
- [Status effects](#status-effects) (12)
- [Terrain](#terrain) (11)
- [Timers](#timers) (3)
- [Truth](#truth) (17)
- [World](#world) (28)
- [Your own logic](#your-own-logic) (7)
- [Events](#events) (119)


## Camera

### `sam_get_camera(player)`

Where the camera actually is, in the same tile units the setters take. mode is "vanilla", "orbit", "absolute", or "flat" with sam_set_camera_flat (new in 3.20.0).

It reports what is ON SCREEN, not what you asked for. Those differ the moment the boom hits a wall, and a mod placing a camera has no other way to find out whether it got there.

| argument | type |
|---|---|
| `player` | int |

**Returns:** a table/object with x, y, height, yaw, pitch, mode, or nil

**Multiplayer:** `local`. Answers for the machine running the script. Given a player on another machine (`player`), it is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil for a player on another machine, and logs it once.

### `sam_reset_camera(player)`

Hand the camera back to the engine. Call it when your mod unloads, or the player keeps your camera.

| argument | type |
|---|---|
| `player` | int |

**Returns:** true if anything was being overridden (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_ambient_light(player, [color])`

The least light this player sees by. Dark places get at least this colour, and torches and spells still light up above it: 0x182038FF makes a cold blue night in which nothing is pitch black. It is only a picture: monsters see the player exactly as well as before. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |
| `color` *(optional)* | int (0xRRGGBBAA; left out: only the light that is there) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_camera_angle(player, [yaw], [pitch])`

Point the camera somewhere fixed. Yaw is radians, the same way sam_get_facing reports them. Called with no angle it goes back to following the player's own look, which is what the mouse drives.

Pitch is positive DOWNWARD, which is Barony's convention throughout, and is held inside a right angle so the view cannot roll over: the engine clamps the player's own pitch for the same reason.

| argument | type |
|---|---|
| `player` | int |
| `yaw` *(optional)* | number |
| `pitch` *(optional)* | number |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_camera_collision(player, on)`

Whether the boom shortens when a wall is between the player and the camera. On by default. Turn it off for a camera meant to pass through geometry.

Only WALLS shorten the boom. It walks the level's wall tiles from the player out to the camera, not the engine's line trace, because that trace also stops at creatures and a rat walking behind you would yank the camera into your back.

| argument | type |
|---|---|
| `player` | int |
| `on` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_camera_flat(player, options)`

Turn the game 2D: the whole picture is drawn without perspective, from above, so every tile is the same size wherever it is on the screen. tiles is how many tiles fit across a wide (16:9) screen (4 to 80, 20 if left out). tilt is how much of the walls and of anything tall you see: 0 is a plan straight from above, 1 (the default) shows walls at their full height like a 2D adventure, up to 1.5. turn turns the picture in radians: 0 has north at the top, math.pi/4 with a tilt of 0.7 is the isometric look. lead (0 to 1) slides the picture toward the pointer, smooth is how many seconds the camera takes to catch up, see_through (true by default) fades a wall or a big monster that hides the player, and sight (true by default) draws only what the player could see; false draws the whole floor. walls and edges are colours (0xRRGGBBAA) for the inside of the walls, which is black without them, and for a line where a wall meets a floor. outline is a colour for a line around every creature, one drawn pixel wide, which is what makes small bodies stand out from the floor; outline_self is the line around the player's own body, so they find themselves in a crowd. Calling it again with some options changes only those. (new in 3.20.0)

It shows the player's body by itself and hides the first-person hands. sam_set_camera_position(player, x, y) pins the picture to a place instead of the player: a fixed screen for each room. Ceilings are gone. The keys still walk and turn the way the player looks until sam_set_controls changes that.

| argument | type |
|---|---|
| `player` | int |
| `options` | table/object (tiles, tilt, turn, lead, smooth, see_through, sight, walls, edges, outline, outline_self), or true, or false to go back |

**Returns:** true if the view changed (boolean); false, with the reason in the log, for a bad option

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. The host's call for a player on another machine is carried there. Every player can have another view of the same game.

### `sam_set_camera_fov(player, [degrees])`

How wide the camera sees, in degrees up and down: a small number zooms in like a spyglass, a big one feels faster. The player's own setting is not changed and comes back when you leave degrees out. (new in 3.20.0)

A flat view has no field of view: use its tiles instead.

| argument | type |
|---|---|
| `player` | int |
| `degrees` *(optional)* | number (5 to 150; left out or 0: the player's own setting) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_camera_offset(player, back, [up], [right])`

Put the camera behind the player and keep it there: `back` tiles behind, `up` tiles above, `right` tiles to their right. It follows their yaw and pitch, so looking down swings the camera up and over rather than sliding along the floor, and the boom shortens when a wall is in the way. This is the whole of a third-person camera.

Pair it with sam_show_own_body(player, true) or you will be looking at the back of an invisible character. Barony's own /thirdperson only sets that visibility flag, and because both of the engine's camera writers skip a player who has it set, nothing then moves the camera at all, which is why it stays where you turned it on. This supplies the half that was missing. A camera belongs to the machine that draws it, so the host's call for a player on another machine is carried to that machine.

| argument | type |
|---|---|
| `player` | int |
| `back` | number |
| `up` *(optional)* | number |
| `right` *(optional)* | number |

**Returns:** true if the camera is now yours (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_camera_position(player, x, y, [height])`

Pin the camera in the world instead of on the player: a security camera, a cutscene, a fixed view of a room. x and y are tiles, height is tiles above the floor.

A standing eye is about 0.64 above the floor, and a room is one tile high, so 1.0 is the ceiling. It keeps looking wherever the player looks unless you also call sam_set_camera_angle or sam_set_camera_target, which is usually what a fixed camera wants.

| argument | type |
|---|---|
| `player` | int |
| `x` | number |
| `y` | number |
| `height` *(optional)* | number |

**Returns:** true if the camera is now yours (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_camera_target(player, uid)`

Keep the camera pointed at something, recomputed every frame so it tracks a moving subject. Pass 0 to stop.

If the subject dies the camera holds its last angle rather than snapping to a default, and stops tracking. Combine with sam_set_camera_position for a fixed camera that follows the action, or with sam_set_camera_offset for a lock-on.

| argument | type |
|---|---|
| `player` | int |
| `uid` | uid |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_set_pixel_size(player, size)`

Draw the world in big square pixels. size is how many lines of a 720 line picture one pixel covers, so 3 looks the same on every screen. Only the world is drawn that way: names, bars, menus and everything a mod draws on the screen stay sharp. It works in first person as well as with sam_set_camera_flat, and it makes the game lighter to draw. With a flat view the number of tiles is then rounded a little, so that every pixel of the game's own art stays whole. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |
| `size` | number (1 to 32; 1 is the game's own picture) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_show_own_body(player, on)`

Whether you can see your own character. Normally you cannot: the camera is inside your head, so the engine hides your body and draws a first-person weapon instead. Turning this on shows the body and hides that weapon, which is what any camera outside the head needs.

This is the engine's own switch, the one /thirdperson flips, so it costs nothing and behaves exactly as the game already does. Refused while a player is on the death camera, which owns the same switch: taking it would strand them.

| argument | type |
|---|---|
| `player` | int |
| `on` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_world_to_screen(player, x, y, [height])`

Where a place in the world is on the player's screen right now, in any view: to put a name above a monster, a line to a door, a marker on the edge of the screen for something outside it. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |
| `x` | number |
| `y` | number |
| `height` *(optional)* | number (tiles above the floor) |

**Returns:** a table/object with x, y (the pixels sam_hud_text and sam_hud_image take), on_screen, and behind = true when the place is behind a first-person camera; nil/null for a player who does not play here

**Multiplayer:** `local`. Answers for the machine running the script. Given a player on another machine (`player`), it is refused with a one-time warning and returns nil (undefined in JavaScript). Works for a player on this machine: the picture of a player on another machine is made there.


## Combat

### `sam_break_armor(entity_uid, [slot])`

Degrade a worn piece of armour, possibly breaking it. With no slot named, the engine's own picker chooses, so the odds and the exclusions match a real hit. player.on_item_broken has existed as an event with no verb able to cause it.

False is a real answer as well as a failure: the engine refuses shadows and liches outright, and refuses artifacts, quivers, anything preserved and any item whose mod gave it the unbreakable trait. With no slot named the engine picks a worn piece at random first, so it can land on an unbreakable piece and return false: name the slot to be sure.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `slot` *(optional)* | string, one of: `helmet`, `breastplate`, `armor`, `gloves`, `boots`, `shoes`, `shield`, `cloak`, `mask` |

**Returns:** true if the piece degraded (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_consume_mp(entity_uid, amount)`

Spend mana only if the creature has it. Nothing is taken when it cannot afford the cost, which makes this the right one for a custom ability's cost.

One engine exception: a VAMPIRE player who cannot afford the cost has the shortfall taken out of health instead, and still gets true back. That is Barony's rule for vampires, not the framework's.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `amount` | int |

**Returns:** true if it could afford it and it was spent (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_drain_mp(entity_uid, amount, [notify])`

Take mana, and take anything you cannot afford out of HEALTH instead. That overdraw is the point: it is how a blood-magic cost is expressed.

This can kill. It has its own name rather than hiding inside sam_mod_mp behind a negative number for exactly that reason. Use sam_consume_mp when you want the safe version.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `amount` | int |
| `notify` *(optional)* | boolean |

**Returns:** true if it ran (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_get_attack(entity_uid)`

The melee attack figure the engine itself would use for this creature's next swing, weapon and stats included.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** the melee attack value, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_bonus_attack_vs(entity_uid, target_uid)`

How much extra attack this creature gets against that particular target: slayer enchantments and the like.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `target_uid` | uid |

**Returns:** extra attack against that specific target, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_healring(entity_uid)`

The regeneration bonus this creature carries. It is what makes sam_get_regen_interval shorter.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** the regeneration bonus from equipment and effects combined, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_hp(entity_uid)`

Read any creature's health by UID.

Fills a real gap: sam_get_stat takes a player INDEX and sam_get_monster_stat refuses anything that is not a monster, so a uid out of sam_find_entities could not reach another player's or a companion's health at all. nil rather than 0 for a door or a chest, because those have no health rather than none left.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** current health, or nil for anything that is not a creature (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_max_hp(entity_uid)`

Read any creature's maximum health by UID.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** maximum health, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_max_mp(entity_uid)`

Read any creature's maximum mana by UID.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** maximum mana, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_mp(entity_uid)`

Read any creature's mana by UID.

The batch that added sam_mod_mp, sam_drain_mp and sam_consume_mp needs this: without it the only way to observe mana on anything but a player was to call one of those mutators and read what it returned, and a mutator is not a reader.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** current mana, or nil for anything that is not a creature (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_ranged_attack(entity_uid, [quiver_bonus])`

The ranged attack figure for this creature, optionally including a quiver bonus.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `quiver_bonus` *(optional)* | int |

**Returns:** the ranged attack value, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_regen_interval(entity_uid)`

How often this creature regenerates health naturally. SMALLER is faster.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** ticks between natural regeneration ticks, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript). For a client's own player it can miss the vampiric-aura bonus while more than 5 seconds of it remain (clients do not count effect timers); read it on the host for an exact value.

### `sam_get_thrown_attack(entity_uid)`

The attack figure this creature would apply to a thrown weapon.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** the thrown attack value, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_is_parrying(player)`

Whether a player's parry window is currently open. The engine consumes this in melee resolution to produce parried damage; nothing exposed it before.

| argument | type |
|---|---|
| `player` | int |

**Returns:** true while the parry window is open (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_mod_mp(entity_uid, amount)`

Change a creature's mana by a relative amount. Negative takes it away.

Before this there was only the absolute sam_set_stat(player, "MP", n), so every "spend 5 mana" had to read, subtract and clamp by hand, and could not reach a monster.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `amount` | int |

**Returns:** the MP after the change, or nil (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_obituary(killer_uid, victim_uid, [from_spell])`

Give a scripted kill a proper death message and credit the killer. sam_kill_monster just sets health to 0, so today a scripted kill produces the generic message and nobody gets credit.

Call it AFTER the killing blow. Setting health rewrites the obituary to the generic string on every change, so calling it first would have it immediately overwritten.

| argument | type |
|---|---|
| `killer_uid` | uid |
| `victim_uid` | uid |
| `from_spell` *(optional)* | boolean |

**Returns:** true if it was recorded (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_revive_player(player, [x], [y])`

Bring a dead player back with half their health, at a tile you name or at their ghost's own position.

Revives any player in co-op whose game runs S.A.M: their own machine takes its ghost down. A player whose game does not run S.A.M is refused with a warning, because only their machine can do that, and returning true while they stayed dead would be worse than saying so. The gear the death dropped or bagged is taken back from the revived player, so nothing is duplicated.

| argument | type |
|---|---|
| `player` | int |
| `x` *(optional)* | int |
| `y` *(optional)* | int |

**Returns:** true if the player is back on their feet (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Revives any player in co-op whose game runs S.A.M; a player without S.A.M is refused with a warning, because only their own machine can take their ghost down. The gear the death dropped or bagged is removed from the revived player, so nothing is duplicated.

### `sam_set_defending(player, on)`

Put a player into or out of the blocking stance.

IT LASTS ONE FRAME. The engine writes this field from the player's block input every single frame, so your value is an override for the current frame and never a latch. Set it immediately before reading combat maths, or re-apply it from a per-frame handler. sam_is_defending has existed since v1.2 with no way to cause it, and this is that missing half with its real lifetime stated.

| argument | type |
|---|---|
| `player` | int |
| `on` | boolean |

**Returns:** true if it changed anything (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. On a player on another machine the override lasts exactly one host logic pass. It only changes the host's hit resolution: the player's own screen and the other players never show the raised shield.

### `sam_set_parry(player, ticks)`

Open a parry window for a number of ticks. 0 closes it.

Clamped to an hour. The engine counts this down, and a script that passed milliseconds by mistake would otherwise buy a permanent parry.

| argument | type |
|---|---|
| `player` | int |
| `ticks` | int |

**Returns:** true if set (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_projectile(uid, opts)`

Change a shot that is already in the air: stop it, turn it, speed it up, let it start chasing, make it bounce. Only the fields you name change. Naming pierce again also makes it forget whom it has already gone through, so a circling shot can hit the same enemy on every round. A new orbit keeps the shot's place on the circle, so it can wind outwards. lifetime is counted from now. (new in 3.18.0)

| argument | type |
|---|---|
| `uid` | int (from sam_spawn_projectile) |
| `opts` | table/object: any field of sam_spawn_projectile's options, and { angle, speed, damage, lifetime } |

**Returns:** true if the shot changed (boolean); false, with the reason in the log, for a uid that is no script's shot or a field of the wrong type

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A turn is sent to every player at once, so nobody sees the shot fly on through a wall.

### `sam_spawn_projectile(tile_x, tile_y, angle, speed, [damage], [lifetime], [model], [owner], [opts])`

Fire a moving projectile with its own speed, model, damage and lifetime. Until this the only thing a script could launch was a fixed vanilla spell, which ruled out ranged enemies with real attack patterns, telegraphed boss volleys, and weapons that fire anything but an arrow. It stops on the first thing it hits and fires an "on_projectile_hit" event with .projectile, .target, .x, .y and .damage: spawn a follow-up there for a burst or an explosion. Giving an owner stops the shot killing the player who fired it on its first frame. Leave model empty and the projectile is INVISIBLE, which is almost never what you want. The last argument (new in 3.18.0) says what the shot does besides fly straight, and every field is optional: bounces = walls it bounces off; pierce = creatures it goes through; homing = radians a tick it can turn towards the nearest enemy of its owner (0.1 is gentle, 0.3 sharp), within homing_range tiles (8); returns = comes back to its owner and hits again on the way; orbit = circles its owner at this many tiles; height = the height it starts at (0 is the middle of the room, 7 the floor, -30 the ceiling) and fall = how fast it drops from there; friends = true hits its owner's friends as well; owner = the uid of any creature, so a monster can be the shooter; skip = the uid of one creature it flies through; through_walls = true lets no wall or furniture stop it, only creatures, its lifetime and the edge of the map. Without the table a shot flies as it always did.

| argument | type |
|---|---|
| `tile_x` | number (fractional tiles allowed) |
| `tile_y` | number |
| `angle` | number (radians: sam_get_facing returns one) |
| `speed` | number (world pixels per tick; must be > 0) |
| `damage` *(optional)* | int (optional, default 0) |
| `lifetime` *(optional)* | int ticks (optional, default 100 ≈ 2s, max 1000) |
| `model` *(optional)* | string (optional: a model from your mod's "models", or a vanilla model index) |
| `owner` *(optional)* | int player 0..3 (optional, default -1 = unowned) |
| `opts` *(optional)* | table/object (optional, new in 3.18.0): { bounces, pierce, homing, homing_range, returns, orbit, height, fall, friends, owner, skip, through_walls } |

**Returns:** the projectile's entity uid (int), or nil/undefined if it could not be spawned

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Damage, collisions and the hit event are decided on the host, and every player sees the shot fly smoothly between network updates (it used to stand still between them).


## Context

### `sam_get_date()`

Today's date on this machine, which is how you make content that only appears at Halloween or over Christmas. Per-machine, so treat it as decoration rather than as a rule.

**Returns:** a table/object with year, month, day, hour, min, sec

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_fps()`

How fast this machine is drawing. Local to whoever asks, so never let it decide anything shared: two players will get different numbers and their games will disagree.

**Returns:** this machine's render rate (number)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_game_speed()`

How fast the world is running compared with real time, as set by sam_set_game_speed or /sam_gamespeed. 1.0 with nothing set, and always 1.0 in a netgame, where a speed cannot be set.

**Returns:** the simulation speed multiplier (number, 1.0 = normal)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_level_info()`

Everything about the current floor. sam_get_floor returns a bare number that cannot tell a secret branch from the main one, so location-gated content was impossible before this. map is the map's file name when the party came here by name (sam_travel_to_map, an exit or a custom portal that names one), else empty (new in 3.17.0).

**Returns:** table { floor, name, map, author, width, height, secret, skybox, no_digging, no_teleport, no_levitation }

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_mods()`

Every S.A.M mod loaded right now. Cross-mod integration with zero engine work: soft-depend on another mod, avoid double registering, or light up extra content when a partner mod is present.

**Returns:** array of { ns, name, version, author }

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_real_time()`

This machine's wall clock. Same warning as sam_get_fps: two players' clocks differ, so this must not feed a dice roll or anything you save.

**Returns:** seconds since 1970 (number)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_run_time()`

The run clock the game itself displays. It stops during the intro, while you are dead, and while THIS machine has the game paused. Not the same as sam_get_time_played, which counts wall time since the program started, menus included. In multiplayer each machine counts its own, and pausing is local, so a player who spent a minute in their menu is a minute behind everyone else: read it on the host if a rule depends on it.

**Returns:** seconds of actual play this run (number)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_tick_rate()`

Logic frames per second. Barony's step is fixed, so there is no delta time to ask for; this is the constant every per-second conversion needs.

**Returns:** 50 (number)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_is_in_game()`

Whether a run is actually in progress. Worth checking at the top of a timer callback, which can otherwise fire while nobody is playing.

**Returns:** false while the main menu or intro is up (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_is_loading()`

Whether the game is mid-level-change. Entities are being destroyed and rebuilt during this, so it is the wrong moment to touch uids you were holding.

**Returns:** true during a level change (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_is_mod_loaded(namespace)`

Is a given mod namespace loaded? The cheap form of sam_get_mods.

| argument | type |
|---|---|
| `namespace` | string |

**Returns:** boolean

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_is_paused()`

Whether the player has the game paused. Each machine has its own answer in multiplayer, where the world keeps running for everyone else.

**Returns:** true if this machine has the game paused (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_set_game_speed(multiplier, [ticks])`

Singleplayer only. Run the simulation at multiplier times real time, 0.1 to 8. Everything counted in game ticks scales with it (monsters, hunger, effect durations, the run timer, your timers and on_tick); everything on a wall clock does not (rendering, the message feed, sam_hitstop, a screen flash, sam_get_real_time). ticks > 0 makes it temporary: after that many GAME ticks at the new speed it goes back to what it was, which is how a mod does bullet time on a critical hit (ticks = real_seconds * 50 * multiplier, so half a real second at 0.25x is 6). A window opened inside a window still returns to the original speed. Setting the value already set does nothing and fires nothing, so a preset key may call it every frame. 0, NaN and anything outside 0.1-8 are refused and change nothing. Above 1x is best effort: 8x needs every game tick to finish inside 2.5 ms, and a slower machine gets less than it asked for.

Mouse look turns once per game tick, so at 0.1x it steps five times a second; the engine has no per-frame look path that does not also move the body. The run timer, playtime and hunger count game seconds, not real ones. sam_hitstop is on the wall clock, so a 200 ms hitstop at 4x freezes 40 ticks of monster logic instead of 10. While the game is paused the multiplier does not reach the clock, so the pause menu runs at normal speed and a temporary window does not count down; the speed is kept and sam_get_game_speed still reports it.

| argument | type |
|---|---|
| `multiplier` | number |
| `ticks` *(optional)* | int |

**Returns:** true if accepted (boolean)

**Multiplayer:** `local`. Answers for the machine running the script. In a netgame it does nothing and says so once in the log: the host's world would run at Nx while every joiner's own body, moved by its own machine, stayed at 1x.


## Custom events

### `sam_fire_hook(name, [event])`

Fire a custom event to ALL Lua + JS/TS scripts cross-runtime. Numbers and strings cross over, and true and false arrive as 1 and 0. Nothing else does: no tables, no functions. Recursion is capped at depth 8.

| argument | type |
|---|---|
| `name` | string |
| `event` *(optional)* | table |

**Returns:** the number of scripts the event reached (number)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_register_hook(name)`

Declare a namespaced custom hook. Name must contain a colon ("namespace:hook_name").

| argument | type |
|---|---|
| `name` | string |

**Returns:** nothing

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.


## Damage

### `sam_add_damage_multiplier(fraction)`

Contribute to the damage multiplier for the hit currently being resolved. 0.25 is +25%, -0.5 is half.

Valid ONLY inside an on_damage_multiplier handler, and it says so rather than dropping the number in silence. Positives ADD and negatives MULTIPLY, which is Barony's own rule: two mods each contributing +0.2 give +40%, and two each contributing -0.5 give a quarter rather than nothing.

| argument | type |
|---|---|
| `fraction` | number |

**Returns:** true if the contribution was taken (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_clear_species_damage_resist([species], [type])`

Undo sam_set_species_damage_resist. No arguments clears everything, a species alone clears every type for it.

| argument | type |
|---|---|
| `species` *(optional)* | string, one of: `human`, `rat`, `goblin`, `slime`, `troll`, `bat`, `spider`, `ghoul`, `skeleton`, `scorpion`, `imp`, `crab`, `gnome`, `demon`, `succubus`, `mimic`, `lich`, `minotaur`, `devil`, `shopkeeper`, `kobold`, `scarab`, `crystalgolem`, `incubus`, `vampire`, `shadow`, `cockatrice`, `insectoid`, `goatman`, `automaton`, `lichice`, `lichfire`, `sentrybot`, `spellbot`, `gyrobot`, `dummybot`, `bugbear`, `dryad`, `myconid`, `salamander`, `gremlin`, `revenant_skull`, `minimimic`, `monster_adorcised_weapon`, `flame_elemental`, `hologram`, `moth`, `earth_elemental`, `duck_small` |
| `type` *(optional)* | string, one of: `sword`, `mace`, `axe`, `polearm`, `ranged`, `magic`, `unarmed` |

**Returns:** how many overrides were removed (int)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns 0.

### `sam_deal_damage(entity_uid, amount, [player])`

Deal `amount` damage to any entity by UID (positive = damage); existence-validated. Name a player and it is that player's hit: the creature turns on them, their enemy bar shows it, and a kill is theirs, with its XP and in on_monster_died's killer. Doors, chests, furniture and other breakable things take damage from it too. (the player is new in 3.17.0)

Without a player, nobody gets the kill or its XP, and only creatures are hurt. The hit makes no sound of its own. player.on_hit does not fire, so calling this from player.on_hit cannot loop. An iron door takes no damage, as with the game's own spells.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `amount` | int |
| `player` *(optional)* | int (whose hit it is; left out: nobody's) (new in 3.17.0) |

**Returns:** true on success (boolean); with a player, false for something that cannot be hurt

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_deal_damage_typed(entity_uid, amount, type, [player])`

Deal damage of a particular weapon class, so the target's own resistance applies. 10 magic damage is 5 against something that halves magic and 20 against something that doubles it, without your script needing to know which. Both stages the engine applies are applied here, in its order: the species damage table, then live effects such as blood ward and sanctuary.

Barony's damage types are WEAPON CLASSES, not elements. There is no fire/ice/lightning axis anywhere in the damage funnel: the seven are sword, mace, axe, polearm, ranged, magic and unarmed. Returns 0 honestly when resistance eats the hit.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `amount` | int |
| `type` | string, one of: `sword`, `mace`, `axe`, `polearm`, `ranged`, `magic`, `unarmed` |
| `player` *(optional)* | int (whose hit it is, as in sam_deal_damage) (new in 3.17.0) |

**Returns:** the damage actually dealt after resistance (int); nil/undefined when that creature is gone or cannot be hurt

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_get_damage_resist(entity_uid, [type])`

How much of a given weapon class this creature actually takes: 1.0 normal, 0.5 half, 2.0 double. Equipment, effects and magic resistance are all included: it is the same call the character sheet makes to draw the number a player sees. Defaults to "magic".

Needs the target's stats, so it is host-only for monsters. Reading it for your own player on a client is safe.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `type` *(optional)* | string, one of: `sword`, `mace`, `axe`, `polearm`, `ranged`, `magic`, `unarmed` |

**Returns:** the damage multiplier this creature takes, or nil (number)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_magic_resist(entity_uid)`

The raw magic-resistance point count. Each point is a separate reduction: this is the input, sam_get_damage_resist(uid, "magic") is the result.

| argument | type |
|---|---|
| `entity_uid` | uid |

**Returns:** magic resistance POINTS, or nil (int)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`entity_uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_heal(entity_uid, amount)`

Restore health to any player or monster by UID. Returns what actually landed, not what you asked for: health is clamped to the maximum, so a 50-point heal on something three short of full restores three.

sam_deal_damage cannot do this. It forces its amount negative, so both signs damage. Before this the only way to heal was an absolute sam_set_stat write, which does not exist for monsters.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `amount` | int |

**Returns:** the HP actually restored, or nil if the uid is not a creature (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_modify_damage(player, new_value)`

Rewrite incoming damage (clamped to >= 0). ONLY valid inside an on_before_damage callback.

| argument | type |
|---|---|
| `player` | int |
| `new_value` | int |

**Returns:** nothing

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_preview_damage(attacker_uid, target_uid)`

Work out what one creature's melee swing would do to another, dealing nothing. Built from the same three terms the real melee path combines: attack, the target's AC effectiveness, and its AC.

A preview, not a promise. The real swing then folds in weapon multipliers, backstab and capstone bonuses, so it usually lands higher. It is NOT bounded by sam_get_attack either: AC has no floor in Barony, so against a target in cursed armour or under DISRUPTED the preview legitimately comes out above the attacker's raw attack.

| argument | type |
|---|---|
| `attacker_uid` | uid |
| `target_uid` | uid |

**Returns:** what a melee swing would deal right now, or nil (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_set_species_damage_resist(species, type, multiplier)`

Change how much of a weapon class an entire species takes. 1.0 normal, 0.5 halves it, 2.0 doubles it. Every creature of that species, now and later.

IT CANNOT GRANT IMMUNITY. Your number only seeds the multiplier; the engine then runs its own bonus pool over it and floors the result at 0.1, so the least any species can be made to take is a TENTH, not none. Pass 0 and you get 0.1. For real immunity use sam_set_damage_immune, or veto on_before_damage or on_damage_multiplier. Every S.A.M player's machine gets the same table (a client's character sheet reads its own copy), and a player who joins later gets the host's whole table. Cleared when mods unload.

| argument | type |
|---|---|
| `species` | string, one of: `human`, `rat`, `goblin`, `slime`, `troll`, `bat`, `spider`, `ghoul`, `skeleton`, `scorpion`, `imp`, `crab`, `gnome`, `demon`, `succubus`, `mimic`, `lich`, `minotaur`, `devil`, `shopkeeper`, `kobold`, `scarab`, `crystalgolem`, `incubus`, `vampire`, `shadow`, `cockatrice`, `insectoid`, `goatman`, `automaton`, `lichice`, `lichfire`, `sentrybot`, `spellbot`, `gyrobot`, `dummybot`, `bugbear`, `dryad`, `myconid`, `salamander`, `gremlin`, `revenant_skull`, `minimimic`, `monster_adorcised_weapon`, `flame_elemental`, `hologram`, `moth`, `earth_elemental`, `duck_small` |
| `type` | string, one of: `sword`, `mace`, `axe`, `polearm`, `ranged`, `magic`, `unarmed` |
| `multiplier` | number |

**Returns:** true if it took (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false.


## Entities

### `sam_get_distance(uid_a, uid_b)`

Distance between two entities on the FLOOR PLANE. Height is ignored, so a bat hovering directly overhead reads as zero tiles away. That matches how the game's own range checks work, which is why it is not corrected for here. Use this rather than working it out from sam_get_position, which rounds to whole tiles and so is wrong by up to a tile in each axis.

| argument | type |
|---|---|
| `uid_a` | int |
| `uid_b` | int |

**Returns:** distance in tiles (number), or nil if either entity is gone

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_distance_to(uid, x, y)`

Distance from an entity to a tile, measured to the centre of that tile, which is where the game places things.

| argument | type |
|---|---|
| `uid` | int |
| `x` | int (tile) |
| `y` | int (tile) |

**Returns:** distance in tiles (number), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_entity_size(uid)`

The entity's collision box. Any overlap test or aim cone written in script needs this, and it was not readable before. In JavaScript this returns an array.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** sizex, sizey in pixels (numbers), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_entity_sprite(uid)`

Which model an entity is currently drawing. Pairs with sam_get_model, which reports only a model your own script set.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** the model index (number), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_entity_ticks(uid)`

Age of an entity in frames. Divide by sam_get_tick_rate for seconds. Useful for despawning your own spawns after a while without keeping a table of them.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** frames this entity has existed (number), or nil

**Multiplayer:** `local`. Answers for the machine running the script. Each machine answers from its own copy. Each machine counts separately, and a client's count starts when that client first received the entity. Use the host's value for timing.

### `sam_get_entity_type(uid)`

What kind of thing a uid refers to. Lets one handler deal with a mixed list of uids without guessing from what other calls happen to succeed. Every word it returns is one sam_find_entities accepts, so you can read a kind and then go looking for more of the same.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** one of ENTITY_KINDS (string), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_facing(player)`

Read which way a player is looking. 0 = +x (east), increasing toward +y, so the forward unit vector is (cos yaw, sin yaw) and 'behind' is yaw + π. Use it to place things relative to a player's facing (a marker in front, a follower behind) or to aim. Host-authoritative for remote players; a client always sees its own facing correctly.

| argument | type |
|---|---|
| `player` | int |

**Returns:** the player's facing yaw in radians in [0, 2π) (number), or nil/undefined for an absent player

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_limb(uid, part)`

One body part of a player, or of a creature the game can put a helmet on (a human, goblin, skeleton, gnome, kobold and the like), as the game left it this tick: the model the game put on it (sprite, and model when that is a mod's own .vox), whether the game hid it (visible), where it is, how it is turned, the point it is drawn from (focal) and its scale. A mod can check where a worn or held item really sits, or line an effect up with a hand or the head. On a player, extra_1 to extra_13 (from 3.9.1) are their race's extra_limbs, in the order the race lists them. Read-only.

nil for every other creature (a rat, a slime, a ghoul, even a bugbear with its sword and shield), for a player in rat or spider form, and for a part not built yet in its first tick. On a creature with a custom body, or a part a script gave a model with sam_set_model, what is drawn on screen is not what this reports: the custom model is drawn instead, and visible only says the game did not hide the part. Rotations are radians. pitch on a worn part follows its owner's. extra_1 to extra_13 are nil on a creature, for a slot the player's race does not fill, and while the player is not in the race's own body.

| argument | type |
|---|---|
| `uid` | int |
| `part` | string, one of: `torso`, `right_leg`, `left_leg`, `right_arm`, `left_arm`, `weapon`, `shield`, `cloak`, `helmet`, `mask`, `extra_1`, `extra_2`, `extra_3`, `extra_4`, `extra_5`, `extra_6`, `extra_7`, `extra_8`, `extra_9`, `extra_10`, `extra_11`, `extra_12`, `extra_13` |

**Returns:** a table/object with sprite, model, visible, x, y, z, yaw, pitch, roll, focalx, focaly, focalz, scalex, scaley, scalez, or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_nearby_entities(player, radius)`

List UIDs of monsters/players within `radius` tiles of a player (never raw pointers). In JavaScript both arguments are required.

| argument | type |
|---|---|
| `player` | int |
| `radius` | number |

**Returns:** an array/table of creature UIDs (max 32)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Works on a client too (it used to return an empty table there). Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_position_precise(uid)`

Exact position, including the sub-tile fraction and the z axis. sam_get_position rounds to a whole tile and drops z entirely, so nothing in script could tell a flying bat from a rat standing underneath it, or two creatures sharing one tile. In JavaScript this returns an array [x, y, z].

| argument | type |
|---|---|
| `uid` | int |

**Returns:** x, y, z in world pixels (fractional), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_get_velocity(uid)`

How fast something is moving and in what direction. Enough to lead a moving target, or to tell a charging monster from a standing one. In JavaScript this returns an array.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** vx, vy, vz in pixels per tick (numbers), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.


## Game content

### `sam_get_food_satiation(item_type)`

How filling a food is. Takes an item TYPE rather than a uid, so you can price food your mod has not spawned yet. Vanilla foods only: the engine's table has no entry for custom items, so your own food answers 0.

| argument | type |
|---|---|
| `item_type` | int |

**Returns:** hunger restored (number), or nil for an unknown type

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_item_info(item)`

Look up one item by type number or by name. The attributes sub-table is where a tooltip's numbers come from (ATK, AC and so on), so this is enough to render your own item description in a panel.

| argument | type |
|---|---|
| `item` | int item type, or a name / "ns:id" string |

**Returns:** { type, name, unidentified, category, level, weight, value, custom, attributes } or nil/undefined if unknown

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_list_items([category])`

List every item the game knows about, including items added by mods (those have custom = true). This is what a recipe browser, a shop's stock list or a bestiary of loot is built from. The name it gives you is accepted by sam_grant_item, sam_spawn_item, sam_item_id and the rest, so listing and then granting works; if two items happen to share a displayed name the call refuses and names both rather than guessing.

| argument | type |
|---|---|
| `category` *(optional)* | string (optional filter, e.g. "WEAPON"; omit for everything) |

**Returns:** array of { type, name, unidentified, category, level, weight, value, custom }

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_list_monsters()`

List the game's monster types. Note what this does NOT include: a S.A.M custom monster is a variant of a base species rather than a new entry in the engine's table, so it will not appear here as its own row: you will see the species it is built on. The NOTHING sentinel and the engine's reserved padding slots are filtered out. Pair with sam_spawn_monster for an arena mod, or with a panel for a bestiary.

**Returns:** array of { type, name }

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_list_spells()`

List the spells a player can actually be given, with their mana cost. Spells the game hides from its own UI are left out, so what you get back is the set that is meaningful to show a player.

**Returns:** array of { id, name, cost }

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.


## HUD

### `sam_hud_bar(id, x, y, w, h, frac, [color], [player])`

Show or update a horizontal bar: a custom resource, a charge meter, a boss health track. frac is clamped to 0..1; 0 draws as empty rather than a sliver.

Up to 3.16.0 the bar never appeared on screen, though the call answered true; from 3.17.0 it does.

| argument | type |
|---|---|
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `frac` | number (0..1) |
| `color` *(optional)* | int (0xRRGGBBAA) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_hud_clear([id], [player])`

Remove one HUD element. No id removes the whole script HUD: sam_hud_clear(nil, p) clears everything on one player's screen. The HUD is also dropped automatically when the mod unloads, so it can never outlive the mod that drew it.

| argument | type |
|---|---|
| `id` *(optional)* | string |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true if that id was showing (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_hud_font(id, font, [player])`

Choose the font of one HUD text: one of the game's own ("fonts/pixelmix.ttf#16#2", "fonts/pixel_maz.ttf#32#2") or a .ttf in your mod. Call it before or after sam_hud_text; the text keeps it until sam_hud_clear. (new in 3.17.0)

| argument | type |
|---|---|
| `id` | string (a sam_hud_text id) |
| `font` | string ("path", "path#size" or "path#size#outline") |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false, with a warning in the log, for a font that does not load

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_hud_text(id, x, y, text, [color], [player])`

Show or update a line of text on screen. Calling again with the same id moves/retitles the existing line rather than stacking a new one.

| argument | type |
|---|---|
| `id` | string |
| `x` | int |
| `y` | int |
| `text` | string |
| `color` *(optional)* | int (0xRRGGBBAA) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message. To name a player without a colour, pass nil (null in JS) for the colour.

### `sam_set_hud_visible(part, on, [player])`

Hide one of the game's own HUD parts, to draw your own in its place, and bring it back later. The parts are "hp", "mp", "xp", "hotbar", "minimap", "allies", "effects", "enemy_bar" (the bars over monsters and at the top), "prompts" (the name and key beside something you can use), "level_up", "timer", "crosshair", "log" (the messages) and "all". (new in 3.20.0)

Only the picture goes: a hidden hotbar still answers its keys. Everything comes back by itself when the mod unloads or a new run starts.

| argument | type |
|---|---|
| `part` | string, one of: `all`, `hp`, `mp`, `xp`, `hotbar`, `minimap`, `allies`, `effects`, `enemy_bar`, `prompts`, `level_up`, `timer`, `crosshair`, `log` |
| `on` | boolean |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.


## Hooks

### `sam_modify_monster_damage(newValue)`

Rewrite the damage a MONSTER is about to take. Only valid inside an on_before_monster_damage callback. No subject argument: only one monster is ever mid-dispatch.

| argument | type |
|---|---|
| `newValue` | number |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_modify_value(newValue)`

Rewrite the number the engine is about to use, from inside any hook that offers one (player.on_xp_gained today, and every future modifiable hook; player.on_gold_collected offers no value to rewrite). Only valid inside such a callback: the error names the hook you ARE inside, so a wrong-place call says something useful.

| argument | type |
|---|---|
| `newValue` | number |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.


## Input

### `sam_block_input(player, action, [on])`

Keep one of the game's own actions from the game while your mod goes on hearing it. The player presses Attack, the game does nothing, and on_action_pressed and sam_is_action_held still tell your script: that is how you replace the game's swing, block or movement with your own on the key players already use. What a script holds with sam_hold_input or sam_press_input still reaches the game. (new in 3.20.0)

It lasts until you turn it off or a new run starts, so turn it off when your own version is not running (a menu, a cutscene that ended), or the key does nothing at all.

| argument | type |
|---|---|
| `player` | int |
| `action` | string (one of the sam_hold_input actions, or "all") |
| `on` *(optional)* | boolean (default true) |

**Returns:** true on success (boolean); false, with the reason in the log, for an action that cannot be blocked or a player whose game does not run S.A.M

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input.

### `sam_claim_use(target, modifier)`

Take over Use with a modifier key held on a creature: with this claim, Use with Shift (or Ctrl, or Alt) on a monster that follows the player who pressed it no longer opens Barony's companion menu, and player.on_use_entity fires instead. "own_follower" is the only target so far. Claiming the same pair twice is fine. Every loaded mod gets every claimed use, not only the mod that claimed that key, so a handler checks e.shift / e.ctrl / e.alt for the key it claimed. Call it at top level: a claim lasts until the mods are loaded again. (new in 3.16.0)

The keys are read from the keyboard, so only the player with the keyboard can make a claimed use; a controller's Use is never claimed. Anything else you need (not in a fight, close enough) goes in your handler, after the fact: the companion menu has already been skipped.

| argument | type |
|---|---|
| `target` | string, one of: `own_follower` |
| `modifier` | string, one of: `shift`, `ctrl`, `alt` |

**Returns:** true if the claim is in place (boolean); false, with a warning in the log, for an unknown target or modifier

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Top-level code runs on every machine, and each one records its own claim and decides on its own player's Use at once, with no wait. A call on the host during a game reaches every S.A.M player too, and one who joins later; a joiner's own call during a game is refused. A joiner's game tells the host, which checks that the player still leads that monster and fires the event there. A machine without S.A.M, or a host without it, opens the menu as before.

### `sam_get_action_binding(player, action)`

What the player actually has an action bound to: use it to print a correct prompt instead of guessing a key.

| argument | type |
|---|---|
| `player` | int |
| `action` | string, one of: `Attack`, `Defend`, `Use`, `Cast Spell`, `Sneak`, `Hotbar Up / Select`, `Hotbar Down / Cancel`, `Hotbar Left`, `Hotbar Right`, `Call Out`, `Command NPC`, `Quick Turn` |

**Returns:** the physical input, e.g. "Mouse3" (string; nil/undefined if unbound)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine answers with the binding their game reported (nil until it has).

### `sam_get_pointer(player)`

What the player points at in the world, after sam_set_controls gave them a pointer: aim a blast at a spot on the floor, mark the monster under it, build where they click. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** a table/object with x, y (tiles), angle (radians from the player to it), uid (the creature or thing under it, if there is one), and on the player's own machine screen_x, screen_y; nil/null when the player has no pointer

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host it works for every player: a joiner's game reports its pointer.

### `sam_hold_input(player, action, [strength])`

Hold one of the game's own actions down for a player, as if its key were held, until sam_release_input. It goes through the same code as the real key, so a player on keyboard and mouse walks with the walk animation, turns with the camera, and Use picks up what the player is looking at (all three tried in the game); footsteps and Attack go through the same code but were only read in it. sam_set_position, sam_move_entity and sam_apply_force only place or shove a player. The actions are the game's Controls names: Move Forward, Move Backward, Move Left, Move Right, Turn Left, Turn Right, Look Up, Look Down, Quick Turn, Use, Attack, Cast Spell, Defend and Sneak. strength is how far an analog action is pushed, which sets the turning speed for Turn Left and Turn Right; a key press is 1, and 0, a negative number or NaN count as 1. The player's own keys keep working alongside. A player on a game controller moves, turns and looks with the stick, so a held Move, Turn or Look action does nothing for them (read in the code); Use, Attack, Cast Spell, Defend, Sneak and Quick Turn work for them too. Otherwise, where the real key does nothing (the game paused, for example) a held one does nothing either. No key needs to be bound: the hold is added to the action itself (read in the code).

A hold lasts until you release it, or until a new run starts: release it, or a player keeps walking into a wall. A held Use, Attack, Cast Spell, Defend, Sneak or Quick Turn also counts as held for sam_is_action_held, and fires on_action_pressed when it goes down and on_action_released when it ends, like the real key. A handler that presses Use when Use is pressed is not called again by its own press (the action is already down; the hold just lasts longer), but one that presses Use when Use is released calls itself again and again.

| argument | type |
|---|---|
| `player` | int |
| `action` | string, one of: `Move Forward`, `Move Backward`, `Move Left`, `Move Right`, `Turn Left`, `Turn Right`, `Look Up`, `Look Down`, `Quick Turn`, `Use`, `Attack`, `Cast Spell`, `Defend`, `Sneak` |
| `strength` *(optional)* | number (0..1, default 1) |

**Returns:** true if the action is now held (boolean); false, with the reason in the log, for an action that cannot be held or a player whose game does not run S.A.M

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Runs on the machine the player plays on, where their buttons are read: the host's call about a joiner is carried there and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning, and so is a call made by a script on a joiner's own machine.

### `sam_is_action_held(player, action)`

Check whether a BOUND action is held. Reads Barony's own binding, so it follows whatever the player rebound it to (and works with mouse buttons, which raw keys can't see).

| argument | type |
|---|---|
| `player` | int |
| `action` | string, one of: `Attack`, `Defend`, `Use`, `Cast Spell`, `Sneak`, `Hotbar Up / Select`, `Hotbar Down / Cancel`, `Hotbar Left`, `Hotbar Right`, `Call Out`, `Command NPC`, `Quick Turn` |

**Returns:** whether the action is active (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. On the host it works for every player: a joiner's game reports its buttons (false for a player whose game does not run S.A.M).

### `sam_is_key_held(key_name, [player])`

Check whether a RAW key is currently held. Takes any key name the game itself uses, so what sam_get_action_binding hands back works here: single letters and digits, F1 to F12, and the spelled-out keys such as "Space", "Return", "Escape" and "Left Shift". A MOUSE binding has no key behind it and cannot be answered here; it says so in the log rather than returning false forever. Ignores the player's keybinds: prefer sam_is_action_held, which follows them and handles every binding kind.

| argument | type |
|---|---|
| `key_name` | string |
| `player` *(optional)* | int (whose keyboard; left out: the player the current event is about, else this machine's own) |

**Returns:** whether the key is down (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Left out, `player` is the player the current event is about, else this machine's own. On the host, a player on another machine reads the keys their game reported: A-Z, 0-9 and F1-F12 only, and false for a player whose game does not run S.A.M.

### `sam_press_input(player, action, [ticks])`

Tap one of the game's own actions for a player: it is held for ticks game ticks (50 to a second), counted from the frame the game first sees it, then let go by itself. Use it for a single Use, Attack or Quick Turn. The same actions as sam_hold_input. Calling it again for the same action restarts the tap.

| argument | type |
|---|---|
| `player` | int |
| `action` | string, one of: `Move Forward`, `Move Backward`, `Move Left`, `Move Right`, `Turn Left`, `Turn Right`, `Look Up`, `Look Down`, `Quick Turn`, `Use`, `Attack`, `Cast Spell`, `Defend`, `Sneak` |
| `ticks` *(optional)* | int (1..3000, default 3) |

**Returns:** true if the press was started (boolean); false, with the reason in the log, as for sam_hold_input

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input.

### `sam_register_action(id, label, default_key, [default_pad])`

Give your mod its own rebindable row in Settings > Controls > Bindings, under your mod's name. The action's full name is "<namespace>:<id>": that is what on_action_pressed / on_action_released carry in `action`, and what sam_is_action_held and sam_get_action_binding take. `id` is letters, digits, '_', '-' and '.'. `default_key` is the name the Bindings page shows for a key: a letter or digit ("F", "3"), "F1".."F12", "Keypad 0".."Keypad 9" (NOT "KP0"), "Space", "Return", "Tab", "Left Shift", "Left Ctrl", "Left Alt", "Escape", "Backspace", "Up"/"Down"/"Left"/"Right", "Home", "End", "Page Up"/"Page Down", "Insert", "Delete", a punctuation key as its character, "Mouse1".."Mouse15", "MouseWheelUp", "MouseWheelDown", or "[unbound]". `default_pad` is a controller input without the seat prefix: "ButtonA/B/X/Y" (or just "Y"), "ButtonBack", "ButtonStart", "ButtonLeftBumper", "ButtonRightBumper", "ButtonLeftStick", "ButtonRightStick", "LeftTrigger", "RightTrigger", "DpadX+/X-/Y+/Y-", "StickLeftX+".."StickRightY-", or "[unbound]" (the default). They are DEFAULTS: whatever the player already has bound to this action in config.json wins, survives a restart and survives the mod being unloaded, and Restore Defaults puts your default back. Call it at top level: the registry is rebuilt on every load, registering the same id again is a no-op that refreshes the label, and a row registered from an event only exists from that moment.

The game has no conflict check: an action on the same key as a vanilla one (or another mod's) fires alongside it. Pick a default nothing uses (the keypad is empty in every vanilla layout) and let the player rebind. Bare letters are stored in SDL's spelling ("f" becomes "F"); pass "Keypad 0", not "KP0", which is refused. A mod action is polled and reported exactly like a vanilla one, on every machine.

| argument | type |
|---|---|
| `id` | string |
| `label` | string |
| `default_key` | string |
| `default_pad` *(optional)* | string |

**Returns:** true if the action exists now (boolean); false, with the reason in the log, for a bad id or a key name the game does not know

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_release_input(player, [action])`

Let go of an action a script holds for a player, or of every action the scripts hold for that player when action is left out. It never touches the player's own keys.

| argument | type |
|---|---|
| `player` | int |
| `action` *(optional)* | string, one of: `Move Forward`, `Move Backward`, `Move Left`, `Move Right`, `Turn Left`, `Turn Right`, `Look Up`, `Look Down`, `Quick Turn`, `Use`, `Attack`, `Cast Spell`, `Defend`, `Sneak` |

**Returns:** true when the player plays on that machine, even if nothing was held (boolean); false for a player whose game does not run S.A.M

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input.

### `sam_set_controls(player, [options])`

Change how the keys and the mouse steer a player, for any view that is not from the eyes. move = "screen" makes the movement keys push up, down, left and right on the screen whichever way the player looks ("facing" is the game's own). aim = "pointer" shows a pointer the mouse moves, and the player turns to it, attacks, throws and casts toward it, and uses the thing nearest to it; on a controller the right stick points. aim = "move" turns the player the way they walk. aim = "facing" is the game's own. pointer is a picture for the pointer (one of your images, or "none"), pointer_size its size in pixels, and reach how many tiles away a controller points. Calling it again changes only what you name. (new in 3.20.0)

Made for sam_set_camera_flat, and it also works with the game's own view or a third-person camera. Menus, the inventory and chat keep the normal mouse.

| argument | type |
|---|---|
| `player` | int |
| `options` *(optional)* | table/object (move, aim, pointer, pointer_size, reach); left out: the game's own controls |

**Returns:** true on success (boolean); false, with the reason in the log, for a bad option or a player whose game does not run S.A.M

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input: it runs on the machine the player plays on.

### `sam_set_facing(player, yaw)`

Turn a player to face an angle at once: the number sam_get_facing gives, 0 east and increasing toward +y, so facing a point is atan2(targetY - myY, targetX - myX). The camera turns with the body. It turns only left and right: hold Look Down to look at the floor. Pair it with sam_hold_input(player, "Move Forward") to walk a player toward something, and with sam_press_input(player, "Use") to pick up or use what the player is looking at.

| argument | type |
|---|---|
| `player` | int |
| `yaw` | number (radians, same as sam_get_facing) |

**Returns:** true if the player now faces that way (boolean); false, with the reason in the log, for a player with no body or an angle that is NaN or beyond a million either way (in Lua, an argument that is not a number at all is an error)

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input. The player's own machine reports the new facing to everyone as it reports any turn.

### `sam_set_usable(uid, [prompt])`

Let players press Use on anything: a creature, something you made with sam_spawn_entity, a dropped item, a chest. Your prompt shows over it the way "Open chest" does (60 characters at most), and Use fires player.on_use_entity with target "usable" instead of whatever Use did on it before. Leave the prompt out, or give "", to put its old use back. Quest givers, benches, altars and signs all start here. (new in 3.17.0)

It lasts until the thing or the floor is gone and is not in the save file: set it again in game.on_level_entered. Every mod hears every use, so compare e.uid with the uid you kept. Dead players (ghosts) cannot use it.

| argument | type |
|---|---|
| `uid` | uid |
| `prompt` *(optional)* | string |

**Returns:** true if the prompt is set or taken back (boolean); false, with a warning in the log, for a uid that is not on this floor or is a player

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every S.A.M player sees the prompt and can use the thing, one who joins later too; the event fires on the host with that player's number. A player without S.A.M sees no prompt, and Use does what it always did.

### `sam_stop_momentum(player, [ticks])`

Stop a player dead. Their walking momentum, forward and sideways alike, the push a heavy crossbow's recoil gives and any knockback are cleared at once, so they do not slide on after the keys are let go. sam_set_move_speed only scales new steps: momentum already built up keeps sliding until the game's drag wears it off. With ticks (50 to a second) the player is kept stopped for that many game ticks after the call, so held movement keys move them nowhere in that window; a new call replaces the window, and 0 ends one early. Scripts can still move them: sam_move_entity keeps its collision checks and sam_set_position still places them. Call it right before a scripted leap so leftover walking cannot push the player off its path.

During a hold everything that pushes the player is cancelled with the walking: sam_apply_force, a knockback and the game's own dash move them nowhere, and a shove made just before the stop in the same tick is wiped too, so a leap during a hold must use sam_move_entity. The player can still turn, attack, cast and use things, and anything that places them directly (sam_move_entity, sam_set_position, a teleport) still does. Tried in the game: walking forward, sam_apply_force and sam_move_entity; the dash, a knockback from a hit, sam_set_position and a teleport were read in the code. The ticks are counted on the player's own machine, in ticks the game actually runs (a pause uses none of them), and a hold ends early if the player dies or takes the stairs.

| argument | type |
|---|---|
| `player` | int |
| `ticks` *(optional)* | int (0..3000, default 0) |

**Returns:** true if the player was stopped (boolean); false, with the reason in the log, for a player with no body right now or one whose game does not run S.A.M

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input: it runs on the machine the player plays on, where their movement is worked out, so the host's call about a joiner is carried there and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning.


## Inventory

### `sam_can_items_stack(player, uid_a, uid_b)`

Whether two items would actually combine, using the game's own comparison rather than a guess at it, so things that never stack (readable books, for instance) correctly answer false. Passing the same item twice is false.

| argument | type |
|---|---|
| `player` | int |
| `uid_a` | int |
| `uid_b` | int |

**Returns:** true if the two would merge (boolean), or nil when either uid names no item this machine can see

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil, not false, when either uid names no item this machine can see, because false here means the two would not merge.

### `sam_can_unequip(player, uid)`

Check before promising the player a swap, so a cursed item does not silently refuse halfway through what your mod said it would do.

| argument | type |
|---|---|
| `player` | int |
| `uid` | int |

**Returns:** false if the item is cursed onto them (boolean), or nil when the uid names no item this machine can see

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil, not false, when the uid names no item this machine can see, because false here means cursed and cannot come off.

### `sam_customize_item(item, [options])`

Change how ONE item, or every item of a kind, is named and drawn, what its box says, what its menu offers, what it weighs and whether it wears out: a sword you blessed becomes "Dawnbringer" with a gold border and tells the player what it now does. On one item it goes where the item goes, floors and the save included, exactly as sam_set_item_data does. (new in 3.17.0)

Each call replaces the whole set, so name every option you want to keep. One item's set counts toward the 2048 bytes of its data (the key "sam:custom") and is refused on the same items. A kind's set is not saved: say it in game.on_game_start each time. An item with a set of its own shows nothing of its kind's. Numbers in the box are only words: make them true with a script.

| argument | type |
|---|---|
| `item` | int (one item's uid) or string (every item of that kind: a name such as "IRON_SWORD" or "mymod:item", a category such as "RING", or "*") (names are new in 3.18.0) |
| `options` *(optional)* | table (nil or null gives the item back as it was), one of: `name: string (one line, 64 bytes at most; shown wherever its own name is)`, `name_color: colour (0xRRGGBBAA, its name in the item box) (new in 3.18.0)`, `rows: list (8 at most, under the game's own rows and always in view; each is a string or a table { icon = picture, text = string of at most 120 bytes, color = colour }; light brown, or your colour; a -5 is drawn red and a [word] purple) (new in 3.18.0)`, `tooltip: string or list of strings (lines of text at the end of its tooltip, seen after View item details; green; a +5 is drawn light brown and a -5 red, as in the game's own)`, `label: string (32 bytes at most, in the box's bottom corner instead of Uncursed) (new in 3.18.0)`, `label_color: colour (new in 3.18.0)`, `frame: colour, or a picture (the box's border: the game's painted in that colour, or your picture cut in nine, 16 pixels at the sides, 28 on top and 26 below, 40 by 60 at least) (new in 3.18.0)`, `icon: picture (in the backpack, the hotbar and everywhere else it has one) (new in 3.18.0)`, `badge: picture (the small one in the corner of its slot, 16 by 16) (new in 3.18.0)`, `actions: list of strings (entries of its right-click menu, as sam_set_item_action's, 31 bytes at most each) (new in 3.18.0)`, `weight: number (times its own weight, 0 to 100)`, `unbreakable: boolean (it never wears out)` |

**Returns:** true on success (boolean); false, with a warning in the log, when it is refused

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Works on any player's item, a creature's and a shop's. Every S.A.M player sees it, with the pictures of their own copy of your mod; an item of a player whose game does not run S.A.M is refused.

### `sam_equip_item(item_uid, [on])`

Put on or wield an item a player carries, or take it off with false. It does what Equip in the item menu does, so what was in that slot goes back into the bag, a cursed item stays on, and player.on_equip and player.on_unequip fire. Good for loadouts and for a class that changes weapons by itself. (new in 3.20.0)

It cannot be called while another item is being put on, so not from player.on_equip itself: wait a tick with sam_wait.

| argument | type |
|---|---|
| `item_uid` | int (from sam_get_inventory) |
| `on` *(optional)* | boolean (optional, default true) |

**Returns:** true when the item is worn, or off when on is false (boolean); false, with the reason in the log, when the game did not allow it

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `item_uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_get_backpack_rows(player)`

The rows mods added to a player's backpack. The Backpack cloak's rows are not counted. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** how many rows sam_set_backpack_rows gave the player (number), 0 for none

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_equipped_item(player, slot)`

Get the item NAME equipped in a slot (ARMOR==BREASTPLATE, BOOTS==SHOES). Vanilla items only: it can't name a custom item, so use sam_get_equipped_item_id to test for one. In JavaScript player and slot are required.

| argument | type |
|---|---|
| `player` | int |
| `slot` | string, one of: `WEAPON`, `SHIELD`, `HELMET`, `HELM`, `ARMOR`, `BREASTPLATE`, `GLOVES`, `BOOTS`, `SHOES`, `RING`, `AMULET`, `CLOAK`, `MASK` |

**Returns:** the item name (string; nil/undefined if slot empty)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Ask on the host for anyone but yourself: the host's copy of every player's worn items is exact.

### `sam_get_equipped_item_id(player, slot)`

Get the item ID equipped in a slot. Compare it against sam_item_id("namespace:item") to check whether YOUR custom item is equipped: the id is a number, so the name-returning version above can never match it. In JavaScript player and slot are required.

| argument | type |
|---|---|
| `player` | int |
| `slot` | string, one of: `WEAPON`, `SHIELD`, `HELMET`, `HELM`, `ARMOR`, `BREASTPLATE`, `GLOVES`, `BOOTS`, `SHOES`, `RING`, `AMULET`, `CLOAK`, `MASK` |

**Returns:** the numeric item id (int; nil/undefined if slot empty)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Ask on the host for anyone but yourself: the host's copy of every player's worn items is exact.

### `sam_get_extra_rings(player)`

How many rings a player may wear beside the one in the ring slot. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** how many extra rings sam_set_extra_rings lets the player wear (number), 0 for none

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_inventory_count(player, item_name)`

Count how many of an item (vanilla or custom name) a player holds.

| argument | type |
|---|---|
| `player` | int |
| `item_name` | string |

**Returns:** total count held (number), or nil if this machine cannot see that player's backpack

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own.

### `sam_get_item(uid)`

Everything plain about one item in a single call, rather than a dozen separate getters. The computed values live in their own functions (sam_get_item_name, sam_get_item_value, sam_get_item_weight) because each runs real engine code instead of reading a field.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** a table/object with type, count, beatitude, status, status_name, identified, appearance, owner_uid, droppable, grid_x, grid_y, or nil

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.

### `sam_get_item_ac(uid, [player])`

The armour value. Same caveat as sam_get_item_attack: the optional wearer only matters for cursed-item inversion, not for their skill or stats.

| argument | type |
|---|---|
| `uid` | int |
| `player` *(optional)* | int (optional) |

**Returns:** the armour value (number), or nil

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.

### `sam_get_item_attack(uid, [player])`

The weapon's attack value. The optional player is passed to the engine, but it only affects a few special cases such as shapeshifting and cursed-item inversion: it does NOT add that character's skill or strength, so two ordinary humans get the same number. For a real to-hit you still need the character's own stats.

| argument | type |
|---|---|
| `uid` | int |
| `player` *(optional)* | int (optional) |

**Returns:** the weapon's attack value (number), or nil

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.

### `sam_get_item_data(uid, key)`

Read what a mod wrote on an item. (new in 3.17.0)

| argument | type |
|---|---|
| `uid` | int (an item's uid) |
| `key` | string |

**Returns:** what sam_set_item_data wrote there; nil (Lua) or undefined (JavaScript) when there is nothing

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. The host reads every player's items; a joiner's own code reads that player's own items.

### `sam_get_item_name(uid)`

The item's name, using the alias an unidentified item shows rather than its true name. Note this is the bare name: the blessed, cursed and condition wording the player sees in the tooltip is added separately by the game and is not included here.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** the item's name (string), or nil

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.

### `sam_get_item_owner(uid)`

Who this item belongs to. It is what the shopkeeper's theft rules read, so it is also how a mod knows whether something was taken rather than bought. An item nobody owns returns nil rather than zero.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** the owning entity's uid (number), nil if nobody owns it, or false when the uid names no item this machine can see

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns false, not nil, when the uid names no item this machine can see, because nil already means nobody owns it. On the host it reads a remote player's items from the copy their game reports.

### `sam_get_item_slot(item_type)`

Where this kind of item is worn. Works for custom items too, so an auto-equip mod does not need its own table.

| argument | type |
|---|---|
| `item_type` | int |

**Returns:** one of WEAPON, SHIELD, MASK, HELM, GLOVES, BOOTS, BREASTPLATE, CLOAK, AMULET, RING, or NONE for something that cannot be worn

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_item_value(uid)`

What this pile is worth: the engine's per-item value multiplied by how many you have. Blessing and condition are not part of it, because the engine's own gold value ignores them too; the shop applies those separately when it quotes a price.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** gold value of the whole stack (number), or nil

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.

### `sam_get_item_weight(uid)`

Weight of the whole stack, with the engine's quiver rule applied. Add these up across sam_get_inventory for a carried total.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** weight of this stack (number), or nil

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.

### `sam_get_max_stack(player, uid)`

The ceiling for this item and this player, which differs for arrows, thrown gems and scrap. Read it before writing a count.

| argument | type |
|---|---|
| `player` | int |
| `uid` | int |

**Returns:** the largest this stack may grow (number), or nil

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_identify_item(player, uid)`

Identify an item the way a scroll does, through the engine's own path, so player.on_item_identified fires (once, on the host) and the owning player's screen updates. Calling it on an already-identified item succeeds quietly. An item on the floor, in a chest or in a shop belongs to nobody and is identified for the player you name; only an item in ANOTHER player's backpack is refused.

| argument | type |
|---|---|
| `player` | int |
| `uid` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_inventory_has_space(player)`

Whether the bag has room. This one is genuinely local-only: the inventory grid exists on the machine drawing it, so asking about a remote player would answer about the wrong bag. It returns nil and logs why rather than lying.

| argument | type |
|---|---|
| `player` | int |

**Returns:** true if there is a free slot (boolean), or nil for a remote player

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Answers only for a player on this machine, because it reads that machine's inventory grid: nil for anyone else, on the host too.

### `sam_is_better_armor(uid_new, [uid_current])`

The armour counterpart of sam_is_better_weapon, covering shields, helmets, breastplates, cloaks, boots, gloves and masks. Omit the second item to ask whether it is worth wearing at all, which is only ever true for something that actually goes in one of those slots.

| argument | type |
|---|---|
| `uid_new` | int |
| `uid_current` *(optional)* | int (optional) |

**Returns:** true if the first is an upgrade (boolean), or nil when a uid you gave names no item this machine can see

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns nil, not false, when either uid names no item this machine can see, including a second uid that was given but names nothing, so it never silently compares against nothing.

### `sam_is_better_weapon(uid_new, [uid_current])`

The same comparison monsters use when deciding what to pick up. Omit the second item to ask whether it is worth taking at all, which is only ever true for an actual weapon.

| argument | type |
|---|---|
| `uid_new` | int |
| `uid_current` *(optional)* | int (optional; omit to compare against nothing) |

**Returns:** true if the first is an upgrade (boolean), or nil when a uid you gave names no item this machine can see

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns nil, not false, when either uid names no item this machine can see, including a second uid that was given but names nothing, so it never silently compares against nothing.

### `sam_is_item_equipped(player, uid)`

Whether this specific item is currently equipped, as opposed to merely being in the bag. A spare identical ring in the bag does not count.

| argument | type |
|---|---|
| `player` | int |
| `uid` | int |

**Returns:** true if that player is wearing or wielding this exact item (boolean), or nil when the uid names no item this machine can see

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host it answers for a remote player's items too, from the copy their game reports. It returns nil when the uid names no item this machine can see, and it is true only for the exact item being worn, so a spare identical ring does not read as equipped. It agrees with the equipped flag in sam_get_inventory.

### `sam_is_melee_weapon(uid)`

The engine's own test, so it agrees with what the game counts as melee for skill and damage purposes.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true for a melee weapon (boolean), or nil when the uid names no item this machine can see (a warning names the function once)

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. On the host this answers for every player's items, including the uids sam_get_inventory hands back for a remote player. When the uid names nothing this machine can see it returns nil rather than false, and a warning names the function once.

### `sam_is_potion_bad(uid)`

The same judgement the game's own AI uses when deciding whether to throw a potion at you rather than drink it.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true if drinking this is a bad idea (boolean), or nil when the uid names no item this machine can see (a warning names the function once)

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. On the host this answers for every player's items, including the uids sam_get_inventory hands back for a remote player. When the uid names nothing this machine can see it returns nil rather than false, and a warning names the function once.

### `sam_is_ranged_weapon(item_type)`

Takes a TYPE, so it answers for an item you have not spawned.

| argument | type |
|---|---|
| `item_type` | int |

**Returns:** true for a bow, crossbow or sling (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_is_shield(uid)`

Covers everything worn in the shield hand, not only shields: lanterns, torches, quivers, spellbooks and crystal shards all count, as does any custom item your mod marks for the shield slot.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true if this occupies the offhand slot (boolean), or nil when the uid names no item this machine can see (a warning names the function once)

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. On the host this answers for every player's items, including the uids sam_get_inventory hands back for a remote player. When the uid names nothing this machine can see it returns nil rather than false, and a warning names the function once.

### `sam_item_has_trait(item_type, trait)`

The item counterpart of sam_monster_has_trait. Takes a TYPE. Answers for the twelve traits a mod can declare. RANGED, QUIVER, FOCI, INSTRUMENT and THROWN_BALL are also true for the vanilla items the game already puts on those lists. The other seven, UNBREAKABLE included, report only what a mod declared, so every vanilla item answers false for them, a vanilla artifact too. An unknown trait name is refused with the valid list logged rather than silently returning false.

| argument | type |
|---|---|
| `item_type` | int |
| `trait` | string, one of: `RANGED`, `QUIVER`, `FOCI`, `INSTRUMENT`, `THROWN_BALL`, `SHIELD_SLOT`, `POTION_BAD`, `AUTOMATON_FOOD`, `TINKER_THROWABLE`, `USABLE`, `BEATITUDE_AC`, `UNBREAKABLE` |

**Returns:** true if the type has that trait (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_pick_item(id, [options], [player])`

Ask a player to choose one of their own items. Their inventory opens with your words over it, what does not fit is greyed out, and their next click on an item is the answer: player.on_item_picked. A right-click, or closing the inventory, answers with item_uid 0. (new in 3.18.0)

One question a player at a time: another mod's is answered with item_uid 0. Close your own modal panel first, or it lies over the inventory. Check the answer again before you act on it: the item may be gone by then.

| argument | type |
|---|---|
| `id` | string (your name for this question) |
| `options` *(optional)* | table (nil or null calls the question off, with no event), one of: `text: string (the words at the top of the screen; default "Choose an item")`, `items: string or list of strings (what may be picked: names, "mymod:item", categories such as "WEAPON"; default anything)`, `with_data: string (only items with this key of your sam_set_item_data)`, `without_data: string (only items without it)` |
| `player` *(optional)* | int (who picks; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true when the player is being asked (boolean); false, with a warning in the log, when it is refused

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_set_backpack_rows(player, rows)`

Give a player more room: rows of 5 slots under the normal backpack. The Backpack cloak's 2 rows come on top, 5 in all. The rows are kept in the savegame. (new in 3.20.0)

When rows go away, what lay in them falls to the floor, as it does when the Backpack cloak comes off. A screen split top and bottom has room for 2 rows.

| argument | type |
|---|---|
| `player` | int |
| `rows` | int (0 to 5; 0 is the normal bag) |

**Returns:** true on success (boolean); false, with a warning in the log, for a bad player or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player whose game does not run S.A.M keeps the normal bag.

### `sam_set_extra_rings(player, count)`

Let a player wear more rings than one. With a ring in the ring slot, Equip on another ring puts that one on as well: it stays in the backpack with the worn mark, and its power counts. Equip on it again takes it off, unless it is cursed. player.on_equip and player.on_unequip fire with slot "ring". The count and the worn rings are kept in the savegame. (new in 3.20.0)

sam_get_equipped_item(player, "ring") names the ring in the ring slot only. sam_get_inventory marks every worn ring as equipped.

| argument | type |
|---|---|
| `player` | int |
| `count` | int (0 to 4; 0 is the normal game) |

**Returns:** true on success (boolean); false, with a warning in the log, for a bad player or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player whose game does not run S.A.M wears one ring.

### `sam_set_item_action(item, words, [player])`

Add your own entries to the menu a player gets by right-clicking that kind of item: "Consume" on a rock, "Sharpen" on every weapon. Picking one does nothing by itself; it fires player.on_item_action on the host and your script does the rest. For one single item use sam_customize_item's actions. (new in 3.17.0)

Each mod has its own entries for a kind of item, and the menu shows 4 from mods at most. They last until the run ends: set them in game.on_game_start, for the players whose class should have them. They show in the backpack and on the hotbar, not while a shop, a chest or a crafting screen is open. On a gamepad with the item menu turned off in the settings, one shows only on items whose confirm button is free.

| argument | type |
|---|---|
| `item` | string (an item's name, "GEM_ROCK", or "mymod:item"; a category such as "WEAPON", or "*" for every item, are new in 3.18.0) |
| `words` | string (31 bytes at most) or a list of them (new in 3.18.0); nil or null takes your entries away |
| `player` *(optional)* | int (whose menu; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false, with a warning in the log, for an unknown item or too many words

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_set_item_appearance(uid, appearance)`

Set the appearance number, which chooses a readable book's contents and which potion or scroll look an unidentified item shows. REFUSED on the types where this field is not decoration: a spell tome stores its spell here, a loot bag its contents, the robots their health and a scepter its charges, and all of that is written to the save, so changing it would permanently alter what the item is.

| argument | type |
|---|---|
| `uid` | int |
| `appearance` | int |

**Returns:** true on success (boolean), false if the type is refused

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_set_item_beatitude(uid, value)`

Bless or curse an item. Clamped to a range the tooltips and damage maths can actually represent. A worn item's new blessing reaches the host's copy used for combat.

| argument | type |
|---|---|
| `uid` | int |
| `value` | int (-100 to 100; negative is cursed) |

**Returns:** true on success (boolean)

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_set_item_count(uid, count)`

Set how many are in a stack, up to the item's own limit; a larger number is refused rather than silently wrapped, and sam_get_max_stack tells you the ceiling. A count of zero or less DESTROYS the item, which happens a moment later rather than instantly: the game is still using that item at the point your script runs, so the removal is queued and carried out on the next frame. Destroying an equipped item is refused, because the engine's cleanup identifies items by their contents and cannot tell two identical ones apart.

| argument | type |
|---|---|
| `uid` | int |
| `count` | int |

**Returns:** true if accepted (boolean)

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_set_item_data(uid, key, value)`

Write something on ONE item, and it stays with that item: how many it has killed, who made it, which enchantment it holds. A number, a string, true or false, or a table. It goes where the item goes: worn, dropped, in a chest, in a shop, with an ally or another player, to the next floor and into the save. Read it back with sam_get_item_data. (new in 3.17.0)

Your key belongs to your mod; write "othermod:key" to reach another mod's. An item holds 2048 bytes at most. It works on an item in a backpack, on a creature, in a shop or in a chest; an item lying on the ground has no item uid until someone picks it up. Refused on the items sam_set_item_appearance refuses (tomes, readable books, mail scrolls, robots, a scepter, a feather, a loot bag, spells). Writing on a pile writes on the whole pile, and two piles merge only when what is written on them is the same. To change the item's name and tooltip, use sam_customize_item.

| argument | type |
|---|---|
| `uid` | int (an item's uid) |
| `key` | string |
| `value` | any (nil or null takes the key away) |

**Returns:** true on success (boolean); false, with a warning in the log, when it is refused

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Works on any player's item. The host keeps the data and sends it to every S.A.M player; an item of a player whose game does not run S.A.M is refused. Write when something happens (a kill, a hit), not on every tick: each write is a message to every player.

### `sam_set_item_droppable(uid, droppable)`

Set an item's droppable flag. Know what the game reads it for: a monster's items when it dies (and no item uid can reach a monster's inventory today), and worn armour a thief steals, which copies the flag. On a player's item it therefore matters only if a thief steals it while it is worn. The true or false is required: leaving it out is refused rather than treated as false.

| argument | type |
|---|---|
| `uid` | int |
| `droppable` | boolean (required) |

**Returns:** true on success (boolean)

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_set_item_owner(uid, owner_uid)`

Reassign ownership. This is how a soulbound or stolen-goods mod says what it means using the game's own bookkeeping instead of inventing a parallel one.

| argument | type |
|---|---|
| `uid` | int |
| `owner_uid` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning. An owner set on a client player's item stays while it is in their backpack, but is lost if they drop it: the game's drop packet carries no owner.

### `sam_set_item_status(uid, status)`

Set an item's condition, as a name or as a number from 0 (BROKEN) to 4 (EXCELLENT). Anything outside that range is refused rather than quietly rounded to the nearest end, so a wrong number tells you instead of half working. A string is always read as a name, so pass 3 and not "3". Note that dropping a worn item to BROKEN does not take it off: the game refuses to USE a broken item but leaves it equipped, and that is vanilla behaviour rather than something this call gets wrong.

| argument | type |
|---|---|
| `uid` | int |
| `status` | string name or int 0-4, one of: `BROKEN`, `DECREPIT`, `WORN`, `SERVICABLE`, `EXCELLENT` |

**Returns:** true on success (boolean), false if the status is out of range

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.


## Live patching

### `sam_add_class_passive(class, effect)`

Grant a class a permanent status effect at character creation (bakes at creation; run at mod-load).

| argument | type |
|---|---|
| `class` | any, one of: `classnum (int)`, `"namespace:class" (string)` |
| `effect` | any, one of: `EFF_ id (int)`, `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_patch_class(class, patch)`

Override a class's STARTING stats/skills (patch = { STR, DEX, ..., MAXHP, skills = {...} }). Reverts on unload. Tables are read the same way in Lua and JavaScript: keys are case-insensitive, number fields take only numbers and text fields only strings.

| argument | type |
|---|---|
| `class` | any, one of: `classnum (int)`, `"namespace:class" (string)` |
| `patch` | table |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table. A patch left over from an earlier singleplayer game can still shape a client's FIRST character in a co-op run, because that character is built before the host's table arrives: patch classes when your mod loads, or reload mods before hosting.

### `sam_patch_item(item, patch)`

Override an item type's base fields live: { weight, value/gold_value, level, category, slot, tooltip, name/name_identified, name_unidentified, attributes = {...} }. An unrecognised category or slot name is refused rather than being read as WEAPON or NO_EQUIP, which are real values that would have applied silently. The whole patch is checked before any of it is written, so a false really does mean the item is untouched. Tables are read the same way in Lua and JavaScript: keys and category and slot names are matched without regard to case, number fields take only numbers and text fields only strings, and value beats gold_value and name_identified beats name.

| argument | type |
|---|---|
| `item` | any, one of: `item id (int)`, `vanilla name (string)`, `"ns:item" (string)` |
| `patch` | table |

**Returns:** true on success (boolean); false if a category or slot name is not recognised, and then nothing at all is changed

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_patch_monster(monster, patch)`

Override a monster type's base stats (e.g. { HP, MAXHP, STR }) for future spawns; also zero RANDOM_* for exact values.

| argument | type |
|---|---|
| `monster` | any, one of: `monster type id (int)`, `monster type name (string)` |
| `patch` | table |

**Returns:** true if any field applied (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_remove_class_passive(class, effect)`

Remove a class passive effect previously added.

| argument | type |
|---|---|
| `class` | any, one of: `classnum (int)`, `"namespace:class" (string)` |
| `effect` | any, one of: `EFF_ id (int)`, `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_unpatch_class(class)`

Revert a class stat/skill patch.

| argument | type |
|---|---|
| `class` | any, one of: `classnum (int)`, `"namespace:class" (string)` |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.


## Lobby

### `sam_lobby_add_slot_action(id, label)`

Put a link on every empty player slot of the host's lobby, like "+ Add Companion". Pressing it fires lobby.on_slot_action with your namespace as mod, this id as action and the slot. Call it at top level, beside sam_register_action. Registering the same id again changes its label.

An empty slot shows the first two actions registered across all loaded mods. Links are not drawn in a lobby for a saved game or in the tutorial, and only the host sees them.

| argument | type |
|---|---|
| `id` | string (letters, digits, _ . -; up to 32) |
| `label` | string (up to 40 bytes) |

**Returns:** true when the action exists (boolean); false for a bad id or label, or when four actions are already registered

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Every machine registers it as the mod loads; only the host draws the links, because only the host can claim a slot.

### `sam_lobby_clear_card(slot)`

Give a slot back: your card goes, the slot unlocks, and it shows what an empty slot shows again, links included.

| argument | type |
|---|---|
| `slot` | int (1-3) |

**Returns:** true when the slot was yours and is free again (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_lobby_get_slot(slot)`

What a lobby slot holds right now: a player (with the name shown for them), a mod's card, nothing (open: no player is there, and the host may claim it while a lobby is open), or nothing that can be used (closed by the player-count setting, or a saved game's lobby). Use it to offer "follows: <player>" choices on a card.

| argument | type |
|---|---|
| `slot` | int (0-3) |

**Returns:** a table { slot, state = "player", name } | { slot, state = "card", mod, title } | { slot, state = "open" } | { slot, state = "closed" }, or nil/undefined for a slot that does not exist

**Multiplayer:** `local`. Answers for the machine running the script. Per machine: a client knows the cards the host sent it.

### `sam_lobby_set_card(slot, card)`

Claim an empty player slot and show your own card in it, or redraw a card you already show there. The slot is locked while you hold it, so nobody can join into it. The host's card has its controls: a cycle row draws < and > (input "prev" / "next"), a buttons row draws its buttons (input "click"), and every press fires lobby.on_card_input with the control's id. Redraw by calling this again with the new card; nothing about the card is kept but what you send.

Only while a lobby is open: from lobby.on_lobby_opened, lobby.on_slot_action, lobby.on_card_input or a setting change. A lobby for a saved game takes no cards. The cards are forgotten when the run starts, so keep what the player chose in your own script and use it from game.on_game_start.

| argument | type |
|---|---|
| `slot` | int (1-3) |
| `card` | table, one of: `title: string (up to 31 bytes)`, `edit_title: boolean (the host can type over the title; sent as control "title", input "text")`, `rows: array of up to 5 rows, each one of { text = "..." } | { cycle = "control", text = "..." } | { buttons = { "control", ... }, labels = { "...", ... } } (1 to 3 buttons; text and labels up to 40 bytes, and a letter outside plain English takes 2 to 4; a control id is letters, digits, _ . -, up to 32)`, `preview: { race = "human", class = "warrior", sex = "male" | "female", appearance = 0-17 } ((new in 3.16.0) the slot shows this character above the card, the way a player's slot shows theirs: ids from sam_party_choices, the class's starting gear; left out = no character)`, `note: { "...", ... } ((new in 3.16.0) up to 3 lines of up to 40 bytes, drawn in a strip under the card: what the card's choices mean; left out = no strip)` |

**Returns:** true when the card is shown (boolean); false, with the reason in the log, for a slot with a player in it, a slot the lobby has closed, a slot another mod holds, a card that breaks a limit or is too long in all to send (about 430 bytes of text), no lobby open, a saved game's lobby, or a call on a client

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A S.A.M player in the lobby sees the card read-only and follows every change; a player on a stock game sees a locked slot. (new in 3.16.0) The preview is drawn on every S.A.M machine that has that race and class; one that does not shows the card without a character.


## Logging

### `sam_log(msg)`

Write a line to sam_log.txt (the only output channel). Also exposed as sam.log(msg) in Lua.

| argument | type |
|---|---|
| `msg` | string |

**Returns:** nothing

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_message(player, text)`

Show a line in a player's in-game message log.

| argument | type |
|---|---|
| `player` | int |
| `text` | string |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A line sent to a player on another machine is shown with one leading space, so that player's game can never mistake it for one of Barony's own messages that it acts on.

### `sam_test_done(passed, failed)`

End an unattended test run started with barony.exe -samtest=YourMod. Writes the verdict to sam_log.txt and quits the game, setting the process exit code to 0 when failed is 0 and 1 otherwise, so a script can run your mod's tests and read the answer without anyone playing.

Outside a -samtest run it does nothing and returns false, so it is safe to leave in a published mod. A run that never calls it is stopped by the watchdog and reports exit code 2: a test that hangs has failed, not passed.

| argument | type |
|---|---|
| `passed` | int (how many checks passed) |
| `failed` | int (how many failed) |

**Returns:** true if this was an unattended test run and it has now ended (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.


## Loot

### `sam_add_item_to_container(uid, item, [count], [status], [beatitude], [identified], [appearance])`

Put an item into a chest (open or closed), a mimic, a creature's pockets, or a shopkeeper's stock. Defaults: one, EXCELLENT, uncursed, identified, a random appearance. A shopkeeper's stock is laid out again by price so the new item has a slot the window can show; a potion added to a shop takes its standard appearance, as generated stock does.

A creature's pockets are what it DROPS when it dies, so this is also "give this monster a drop". A worn slot (helmet, weapon) is not a container: use sam_monster_equip for those. A chest a player has open goes through the engine's own add path, which tells that player's machine; a closed chest is served whole on the next open.

| argument | type |
|---|---|
| `uid` | int (a chest, or a creature) |
| `item` | any, one of: `item type (int)`, `vanilla name`, `"namespace:item"` |
| `count` *(optional)* | int |
| `status` *(optional)* | int (0 BROKEN .. 4 EXCELLENT) |
| `beatitude` *(optional)* | int |
| `identified` *(optional)* | boolean |
| `appearance` *(optional)* | int |

**Returns:** the new item's uid (int), or nil/undefined when refused

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only. A chest's contents are served to whoever opens it and a shop's when it is entered, so nothing else needs sending. A player on another machine who is browsing the shop has their window closed with the engine's own SHPC; their next talk serves the new stock. A chest they have open gets the item as a new stack, so their window shows it.

### `sam_get_loot_pool(category, min_level, max_level, [context])`

The set of items a random roll of that category and level window would draw from: the sheet's item_level test (so a sam_patch_item level counts), mod-registered items, and the loot tables (an item weighted 0, outside its floor window, or kept out of the given context is absent). Without a context the context rule is not tested. The per-roll chance drops the engine makes on five items (tin opener, lantern, frying pan, backpack, grass sprig), the store-type exclusions and the GEM shortcut (nine gem rolls in ten return glass before the pool is read) are not in it; they happen inside the roll.

level in each entry is the sheet's item_level, the floor threshold; weight is the table's weight (1 unless you set one). An empty array means the roll would return the fallback (GEM_ROCK, or what sam_set_loot_fallback named).

| argument | type |
|---|---|
| `category` | string, one of: `WEAPON`, `ARMOR`, `AMULET`, `POTION`, `SCROLL`, `MAGICSTAFF`, `RING`, `SPELLBOOK`, `GEM`, `THROWN`, `TOOL`, `FOOD`, `BOOK` |
| `min_level` | int |
| `max_level` | int |
| `context` *(optional)* | string, one of: `floor`, `chest`, `shop`, `monster`, `recipe`, `console`, `other` |

**Returns:** array of { type, name, level, weight }, or nil/undefined for a category that is not one

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads tables every S.A.M machine keeps a copy of, so a client answers the same as the host once the host's table calls have reached it.

### `sam_remove_item_from_container(uid, item, [count])`

Take an item out of a chest, a mimic, a creature's pockets or a shop's stock: by the item's own uid, or by type (the first stack of that type). count takes that many from the stack; 0 or omitted removes it.

sam_get_container_items does not list item uids, so removal by type is the usual form. A chest a player has open is closed first (there is no packet for "the host took this out"); the next open serves the contents as they now are. A shop window open on it is closed the same way. Called from inside world.on_loot_rolled or world.on_before_spellbook_reroll on the very item the event is about, the removal happens at the next frame (the engine is still writing to that item); it is gone before anyone can see it.

| argument | type |
|---|---|
| `uid` | int (a chest, or a creature) |
| `item` | any, one of: `an item uid the container's list holds`, `item type (int)`, `vanilla name`, `"namespace:item"` |
| `count` *(optional)* | int (0 or omitted: the whole stack) |

**Returns:** true if something was removed (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only; see sam_add_item_to_container.

### `sam_roll_loot(category, min_level, max_level, [context])`

One roll of the engine's own loot curve, exactly as a chest or a shop makes it: the level window, the loot tables, world.on_before_loot_roll, the spellbook re-draw, world.on_loot_rolled. Use it for your own drops instead of re-implementing the curve. The context (default "other") is what the tables and the events see.

It draws from the game's own local generator, the one gameplay uses for a monster's attack roll: a seeded run's floors come from the seed and are unchanged by it; in an unseeded run each call advances the stream the next floor's seed is drawn from, exactly as that attack roll does. It answers with a TYPE, not an item: make the item with sam_spawn_item or sam_add_item_to_container. Refused from inside a loot event handler (world.on_before_loot_roll, world.on_loot_rolled, ...): a nested roll would fire a nested event into the store the outer handler is writing.

| argument | type |
|---|---|
| `category` | string, one of: `WEAPON`, `ARMOR`, `AMULET`, `POTION`, `SCROLL`, `MAGICSTAFF`, `RING`, `SPELLBOOK`, `GEM`, `THROWN`, `TOOL`, `FOOD`, `BOOK` |
| `min_level` | int |
| `max_level` | int |
| `context` *(optional)* | string, one of: `floor`, `chest`, `shop`, `monster`, `recipe`, `console`, `other` |

**Returns:** an item type (int), or nothing (Lua: no value, JS: undefined) when refused

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.

### `sam_set_loot_category_weight(category, weight)`

How often the "any category" draw lands on a category. Four places make that draw: a random floor item, a completely-random chest, the general store, and a troll's hoard. 1 is vanilla, 0 never, N is N times as likely. With no category weighted the draw is the vanilla code, including its quirks (a floor THROWN result is re-rolled two times in three, a floor BOOK half the time); the moment any category is weighted the draw becomes one weighted pick and those quirks are gone for it.

Weighting every category 0 is refused at roll time (the vanilla draw is used and the log says so once). This does not affect rolls that name their category (a scroll chest rolls SCROLL whatever you set). The host re-sends every loot table to a joiner when they say hello, so a value set at the main menu, from mod.on_setting_changed or in an earlier run reaches them too.

| argument | type |
|---|---|
| `category` | string, one of: `WEAPON`, `ARMOR`, `AMULET`, `POTION`, `SCROLL`, `MAGICSTAFF`, `RING`, `SPELLBOOK`, `GEM`, `THROWN`, `TOOL`, `FOOD`, `BOOK` |
| `weight` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_set_loot_context(item, context, allowed)`

Keep an item out of one kind of roll (false) or let it back in (true, the default): "artifacts on the floor and in chests, never in a store" is sam_set_loot_context("ARTIFACT_SWORD", "shop", false). The contexts: floor (items placed while the level is built), chest (a chest or mimic being filled), shop (a shopkeeper stocking), monster (a creature's starting gear), recipe (the potion an alchemy skill-up teaches), console (/sam_loot, /itemlevelcurve), other (sam_roll_loot with no context).

The recipe context exists so a randomizer does not teach the player to brew an artifact: keep everything that is not a potion out of "recipe" if you open the POTION pool. The lockpick capstone reward rolls in the chest context. The host re-sends every loot table to a joiner when they say hello, so a value set at the main menu, from mod.on_setting_changed or in an earlier run reaches them too.

| argument | type |
|---|---|
| `item` | any, one of: `item type (int)`, `vanilla name`, `"namespace:item"` |
| `context` | string, one of: `floor`, `chest`, `shop`, `monster`, `recipe`, `console`, `other` |
| `allowed` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_set_loot_fallback(category, item, [context])`

What a roll returns when NOTHING in the category fits its window, instead of the engine's GEM_ROCK. The Hamlet's Arms & Armour store rolls weapons from level 10 up: a sheet where every weapon is level 0 fills it with fourteen rocks. A fallback swaps each rock for the one named item, so it does not make that store work: widen its window in world.on_before_loot_roll (e.min_level) for that. Set per category, and per context when it should differ (a rock in a chest is fine, in a shop it is a bug); "ANY" is the any-category draw the lockpick capstone reward makes. item nil removes the rule.

The fallback is not weighed, windowed or context-tested: it is returned as named. world.on_loot_rolled reports is_fallback = 1 for these rolls, so a handler can tell a fallback rock from a garbage-chest rock. The host re-sends every loot table to a joiner when they say hello, so a value set at the main menu, from mod.on_setting_changed or in an earlier run reaches them too.

| argument | type |
|---|---|
| `category` | string, one of: `ANY`, `WEAPON`, `ARMOR`, `AMULET`, `POTION`, `SCROLL`, `MAGICSTAFF`, `RING`, `SPELLBOOK`, `GEM`, `THROWN`, `TOOL`, `FOOD`, `BOOK` |
| `item` | any, one of: `item type (int)`, `vanilla name`, `"namespace:item"`, `nil: vanilla again` |
| `context` *(optional)* | string, one of: `floor`, `chest`, `shop`, `monster`, `recipe`, `console`, `other` |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_set_loot_floor_range(item, min_floor, [max_floor])`

A window on the CURRENT FLOOR NUMBER inside which the item may roll, checked beside the sheet's item_level. max_floor is the ceiling vanilla has no knob for ("leather armour stops appearing after floor 10"); leave it out for no ceiling. sam_set_loot_floor_range(item, 0) removes the rule.

This is the dungeon floor the roll happens on, not the roll's level window: a chest on floor 3 rolls its contents with max_level 8, and this rule still asks about floor 3. Refused when max_floor is below min_floor. The host re-sends every loot table to a joiner when they say hello, so a value set at the main menu, from mod.on_setting_changed or in an earlier run reaches them too.

| argument | type |
|---|---|
| `item` | any, one of: `item type (int)`, `vanilla name`, `"namespace:item"` |
| `min_floor` | int |
| `max_floor` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_set_loot_weight(item, weight)`

How likely one item is inside any roll that considers it: 1 is vanilla, 0 is never, 5 is five times as likely as a weight-1 item in the same draw. Applies everywhere the engine rolls from the item sheet: floor items, chests, shops, monster gear, the lockpick reward, sam_roll_loot. Last call wins.

Weight 0 removes the item from the pool but does not change how many random numbers the engine draws, so a seeded dungeon still walks the same rooms; any weight above 1 turns that roll into a weighted draw and the dungeon's item sequence changes from that roll on. A weight does not put an item INTO the pool: an item with item_level -1 (artifacts, orbs, class books) needs sam_patch_item(item, { level = N }) first. The host re-sends every loot table to a joiner when they say hello, so a value set at the main menu, from mod.on_setting_changed or in an earlier run reaches them too.

| argument | type |
|---|---|
| `item` | any, one of: `item type (int)`, `vanilla name, e.g. "ARTIFACT_SWORD"`, `"namespace:item"` |
| `weight` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table. A client of a host without S.A.M, and a stock 5.0.2 client, roll vanilla floor loot from the seed, so their floors differ from the host's.

### `sam_set_shop_stock(shopkeeper_uid, items)`

Replace a shopkeeper's stock with exactly this list, then run the engine's price-sorted slot layout. The data-driven consumables the store type always sells (the bottom-right row) stay. Meant for world.on_before_shop_stock (return false, then stock it from world.on_shop_stocked) or for any shop at any time. An empty list empties the shop of everything but the consumables.

Each entry defaults to one, SERVICABLE, uncursed, identified. The whole list is validated before the shop is touched, so false always means the shop is as it was. The mysterious merchant keeps his fixed arrangement: new items there take the next free slot.

| argument | type |
|---|---|
| `shopkeeper_uid` | int |
| `items` | table (array of { item, count, status, beatitude, identified } tables, or bare item names / ids) |

**Returns:** true on success (boolean); false and nothing changed when an entry is not an item

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only. A player on another machine who has the shop open has their window closed with the engine's own SHPC; their next talk serves the new stock.

### `sam_set_shop_type(shopkeeper_uid, store_type)`

What kind of store a shopkeeper opens. Only before it has stocked: the tick it was spawned with sam_spawn_monster, or a shopkeeper placed by the map before its first tick. After that the type has been read and the call is refused with the reason.

For a shopkeeper that has already stocked, world.on_before_shop_stock is too late as well; change what it SELLS with sam_set_shop_stock instead. sam_spawn_monster's own shop_type argument does the same thing at spawn time.

| argument | type |
|---|---|
| `shopkeeper_uid` | int |
| `store_type` | int (0 arms, 1 hats, 2 jewelry, 3 books, 4 apothecary, 5 staves, 6 food, 7 hardware, 8 hunting, 9 general, 10 mysterious) |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only; the store type travels with the shopkeeper's stats.

### `sam_set_spell_droppable(spell, allowed, [min_floor])`

Whether a spell's book (or tome) may come out of a spellbook roll, from min_floor (default 0), or never. Every rolled spellbook is re-drawn by the engine from the spell table after the item roll, using each spell's drop_table floor and hiding class, race and monster spells outright; this overrides that rule for one spell. This is the way to put a class spellbook into the loot pool: a level patch on the book alone is undone by the re-draw.

A spell that has no spellbook or tome can never be produced by a roll however droppable it is declared; the call warns and keeps the entry. The difficulty ladder (spell difficulty against floor) still applies to an allowed spell; force one from world.on_before_spellbook_reroll to skip it. The host re-sends every loot table to a joiner when they say hello, so a value set at the main menu, from mod.on_setting_changed or in an earlier run reaches them too.

| argument | type |
|---|---|
| `spell` | any, one of: `"SPELL_FIREBALL" (a SPELL_ name)`, `"namespace:spell"`, `spell id (int)` |
| `allowed` | boolean |
| `min_floor` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.


## Mechanisms

### `sam_power_entity(uid, on)`

Power a mechanism on or off, as a switch wired to it would.

| argument | type |
|---|---|
| `uid` | uid |
| `on` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_door(uid, open)`

Open or close a door. Find one with sam_find_entities(x, y, r, "door"), or "iron_door" (new in 3.20.0).

| argument | type |
|---|---|
| `uid` | uid |
| `open` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_door_locked(uid, locked)`

Lock or unlock a door.

| argument | type |
|---|---|
| `uid` | uid |
| `locked` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_toggle_switch(uid)`

Flip a lever or switch, driving whatever it is wired to.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.


## Monsters

### `sam_alert_allies(uid, [attacker_uid])`

Wake every ally near this monster onto an attacker, the way the engine does when something is hit in a room full of its friends. The attacker may be left out for "alerted by nothing in particular".

| argument | type |
|---|---|
| `uid` | uid |
| `attacker_uid` *(optional)* | uid |

**Returns:** true if the call ran (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_apply_monster_effect(uid, effect, ticks, [strength])`

Apply a status effect to a monster by UID for N ticks. Optional strength (new in 3.18.0) sets the tier for effects that carry one, as in sam_apply_effect. COMMAND is the useful one: with a player's index + 1 the monster fights on that player's side until it runs out or the player hits it, without taking one of their follower places. POLYMORPH turns the monster into another one for good (new in 3.18.0): that is a new creature with a new uid, on the next frame, and bosses and shopkeepers stay as they are.

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `ticks` | int |
| `strength` *(optional)* | int 1-255 (new in 3.18.0) |

**Returns:** true unless immune (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_carry_creature(carrier_uid, uid, [forward], [up])`

Pick a creature up. From now on it is wherever the carrier's hands are, facing the same way, until sam_put_down_creature or sam_throw_creature. It cannot move or attack, and nothing can hit it. Call it again to change how it is held. (new in 3.20.0)

One creature in one pair of hands, and a creature that carries something cannot be picked up itself. A carrier who dies or leaves lets go. Nobody takes it along to the next floor. Held high, it is out of a player's own first-person view; held low and close, it fills it.

| argument | type |
|---|---|
| `carrier_uid` | uid (a player's sam_get_player_uid, or another creature) |
| `uid` | uid (the creature to pick up) |
| `forward` *(optional)* | number (tiles in front, 0 to 3, default 0.8) |
| `up` *(optional)* | number (tiles off the floor, -0.5 to 1, default 0.3) |

**Returns:** true once it is held (boolean); false, with the reason in the log, for a uid that is no living creature, a player as the one to carry, hands that are full, or a creature somebody else holds

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees it in the carrier's hands without delay; in a stock game it follows a little behind and stays on the floor.

### `sam_clear_monster_nametag(uid)`

Put Barony's own nametag back on a creature styled with sam_set_monster_nametag: its leader sees it in the player colour again, and a creature that had no tag before has none. True for a monster that was not styled. (new in 3.16.0)

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true (boolean); false, with the reason in the log, for a uid that is not a monster

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The vanilla tag comes back on every player's machine that runs S.A.M; a stock game never saw the style.

### `sam_clear_monster_target(uid, [force])`

Make a monster forget its current target.

The engine can REFUSE (a monster whose AI insists keeps its target unless you pass force) and that refusal is passed straight through, so false means "it would not" rather than "nothing happened".

| argument | type |
|---|---|
| `uid` | uid |
| `force` *(optional)* | boolean |

**Returns:** true if it let go (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_get_carried_creature(carrier_uid)`

Whom a player or a creature carries. (new in 3.20.0)

| argument | type |
|---|---|
| `carrier_uid` | uid |

**Returns:** the uid of the creature it carries, or nil/undefined for empty hands

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_monster_data(uid, key)`

Read per-monster scratch data (boss phases, etc.); in-memory, cleared on shutdown.

| argument | type |
|---|---|
| `uid` | uid |
| `key` | string |

**Returns:** the stored value, or nil/undefined

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_monster_effect_duration(uid, effect)`

How many ticks of an effect a monster has left.

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** remaining ticks (int; 0 inactive, -1 permanent; nil on a client)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_monster_effect_strength(uid, effect)`

A monster effect's strength/magnitude.

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** strength/tier (int; 0 if inactive)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_get_monster_effects(uid)`

Every active effect on a monster at once. Custom slots appear under the id you declared them with, like "mymod:frostbite", and vanilla ones under the lowercase name the effect events use.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** array/table of { name, ticks, strength }

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript). In Lua the names now match JavaScript and the effect events: lowercase for a vanilla effect, the mod's 'ns:effect' for a custom one, and 'CUSTOM:<id>' for an unnamed slot. A Lua script comparing against 'POISONED' must change.

### `sam_get_monster_stat(uid, stat)`

Read a monster's stat by UID. DEX aliases SPEED.

| argument | type |
|---|---|
| `uid` | uid |
| `stat` | string, one of: `STR`, `DEX`, `SPEED`, `CON`, `INT`, `PER`, `CHR`, `HP`, `MAXHP`, `MP`, `MAXMP`, `LEVEL`, `LVL` |

**Returns:** the stat value (number; 0 if not a monster)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_get_monster_target(uid)`

Get the player index a monster is currently targeting (if any).

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the targeted player index, or -1 (number); nil on a client

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). A client's call returns nil, never 0, because 0 would read as "hunting the host".

### `sam_get_monster_target_uid(uid)`

Read back what a monster is currently hunting, as a uid, whether that is a player, another monster or anything else with a body.

sam_get_monster_target answers a player INDEX and -1 for everything else, so it cannot see a monster hunting another monster. This is the reader that matches sam_set_monster_target_uid. The stored number is resolved before it is handed back: a monster does not forget its target when that target dies, and the engine reuses uids, so a raw read could name something else entirely.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the uid of whatever this monster is hunting, or 0 for nobody (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_kill_monster(uid)`

Kill a monster by UID (runs its normal death + drops; fires on_monster_died).

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_make_follower(leader, uid)`

Make a monster a real follower of a player, the way the Scroll of Summon does: it fights on the player's side, stops hunting them, shows on the ally panel and follows their orders. leader is a player index (0 to 3), or the uid of a player's entity. Refused (false, with a line in sam_log.txt) when the monster is a boss (a mod monster flagged as a boss counts), a shopkeeper or other trader, a mimic, a hologram, a bat, a tinkering construct (a mod monster flagged as one counts), an Inner Demon or a summoned ally (the same creatures the Dominate spell refuses); when it already has a living leader (it is never taken from one, not even from the same player); or when the player already leads as many followers as their Leadership allows: 4 below Leadership 60, 6 from 60, 8 from 80, the same cap as recruiting by hand (tinkering bots do not count). A monster that is dying, or a uid that names no entity, is refused without a log line. The Scroll of Summon ignores that cap, this does not, so a spell that summons several should check the result and call sam_remove_entity on any monster that was refused, which is otherwise still a wild one. The call itself gives no Leadership experience and records no recruit in the Compendium (the Scroll of Summon does); after that it is an ordinary follower, so when it kills something its leader earns Leadership experience and the Compendium kill credit.

Spawn the monster with sam_spawn_monster, which returns its uid; sam_spawn_monsters returns only a count. A player index is 0 to 3, so a player's own uid below 4 cannot be told from one: pass the index.

| argument | type |
|---|---|
| `leader` | int |
| `uid` | uid |

**Returns:** true if the monster is now the player's follower (boolean); false if it was refused

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only. For a player on another machine the engine sends that machine its own recruit packet (the one the Scroll of Summon uses) and the follower's ally-panel stats; nothing new goes to a stock client.

### `sam_monster_attack(uid)`

Make a monster swing immediately, using whatever attack pose its current weapon calls for.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_can_wield(uid, item_type)`

Whether a creature's AI knows how to use a kind of item. Only five species have that behaviour at all: goblins, humans, goatmen, automatons and shadows. Everything else answers false, including custom races, even though sam_monster_equip will happily put the item in their hand. It runs on the host, because it reads the monster's stats.

| argument | type |
|---|---|
| `uid` | int (monster) |
| `item_type` | int |

**Returns:** true if that creature's AI will pick up and use the item (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_monster_charge(uid, [ticks])`

Send a monster into a straight-line charge for N ticks (50 = 1 second, default 50, max 500). Aims at its target if it has line of sight, otherwise charges along its current facing. A creature that is asleep or paralysed stays where it is.

Self-terminating: it stops when the timer ends OR the instant it hits anything, so you cannot wedge a monster in a wall. Drives a charge behaviour that shipped in the engine fully written but unreachable.

| argument | type |
|---|---|
| `uid` | uid |
| `ticks` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_defend(uid, ticks)`

Make a creature hold its shield up for that many ticks (50 to a second), in a fight or before one, with all a raised shield does for it. 0 lowers it. A new call replaces the time that is left. (new in 3.19.0)

It does not begin an attack while the shield is up, and a swing that already began finishes first. A quiver is not a shield. The shield comes down at once when it is taken away or breaks, and that ends the order: a new shield needs a new call. Barony draws the raised arm only for kinds that have one, humans among them.

| argument | type |
|---|---|
| `uid` | uid |
| `ticks` | int (0 to 500) |

**Returns:** true on success (boolean); false, with the reason in the log, when it holds no shield or the time is out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_equip(uid, slot, item, [beatitude], [status], [count])`

Put an item into a monster's equipment slot. Resolves a custom "ns:item" first and falls back to a vanilla item name. An unknown slot is refused and the valid list is logged. The last three arguments are the same three sam_grant_item takes, so a monster can be given a cursed, a broken or a stacked item.

| argument | type |
|---|---|
| `uid` | int |
| `slot` | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |
| `item` | string ("ns:item" from your mod, or a vanilla item name) |
| `beatitude` *(optional)* | int (default 0; negative is cursed, positive blessed) |
| `status` *(optional)* | int (0 BROKEN to 4 EXCELLENT, default 4) |
| `count` *(optional)* | int (default 1) |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_face(uid, tileX, tileY)`

Turn a monster to look at a tile. Aims at the tile centre. Pair it with sam_monster_charge to aim a charge.

| argument | type |
|---|---|
| `uid` | uid |
| `tileX` | int |
| `tileY` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_has_effect(uid, effect)`

The monster counterpart of sam_has_effect, for example to react when a monster you just hit is POISONED. Pass a monster UID (from a monster event or sam_get_nearby_entities).

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** whether the monster has the effect (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_monster_parry(uid)`

Make a creature parry with the weapon in its hand, as a player does with a rapier or a claymore: for 35 ticks (0.7 seconds) the weapon counts as armour in place of its shield, and a rapier strikes back at whoever hits it. (new in 3.19.0)

It works with any melee weapon, though Barony lets players parry only with a rapier or a claymore: check the weapon yourself if you want the same rule. False without a word in the log while the creature is swinging, casting or already parrying; with one when it holds no melee weapon or its kind has no weapon arm (a rat, a spider). A swing it begins afterwards takes over the arm, but the parry runs on. Pair it with world.on_monster_attack_start to answer a blow.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true if it parries now (boolean), false when it cannot

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_path_to(uid, tileX, tileY)`

Path a monster to a tile using the engine's real pathfinder, then put it in the hunt state so it walks there. Tile coordinates, matching sam_get_position. Returns false when the destination is unreachable.

Barony has no per-species AI (every creature runs one shared state machine) so this steers that machine rather than replacing a brain.

| argument | type |
|---|---|
| `uid` | uid |
| `tileX` | int |
| `tileY` | int |

**Returns:** true if a path was found (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_monster_unequip(uid, slot)`

Empty one of a monster's equipment slots. Pairs with sam_monster_equip for disarm effects and for swapping a creature's loadout mid-fight.

| argument | type |
|---|---|
| `uid` | int |
| `slot` | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_put_down_creature(uid)`

Let a carried creature go. It drops to the floor where it is held, or to the nearest free spot, and is itself again a moment later. (new in 3.20.0)

| argument | type |
|---|---|
| `uid` | uid (the carried creature) |

**Returns:** true if it was carried (boolean); false, with the reason in the log, when nobody carries it

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_remove_monster_effect(uid, effect)`

Clear a status effect from a monster by UID: the monster counterpart of sam_remove_effect.

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_monster_allegiance(uid, allegiance)`

Whose side one creature is on, whatever its kind: "peaceful" is a friend to every player and is fought by neither side (a townsperson), "recruitable" is the same and can be talked into following as a friendly human can, "hostile" is an enemy, and "default" gives it its own mind back. A creature that is already after a player it is now friends with lets go at once. The same setting a monster file's own force allegiance makes, for a creature that is already in the world. sam_is_enemy reads the result. (new in 3.17.0)

It is about creatures and players. Two creatures still judge each other by their kinds, so a peaceful goblin and a human townsperson can fight: use one kind for a town, or race allegiances.

| argument | type |
|---|---|
| `uid` | uid |
| `allegiance` | string, one of: `peaceful`, `recruitable`, `hostile`, `default` |

**Returns:** true on success (boolean); false, with the reason in the log, for a uid that is not a creature or another word

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_monster_data(uid, key, value)`

Store any primitive/table value in a monster's scratch store (JSON-marshaled). Returns true in Lua and JavaScript alike.

| argument | type |
|---|---|
| `uid` | uid |
| `key` | string |
| `value` | any |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_monster_name(uid, name)`

Rename a living monster. The name is what the player sees when targeting it and what appears in the obituary, so this is how a scripted boss or a named rare gets its title.

| argument | type |
|---|---|
| `uid` | int |
| `name` | string |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A follower's new name reaches its owner's ally panel and nametag, if the owner's game runs S.A.M.

### `sam_set_monster_nametag(uid, [opts])`

Give one creature a styled nametag: its own colour, font, glow, glint and range, shown to every player. The tag shows the creature's current name, so a rename (sam_set_monster_name) shows at once. It replaces Barony's own tag for that creature (one is made when it has none), so there is never a second name over it, and it keeps that tag's hide rules: a wall between hides it, and so does each player's "show player nametags" setting. Calling it again restyles the same tag. (new in 3.16.0)

A style is not kept in the save file: set it again after a load. A follower that changes floor with its leader keeps its style on its own (it has a new uid there; sam_party_list gives it); any other creature's style is dropped at a floor change. A style is dropped when its creature dies or is removed. The font is the size it says, 8 to 128: "#32" matches Barony's own tag; a bigger number draws a bigger tag.

| argument | type |
|---|---|
| `uid` | uid |
| `opts` *(optional)* | table, one of: `color: int (0xRRGGBBAA; default the vanilla colour)`, `font: string (a font path inside your mod, the form sam_ui_font takes, e.g. "fonts/myfont.ttf#32#2"; default Barony's own)`, `glow: boolean (a soft pulse and a few sparkle motes; default false)`, `glow_size: number (the sparkle motes' size, times the default; 0.5 to 4, default 1)`, `glow_image: string (a picture inside your mod drawn as each sparkle mote, up to 64 x 64, e.g. "images/spark.png"; default a + in the tag's font)`, `glint: int (0xRRGGBBAA, e.g. 0xFFD700FF for gold; new in 3.19.0; a band of light in this colour crosses the letters every 3 seconds; default none)`, `range: number (tiles from the viewing player; 1 to 64, default 8)`, `height: number (how far above Barony's own height the tag sits, in world units, 16 to a tile; negative is lower; past -6 or 6 counts as that; default 0)`, `everyone: boolean (every player sees it; false: only its leader's machine; default true)` |

**Returns:** true when the style is set (boolean); false, with the reason in the log, for a uid that is not a living monster, a range outside 1..64, a value of the wrong kind, or a font that does not load on the host or whose size is outside 8..128

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the styled tag; a stock game keeps Barony's own tag on its own followers.

### `sam_set_monster_sneaking(uid, on)`

Make a creature sneak, or stop: other creatures notice it as late as they notice a sneaking player, at about half the distance. (new in 3.19.0)

It changes only how well others see it, not how fast it walks or how it looks. As for a player, a raised shield ends the benefit while it is up. Gone when the creature dies or the floor changes, and not saved: set it again after either.

| argument | type |
|---|---|
| `uid` | uid |
| `on` | boolean |

**Returns:** true on success (boolean), false for a uid that is not a living monster

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_monster_stat(uid, stat, value)`

Set a monster's stat by UID (bounded). MAXHP is capped at 32767, the enemy HP bar's wire size.

| argument | type |
|---|---|
| `uid` | uid |
| `stat` | string, one of: `STR`, `DEX`, `SPEED`, `CON`, `INT`, `PER`, `CHR`, `HP`, `MAXHP`, `MP`, `MAXMP`, `LEVEL`, `LVL` |
| `value` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A remote player's follower shows its new MAX HP and level on its owner's ally panel.

### `sam_set_monster_tactics(uid, [tactics])`

(new in 3.16.0) Tell one creature how to fight, a follower or an enemy. With keep_distance it steps back from a target closer than that, facing it, at Barony's own backing-up speed, round an obstacle when it can; with no way out it stands and fights. It never steps back farther than it can see its target in the dark. With approach_to it walks closer to a target farther than that, and stays put in between; without it, it walks closer when its weapon does not reach (10 tiles for one that holds no ranged weapon). With retreat_below it backs away while its health is under that part of the maximum, also when it follows a player, which Barony otherwise never allows. With attacks = false it walks and turns as always but never strikes, shoots or casts by itself, so your script can give it moves of its own (sam_show_attack for the swing, sam_world_image for the warning on the floor, sam_deal_damage for the blow); sam_monster_attack still makes it strike (new in 3.20.0). Each call replaces what was set, and nil (or an empty table) puts the creature back to normal.

It only changes how the creature moves in a fight. It still attacks with what it holds when a target is in reach, so give a melee creature a reason to stand back: a ranged weapon, or spells your mod casts for it. Barony's own rules win: a rooted, frightened or knocked back creature ignores its tactics, and so does a follower told to wait (and not ordered to attack since). Gone when the creature dies or the floor changes, and not saved: set it again after either.

| argument | type |
|---|---|
| `uid` | uid |
| `tactics` *(optional)* | table, or nil/null for none, one of: `keep_distance: number (0 to 20 tiles)`, `approach_to: number (0 to 20 tiles, not below keep_distance)`, `retreat_below: number (0 to 1, a part of its health)`, `attacks: boolean (false: it never strikes by itself; new in 3.20.0)` |

**Returns:** true when the tactics are set or cleared (boolean); false, with the reason in the log, for a uid that is not a living monster, an unknown key or a value out of range (nothing changes then)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The host's, like all monster AI. Every player sees the creature move as usual, with or without S.A.M.

### `sam_set_monster_target(uid, player)`

Make a monster acquire a player as its attack target.

| argument | type |
|---|---|
| `uid` | uid |
| `player` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_monster_target_uid(uid, target_uid, [was_hit], [attack_now])`

Point a monster at ANY entity, not just a player: another monster, a companion, anything with a body. With attack_now (new in 3.16.0) it starts fighting that target at once, the way an attack order to a follower does; without it the monster goes looking first and may settle on someone nearer.

sam_set_monster_target takes a player INDEX and can only ever aim at a player, so monster-versus-monster aggro was unreachable even though the engine method itself accepts any entity.

| argument | type |
|---|---|
| `uid` | uid |
| `target_uid` | uid |
| `was_hit` *(optional)* | boolean |
| `attack_now` *(optional)* | boolean (new in 3.16.0) |

**Returns:** true if the call ran (boolean); a monster may still refuse, so read it back with sam_get_monster_target_uid when it matters

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_show_attack(uid, [move])`

Play the attack move and nothing else: the arm swings with what it holds, and nobody is hit, no arrow flies and no weapon wears down. For attacks your script works out itself: block the Attack key with sam_block_input, show the swing with this, and hurt who stands in front with sam_deal_damage. A creature shows its own wind-up first. (new in 3.20.0)

A player sees their own body move only from outside: with sam_set_camera_flat or a third-person camera.

| argument | type |
|---|---|
| `uid` | uid (a creature or a player) |
| `move` *(optional)* | string (for a player: "chop", "swing" or "stab"), one of: `chop`, `swing`, `stab` |

**Returns:** true if the move began (boolean); false, with the reason in the log, for something that is not a living creature or player

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_show_speech_bubble(player, uid, text)`

A creature says a line in Barony's own speech bubble, the one a follower answers an order with. Only that player sees it, and the line goes in their message log too (in splitscreen, only the first player's: Barony's own rule). It types itself out, follows the creature, fades out beyond 8 tiles and stays 3 seconds, plus 2 for each extra line of text. (new in 3.16.0)

A creature has one bubble at a time: a new line replaces the one that is up, and so does Barony's own answer to an order. Text past 255 bytes is cut. A percent sign is safe, but Barony draws it doubled in the bubble.

| argument | type |
|---|---|
| `player` | int (0-3, who sees it) |
| `uid` | uid |
| `text` | string |

**Returns:** true when the bubble is up, or was sent to that player's machine (boolean); false, with the reason in the log, for a player who is not here, a uid that is not a monster, or an empty text

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A joining player sees it with a stock game too: it is Barony's own message.

### `sam_spawn_monsters(near_uid, monster_type, count)`

Spawn `count` (1-8) monsters of a type near an anchor entity's UID. They are ordinary wild monsters, hostile to the players, and you get a count back, not their uids. For allies, spawn each with sam_spawn_monster and hand it to sam_make_follower.

| argument | type |
|---|---|
| `near_uid` | uid |
| `monster_type` | string |
| `count` | int |

**Returns:** the number actually spawned (number)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_throw_creature(uid, yaw, speed, [up])`

Throw a creature. It need not be carried: a catapult or an explosion can throw one from the floor. It flies straight until a wall, a creature or something solid stops it or it comes down, and world.on_creature_landed says which. (new in 3.20.0)

The throw itself hurts nobody: deal the damage in world.on_creature_landed. It flies over water, lava and holes, and comes to stand on the nearest floor. It never hits the one who threw it. Under a ceiling it cannot go high, so it comes down sooner: thrown at 8 tiles a second it lands about three tiles away in a corridor and about six under an open sky.

| argument | type |
|---|---|
| `uid` | uid |
| `yaw` | number (radians, as sam_get_facing gives it) |
| `speed` | number (tiles a second, 0 to 30) |
| `up` *(optional)* | number (tiles a second upwards, 0 to 30, default 3) |

**Returns:** true once it flies (boolean); false, with the reason in the log, for a uid that is no living creature, a player, or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the flight; in a stock game the creature slides along the floor.


## Multiplayer

### `sam_is_host()`

Whether this machine is the host. Functions of kind host warn once on a client; check this first to skip a whole block of host work.

Scripts load before multiplayer starts, so while mods load this answers true on every machine. Call it inside events, and never cache the answer at load.

**Returns:** true on the host or in singleplayer (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_local_player()`

The player index THIS machine controls.

Not always 0. On a multiplayer client it is that client's own index, which is the assumption most singleplayer-tested mods quietly bake in. While mods load it answers 0 on every machine (scripts load before multiplayer starts), so call it inside events and never cache it at load.

**Returns:** player index (int)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_player_count()`

How many players are actually connected right now.

**Returns:** connected players (int)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Correct on every machine after a player times out or is kicked with /kick (while a mod is loaded).


## Networking

### `sam_send_packet(target, tag, payload)`

Send a mod-defined message to another machine. Barony's packet ids are a fixed table, so before this a co-op mod had no way to tell the other side anything at all. On a client the target is ignored and the packet always goes to the host. The other side receives an "on_packet" event with .from, .tag and .payload. The tag is 1 to 32 characters and the payload at most 400 bytes: one datagram, so split bulk data into several packets.

| argument | type |
|---|---|
| `target` | int (player 0..3, or -1 for every client) |
| `tag` | string |
| `payload` | string |

**Returns:** true if sent (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Works only once the game has started: in the lobby it is refused with a warning, and in singleplayer it returns false. A packet that gets lost on a bad connection is sent again, and they arrive in the order they were sent (new in 3.18.0; up to 3.17.0 a packet could get lost there, or two change places). A payload may contain zero bytes: Lua handlers receive the exact bytes, JavaScript handlers receive text (invalid UTF-8 is replaced), so send text or JSON from mods meant for both runtimes. The host ignores a packet that claims to come from slot 0 or from an empty slot. This is how a client's own script (in on_packet) tells the host something.


## Panels

### `sam_is_window_open(window, [player])`

Whether a player has one of the game's own windows open. (new in 3.18.0)

| argument | type |
|---|---|
| `window` | string (a name sam_ui_attach takes) |
| `player` *(optional)* | int (left out: the player the current event is about, else this machine's own) |

**Returns:** true while that player has it open (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Left out, `player` is the player the current event is about, else this machine's own. On the host a joiner's answer is what their game last said, so it lags by the network delay; the ones that never close (hotbar, health, mana, xp, minimap, screen) read false for a joiner. A joiner's own code can only ask about that joiner.

### `sam_open_window([window], [player])`

Open one of the game's own windows for a player, or close them all. A window that is already open stays open. (new in 3.18.0)

The game opens it on its next frame, so sam_is_window_open still says no right after this call. ui.on_window_open tells you when.

| argument | type |
|---|---|
| `window` *(optional)* | string (nil or null closes everything), one of: `inventory`, `spells`, `sheet`, `skills`, `map`, `log` |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false, with a warning in the log, for a window only the game can open or a player who is not in the game

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_attach(panel, [window], [corner], [x], [y], [player])`

Put your panel inside one of the game's own windows. It shows while that window is open, moves with it, and its buttons take clicks and items there. The panel's corner lies on the same corner of the window, moved by x and y. It has no background or border unless you give it one with sam_ui_panel_style. (new in 3.18.0)

Its buttons answer the mouse only; a player with a controller cannot reach them, so offer the same thing in the item menu (sam_set_item_action). A button beside the inventory's sort button: attach a 26 by 26 panel to "character", "bottomleft", 0, -16.

| argument | type |
|---|---|
| `panel` | string (a panel you opened with sam_ui_open) |
| `window` *(optional)* | string (nil or null: a panel of its own again), one of: `inventory`, `character (the preview with your worn items)`, `backpack`, `spells`, `chest`, `shop`, `tinker`, `alchemy`, `feather`, `scroll`, `mail`, `assist`, `sheet`, `skills`, `book`, `sign`, `map`, `log`, `hotbar`, `health`, `mana`, `xp`, `minimap`, `screen` |
| `corner` *(optional)* | string (default "topleft"), one of: `topleft`, `top`, `topright`, `left`, `center`, `right`, `bottomleft`, `bottom`, `bottomright` |
| `x` *(optional)* | int (default 0) |
| `y` *(optional)* | int (default 0) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false, with a warning in the log, when it is refused

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_button(panel, id, x, y, w, h, text, [player])`

Put a clickable button in a panel. Clicking it fires a "ui.on_click" event whose .panel and .widget match what you passed here, so one handler can serve every button by switching on .widget. The panel must have been opened with modal = true, or belong to a window that is open (sam_ui_attach), or the player will have no cursor to click with. sam_ui_button_style gives it pictures of its own.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `text` | string |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_button_style(panel, id, [options], [player])`

Make a button look like one of the game's own: your picture for normal, under the mouse and pressed, a greyed-out look, and words that explain it. (new in 3.18.0)

Each call replaces the whole style, so name every option you want to keep. The picture is stretched to the button's size: make the button as big as the picture.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (the id of a sam_ui_button) |
| `options` *(optional)* | table (nil or null: a plain button again), one of: `image: string (the button's picture: one of your mod's, or "game:images/..." for one of the game's)`, `hover: string (its picture under the mouse)`, `pressed: string (its picture while held down)`, `color: colour (0xRRGGBBAA, over the picture, or the button's own colour without one)`, `text_color: colour`, `disabled: boolean (greyed out: it takes no clicks and no items)`, `tip: string (words beside the button while the mouse is over it, greyed out or not)` |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false, with a warning in the log, when it is refused

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_clear(panel, [player])`

Remove every widget from a panel but leave the panel itself open. This is how you rebuild a changing screen (clear, then re-declare the rows) without the window flickering shut and open again.

| argument | type |
|---|---|
| `panel` | string |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if the panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_close([panel], [player])`

Close one panel, or every panel your mod has open if you pass nothing (sam_ui_close(nil, p) closes all of them on one player's screen). Closing the last modal panel restores the player's camera control. Always close your panels on player.on_death and game.on_game_start so a leftover window cannot follow the player into the next run.

| argument | type |
|---|---|
| `panel` *(optional)* | string (optional: omit to close ALL of your mod's panels) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel was not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_font(panel, id, font, [player])`

Change the font of one widget, or of an entire panel by passing an empty id -- which is the only way to restyle a panel's text in one call rather than widget by widget. Panels default to a small 16px face because the game's standard 32px font makes any list look enormous. The number after the first # is the pixel size: raise it for a heading, and raise the row height to match if it is a list.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (a widget's id, or "" to set the whole panel's font) |
| `font` | string (a font path, e.g. "fonts/pixel_maz_multiline.ttf#16#2") |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel or widget does not exist (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_image(panel, id, x, y, w, h, image, [color], [player])`

Put one of your mod's pictures in a panel, scaled to w by h. Resolves the same way sam_show_image does; "game:" and a path draws one of Barony's own pictures ("game:images/ui/HUD/..."), read where it is so your mod never ships a copy ("game:" is new in 3.16.0). The colour argument tints the picture and its alpha fades it, so the same file can be reused greyed-out for a locked entry.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `image` | string ("ns:id", a bare name, or a path inside your mod) |
| `color` *(optional)* | colour (optional, default white = untinted) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if the picture could not be resolved (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_input(panel, id, x, y, w, h, [text], [player])`

Put an editable text box in a panel: a search field, a name entry, a price offer. Read what the player typed with sam_ui_input_text. Place the box clear of any label: a label wide enough to overlap the box will sit on top of it.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `text` *(optional)* | string (optional starting contents) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_input_text(panel, id, [player])`

Read what the player has typed into one of your text boxes. Poll it from a button handler, or when a ui.on_submit arrives. Pressing Enter in the box also fires "ui.on_submit" with the text in .value.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (the input's id) |
| `player` *(optional)* | int (whose panel; left out: the player the current event is about, else this machine's own) |

**Returns:** the current contents (string), or "" if there is no such input

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Left out, `player` is the player the current event is about, else this machine's own. On the host, a player on another machine is answered from what their game last reported (typing is reported a few times a second), so right after sam_ui_input it can still hold the old text for a moment.

### `sam_ui_is_open(panel, [player])`

Ask whether one of your panels is on screen. Useful to make a key or an item toggle a window instead of re-opening it, and to skip expensive refresh work while it is closed.

| argument | type |
|---|---|
| `panel` | string |
| `player` *(optional)* | int (whose panel; left out: the player the current event is about, else this machine's own) |

**Returns:** true if that panel is currently open (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Left out, `player` is the player the current event is about, else this machine's own. On the host, a player on another machine is answered from what their game last reported, so right after sam_ui_open it can still say closed for a moment.

### `sam_ui_item_button(panel, id, x, y, w, h, item, [player])`

Put a button in a panel that shows an item with Barony's own icon (right for unidentified items and appearances), and its stack count bottom-right when more than 1. Clicks fire "ui.on_click" and "ui.on_right_click" exactly as sam_ui_button's do. A uid is looked up when you call: any player's backpack or worn items and any monster's pockets or worn slots. A uid that names nothing, or a row with no type, draws an empty slot that is still clickable. The button does not follow the item: call it again when the item changes. Re-declaring the same id keeps its style. A row's beatitude, status and identified are carried, but the button draws only the icon and the count: no identified label, no curse colouring. In a modal panel, Barony's own item box appears beside the button while the mouse is over it, with the numbers of the player who looks, as in their own inventory; an unidentified item stays unidentified. A player with a controller gets the box for the button that has the focus (new in 3.18.0). (new in 3.16.0)

| argument | type |
|---|---|
| `panel` | string |
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `item` | int or table (an item uid, or a row from sam_get_inventory / sam_monster_get_inventory: type, appearance, identified, beatitude, status, count; nil: an empty slot) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_item_button_style(panel, id, [outline], [corner_image], [player])`

Mark an item button: an outline around it (selected, say) and a small picture in its corner (a lock, say). While a corner picture is set the count moves to the bottom-left. nil clears either one. (new in 3.16.0)

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (an item button's id) |
| `outline` *(optional)* | colour (0xRRGGBBAA; nil: no outline) |
| `corner_image` *(optional)* | string (one of your mod's pictures, resolved like sam_ui_image, drawn in the bottom-right corner; nil: none) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open, the id is not an item button, or the picture could not be resolved (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_label(panel, id, x, y, w, text, [color], [player])`

Put a line of text in a panel. x/y are measured from the panel's top-left corner, not the screen. Give w enough room for the text or it will be cut off: sam_ui_text_size measures a string before you place it. Re-declaring the same id replaces the text, which is how you update a running total.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (your id for this widget) |
| `x` | int (relative to the panel) |
| `y` | int |
| `w` | int |
| `text` | string |
| `color` *(optional)* | colour (optional, default warm parchment) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_list(panel, id, x, y, w, h, [player])`

Create an empty scrolling list in a panel. Fill it with sam_ui_list_add. This is the widget for a shop's stock, a bestiary, a recipe index or a quest log: anything with more entries than fit on screen.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_list_add(panel, id, row_id, text, [color], [player])`

Append one row to a list. Clicking a row fires "ui.on_select" with .panel, .widget set to the list and .value set to the row_id you chose here, so make row_id something you can act on, like an item id, rather than a display string.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (the list's id) |
| `row_id` | string (your id for this row) |
| `text` | string |
| `color` *(optional)* | colour (optional) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel or list does not exist (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_list_clear(panel, id, [player])`

Empty one list without touching the rest of the panel. Use this before re-filling a list from a search box or a filter, so the old results do not pile up under the new ones.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (the list's id) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel or list does not exist (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_list_row_height(panel, id, pixels, [player])`

Set how tall each row of a list is. Raise it if you switched that list to a larger font, or rows will overlap.

| argument | type |
|---|---|
| `panel` | string |
| `id` | string (the list's id) |
| `pixels` | int |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel or list does not exist (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_open(panel, x, y, w, h, [title], [modal], [player])`

Open one of your mod's panels at a position and size given in VIRTUAL screen units (1280x720 at the default UI scale, not your monitor's pixels). modal = true frees the mouse cursor so the player can click your widgets, and hands camera control back when the panel closes: use it for anything with buttons. A controller works in it too (new in 3.18.0): the first button has the focus, the D-pad or the left stick moves it to the next button, item button or list row that way, A presses and B is ui.on_cancel. It does not reach text boxes. A non-modal panel is display-only and leaves the player in normal look-around mode. Opening a panel id that is already open re-positions it instead of opening a second one.

| argument | type |
|---|---|
| `panel` | string (your id for this panel) |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `title` *(optional)* | string (optional, "" for none) |
| `modal` *(optional)* | boolean (optional, default false) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true if the panel opened (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message. A modal panel shown to a client frees that client's mouse, and typing into its text box does not move that player. Clicks fire ui.on_click, ui.on_select and ui.on_submit on the host, with .player set to who clicked.

### `sam_ui_panel_style(panel, background, border, [border_width], [player])`

Recolour a panel's background and border. Nothing about a panel's look is fixed by the framework: set the background fully transparent for a bare overlay, or opaque for a solid window. Colours accept the same forms as the HUD calls.

| argument | type |
|---|---|
| `panel` | string |
| `background` | colour (0 = leave unchanged) |
| `border` | colour (0 = leave unchanged) |
| `border_width` *(optional)* | int (optional, omit to leave unchanged) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true, or false if that panel is not open (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_ui_text_size(text, [font])`

Measure a string before you place it. This is how you lay a panel out properly instead of guessing: size a label to its own text so it cannot overlap the widget beside it, right-align a column of numbers, or centre a heading in a panel of known width.

| argument | type |
|---|---|
| `text` | string |
| `font` *(optional)* | string (optional; defaults to the standard panel face, NOT whatever font you set on a particular panel: this call takes no panel) |

**Returns:** width, height in pixels (two ints), or nil/undefined if the font could not be loaded

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.


## Party

### `sam_get_follower_leader(uid)`

Whose follower a creature is. Works for any ally the player's side owns, not only party members: a recruited monster, a party member, a summon that follows. A wild monster, a player and a uid that is nothing all answer nil/undefined.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the player index (0-3) the creature follows (number), or nil/undefined for a creature that follows nobody

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Host only, like the monsters themselves.

### `sam_give_item_to_ally(player, uid, item_uid, [count])`

Hands an item from a player's backpack to an ally that follows them. count is how many (leave it out, or 0, for the whole stack; more than the stack, or below 0, is bad_count). The whole stack moves as the same item, with the same uid; a part makes a new item for the part and the player keeps the rest under the old uid. Nothing moves until the next game tick, so the call is safe from inside any event handler.

For a player on another machine the host asks that machine to take the item off itself and makes the ally's copy when it answers, so the done event can come a few ticks later (its new_item_uid is the new pocket item); a player whose game does not run S.A.M. answers stock_peer. Their game takes the item off at once as it answers, and an answer that names another item than the one asked for (only a broken or altered game sends one) makes nothing, on either side. If the connection is repaired, their game does not answer in 5 seconds (no_answer: an older S.A.M does not know the question, and a game still loading a floor can be that late) or the player leaves while the question is out, the transfer fails (link_reset, no_answer, player_gone) and the item MAY already have left the player: see the log; an answer that still comes puts it back in their hands. The ally's pockets count as full at Barony's own limit (9 items, 5 for an automaton).

| argument | type |
|---|---|
| `player` | int (0-3) |
| `uid` | uid (the ally) |
| `item_uid` | uid (an item in the player's backpack, from sam_get_inventory) |
| `count` *(optional)* | int |

**Returns:** a table { ok, reason, text, ticket }. ok means ACCEPTED, not done: the outcome arrives as item.on_ally_transfer_done or item.on_ally_transfer_failed with the same ticket. Refused at the call: no_ally, not_owner, unknown_item, equipped, cursed, busy, pockets_full, bad_count, stock_peer.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_can_equip(uid, item, slot)`

Asks whether an ally may wear an item in a slot, and changes nothing. The checks run in the order the reasons are listed: the creature must be a monster that follows a player, the slot must exist, the item must exist, it must belong in that slot, the ally's body must allow it (a kobold wears no helmet, an insectoid no gloves), the item in the slot must not be cursed, and last item.on_before_monster_equip gives mods the final say. An item given as a number is read as the uid of an item in the ally's pockets or in a player's backpack when there is one, and as an item type otherwise.

Barony ships no class rules for allies. A mod that wants one (only warriors wear plate) cancels item.on_before_monster_equip.

| argument | type |
|---|---|
| `uid` | uid |
| `item` | uid or item (an item uid, an item type, a vanilla name or "namespace:item") |
| `slot` | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |

**Returns:** a table { ok, reason, text }: ok is true when the ally may wear it; otherwise reason is one of no_monster, no_ally, bad_slot, unknown_item, wrong_slot, race, cursed_in_slot, mod_veto, and text is a sentence you can show a player. Both are empty when ok is true.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_equip_item(uid, slot, item_uid)`

Puts an item from an ally's pockets on it. It runs the checks sam_monster_can_equip runs, then moves the SAME item (its uid stays) into the slot; what was worn there goes back to the pockets, never to the floor. Nothing is lost on a refusal.

| argument | type |
|---|---|
| `uid` | uid |
| `slot` | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |
| `item_uid` | uid (an item in the ally's pockets) |

**Returns:** a table { ok, reason, text }: ok is true when the item is now worn; otherwise reason is one of no_monster, no_ally, bad_slot, not_in_pockets, wrong_slot, race, cursed_in_slot, mod_veto, and text is a sentence you can show a player.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_get_inventory(uid)`

What a monster carries in its pockets and what it wears, with the uid of each item. An item a slot points to is listed under worn only, and its equipped is true. Unlike sam_get_container_items it tells worn gear from pocket gear, and the uids work with the other ally item functions.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** a table { pockets, worn }, or nil/undefined for a creature that is not a monster. pockets is an array of items; worn is a table keyed by slot (helmet, breastplate, gloves, shoes, shield, weapon, cloak, amulet, ring, mask) holding only the slots that are filled. An item is { uid, type, name, count, beatitude, status, identified, equipped, appearance }: the same fields sam_get_inventory gives (appearance included). A worn item also has locked (see sam_monster_lock_slot). (new in 3.16.0) What goes in the weapon slot also has attack, what goes in another slot ac: the numbers Barony's own AI compares, blessing and condition included. A pocket item also has keep (see sam_monster_keep_item).

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_keep_item(uid, item_uid, keep)`

Marks an item in an ally's pockets as only carried, or takes the mark off. Barony's own creatures leave a kept item alone: an automaton does not melt it, a goatman does not throw it, and nobody takes it in hand or casts from it. The pocket rows of sam_monster_get_inventory say keep, so a mod can leave it alone too. The mark is the item's: it stays across floor changes and is saved with the game, a whole stack keeps it when it goes to another ally, and putting the item on or taking it back clears it. (new in 3.16.0)

Your own calls still work on a kept item: sam_monster_equip_item, sam_monster_use_item and the rest do not look at the mark. An ally that dies drops kept items like the others.

| argument | type |
|---|---|
| `uid` | uid |
| `item_uid` | uid (an item in the ally's pockets) |
| `keep` | boolean |

**Returns:** a table { ok, reason, text }: ok is true when the item is now marked or unmarked as asked; otherwise reason is one of no_monster, no_ally, not_in_pockets. nil/undefined when keep is left out.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_lock_slot(uid, slot, locked)`

Locks or unlocks an ally's slot. Barony's ally AI picks up gear it rates higher and throws what it wore on the floor; it does not do that with what a locked slot holds, the same rule it applies to cursed gear and to an item a player handed over by hand (a player's own pickup order through Barony's follower menu still overrides it, and creatures that change weapons in a fight, such as goatmen and insectoids, still do). The lock belongs to the slot: it stays across floor changes (run in game) and is meant to survive a save and load (read in the code, not yet run in game), an item put on with sam_monster_equip_item into a locked slot is kept too, and an item that leaves the slot comes out unlocked. Emptying the slot drops the lock, and an empty slot cannot be locked. The worn rows of sam_monster_get_inventory say locked for a locked slot. (new in 3.16.0)

The lock is kept in the ally's attributes under the key samlk; that key is reserved.

| argument | type |
|---|---|
| `uid` | uid |
| `slot` | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |
| `locked` | boolean |

**Returns:** a table { ok, reason, text }: ok is true when the slot is now locked or unlocked as asked; otherwise reason is one of no_monster, no_ally, bad_slot, empty_slot. nil/undefined when locked is left out.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_throw_item(uid, item_uid, [at])`

A monster throws one tinkering gadget from its pockets: a bomb, a decoy, a bot, or a mod item with the trait tinker_throwable. With at it throws just hard enough to land there; without, straight ahead. What an ally throws belongs to the player it follows, as if they had thrown it: a bot joins that player and counts against the number of bots they can control (those that have landed). A bomb stays the monster's own, so its friends do not set it off. (new in 3.19.0)

It reaches no further than a player's throw: about 2 tiles, and a little more for a bomb; further is too_far. A wall or a creature in the way stops it short. A refusal uses nothing up. The gadget lands about half a second later, and Barony then places it as it does a player's: on water or lava it stays an item (a gyrobot does not), and world.on_item_deployed fires for everything but a bomb. A worn item is not_in_pockets. Any monster can throw a bomb or a decoy, but a bot needs a player to follow. The arm does not move.

| argument | type |
|---|---|
| `uid` | uid |
| `item_uid` | uid (an item in the monster's pockets) |
| `at` *(optional)* | table, one of: `uid: the creature or thing to throw at`, `x, y: the tile to throw at, instead of uid` |

**Returns:** a table { ok, reason, text }: ok is true when it was thrown; otherwise reason is one of no_monster, not_in_pockets, unsupported, broken, bad_target, too_far, and for a bot no_leader, bot_limit. text is a sentence for the log.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_unequip_to_inventory(uid, slot)`

Takes what an ally wears in a slot back into its pockets (the same item, the same uid). A cursed item will not come off, and a full set of pockets keeps it on. Barony counts an ally's pockets as full at 9 items (5 for an automaton), the numbers its own pick-up code uses, and refuses one more once the list holds one beyond that.

item.on_before_monster_equip does not fire here: taking something off is not wearing it.

| argument | type |
|---|---|
| `uid` | uid |
| `slot` | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |

**Returns:** a table { ok, reason, text }: ok is true when the item is now in the pockets; otherwise reason is one of no_monster, no_ally, bad_slot, empty_slot, cursed, pockets_full.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_monster_use_item(uid, item_uid, [slot])`

A monster drinks one potion from its pockets, any monster, ally or not. The engine's own potion code runs with the monster as the drinker, so the effect and the sound are the ones a player gets; one is used up and the rest of the stack stays. Bad potions work too: what to drink is the mod's choice. It also reads four scrolls on what it wears in slot, with the result a player gets: SCROLL_REPAIR, SCROLL_REMOVECURSE, SCROLL_ENCHANTARMOR and SCROLL_ENCHANTWEAPON (the last also on knuckles and spiked gauntlets). (new in 3.16.0)

Anything else is unsupported, and so are polymorph, an empty bottle and the storm potions. Worn items are not_in_pockets. refused means the game would not let it drink (it is vomiting, or a strangulation amulet chokes it), and nothing was used up. A scroll needs slot and says wrong_target when it would do nothing for that item; a cursed one is never read; whether the worn item is identified does not matter, because creatures identify nothing. A refusal uses nothing up. There is no message: no player drank or read. The item uid is gone once the last one is drunk.

| argument | type |
|---|---|
| `uid` | uid |
| `item_uid` | uid (an item in the monster's pockets) |
| `slot` *(optional)* | string, one of: `helmet`, `breastplate`, `gloves`, `shoes`, `shield`, `weapon`, `cloak`, `amulet`, `ring`, `mask` |

**Returns:** a table { ok, reason, text }: ok is true when it drank or read; otherwise reason is one of no_monster, not_in_pockets, unsupported, refused, and for a scroll bad_slot, empty_slot, cursed_scroll, wrong_target. text is a sentence for the log.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_move_ally_item(uid, to_uid, item_uid, [count])`

Moves an item from one ally's pockets to another's. Both must follow the same player. It is done when the call returns, with no ticket and no event. A whole stack is the same item: it keeps its uid and its keep mark. A part of a stack becomes a new item without the mark. (new in 3.16.0)

Only pocket items: take worn gear off first with sam_monster_unequip_to_inventory. busy means a give or take between a player and an ally is still out on that item.

| argument | type |
|---|---|
| `uid` | uid (the ally that has it) |
| `to_uid` | uid (the ally that gets it) |
| `item_uid` | uid (an item in the first one's pockets) |
| `count` *(optional)* | int (default 0: the whole stack) |

**Returns:** a table { ok, reason, text, item_uid }: ok is true when the item is now in the other ally's pockets, and item_uid is the uid it has there; otherwise reason is one of no_ally, same_ally, not_owner, equipped, not_in_pockets, busy, bad_count, pockets_full, and nothing changed.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.

### `sam_party_choice_allowed(race, class)`

The character screen's own rule for this machine: DLC ownership, and the race unlocks that gate some classes. A S.A.M custom class carries no gate of its own, so it is always allowed; a S.A.M custom race carries none either, but the vanilla class it is paired with still does, as on the character screen.

| argument | type |
|---|---|
| `race` | string |
| `class` | string |

**Returns:** true when the character screen would allow this race with this class here (boolean); false when it would not, or for a race or class this game does not have

**Multiplayer:** `local`. Answers for the machine running the script. Per machine, like the character screen: it reads this machine's own DLC, so the host's answer is about the host.

### `sam_party_choices()`

The classes and races this game can give a party member, vanilla first and then every S.A.M custom class and race that is loaded, with the id sam_party_spawn takes, the name to show, and the engine's number. Fetch it once (a lobby is a good time) rather than every frame.

**Returns:** a table { classes = { { id, name, number }, ... }, races = { { id, name, number }, ... }, appearances = 18 }

**Multiplayer:** `local`. Answers for the machine running the script. Per machine: a class from a DLC this machine does not own is still listed; ask sam_party_choice_allowed.

### `sam_party_fallen()`

The party members who died with respawn on and will rejoin beside their leaders when the party reaches the next floor. One that has nowhere to stand there waits another floor.

(new in 3.16.0) Kept in a save: the game saves at the start of a floor, after the waiting members have rejoined, and one that had nowhere to stand is saved with its leader's followers. A reload brings it back beside its leader, or, if there is no room there or its leader is not in the loaded game, it waits for the next floor. Living members are saved as followers, as usual.

**Returns:** array of { name, class, race, tag, mod, leader } tables, one per party member waiting to come back on the next floor (array)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript).

### `sam_party_get_info(uid)`

Everything about one party member: class and race as the ids sam_party_spawn takes (and their numbers), the player it follows (still that player while they are down; -1 only for a member that has lost its leader entirely), the tag you gave it, the mod that made it, and its options. order is what its player last told it: follow, wait or move. ordered_target is the creature its player told it to attack, while that is still its target, else 0.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** a table { uid, name, class, class_id, race, race_id, sex, appearance, leader, tag, mod, level, hp, max_hp, wait_at_exit, respawn, grow_like_class, carry_on, move_to_exit (new in 3.16.0), order (new in 3.16.0), ordered_target (new in 3.16.0) }, or nil/undefined for a creature that is not a party member

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_party_is_member(uid)`

Whether a creature is a party member. Cheap: one integer test on its stats.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true for a living party member on this floor, false otherwise (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_party_list()`

Every living party member on the current floor, whichever mod made it. Filter on mod or tag for your own.

**Returns:** array of sam_party_get_info tables, one per living party member on this floor (array)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript).

### `sam_party_random_name([sex])`

A name from the game's own player-name lists, the ones the character screen's random button draws from.

| argument | type |
|---|---|
| `sex` *(optional)* | string (optional: "male" or "female"; either when left out) |

**Returns:** a random player name (string)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_party_set_difficulty_count(count)`

How many party members the next run counts as players when it builds floors: monster numbers, the hunger rate and the Devil's shadows follow it, exactly as they follow connected players. Set it in the lobby (the host reads it when the run starts, and again for a restart in place); it goes back to 0 every time a lobby opens. The connected players plus the count are capped at 4.

Every machine builds each floor itself, so a count only one machine knows would put players in different dungeons. The host therefore uses it only when every connected player's game says hello to S.A.M's lobby; with a player on a stock game the run is balanced for the connected players alone, and the host's log says so.

| argument | type |
|---|---|
| `count` | int (0-3) |

**Returns:** true when the count is set (boolean); false outside 0 to 3, or on a client (the host decides)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The host decides at the start of the run and the number travels with the game's own start packet, so every S.A.M machine builds the same floors.

### `sam_party_set_options(uid, options)`

Change a party member's options after it exists. Only the keys you give change. Turning respawn off makes its next death final; turning wait_at_exit off lets the party leave without it; turning carry_on on or off changes whether the run can go on while it stands.

| argument | type |
|---|---|
| `uid` | uid |
| `options` | table, one of: `wait_at_exit: boolean`, `respawn: boolean`, `grow_like_class: boolean`, `carry_on: boolean`, `move_to_exit: boolean (new in 3.16.0)`, `tag: string (up to 31 characters)` |

**Returns:** true when the options are set (boolean); false, with the reason in the log, for a creature that is not a party member, a value of the wrong kind, a tag over 31 characters, carry_on turned on once every player is down, or a call that does not run on the host (nothing changes then)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_party_spawn(leader, spec)`

Make a party member beside a player. It starts from the same baseline stats a player does and takes its class's stats (a S.A.M custom class's through the same hook a player's go through) and its class's starting kit, equipped where a player would wear it. It levels up through the class's growth rather than a monster's roll, is left out of its leader's follower count when the leader recruits with Leadership (a jewel recruit still counts it), stays on the players' side when its leader dies, and crosses floors as a follower does. With wait_at_exit, every exit waits for it (party.on_waiting_at_exit); with respawn, it comes back beside its leader on the next floor after it dies (party.on_member_died). party.on_member_spawned fires once it exists. With carry_on (off unless you ask), the run does not end when every player is down while this member stands: the fallen wait as ghosts, the member takes the party to the next exit, and the run ends when no carry_on member is left standing. Online that needs S.A.M on every machine; with a player on a stock game the run ends with the last player, as in vanilla. A monster's Charm or a player's Dominate cannot take a party member away from its party.

Spawn from game.on_game_start or later (a timer of a tick is safest): before the leader's body exists there is nobody to stand beside and the call is refused. A class's starting spells are not learned (a monster casts from what it carries), and race-specific items in a vanilla kit are skipped. sam_spawn_companion is a different thing: a scripted model that walks beside a player, not a creature with stats.

| argument | type |
|---|---|
| `leader` | int (the player it follows, 0-3) |
| `spec` | table, one of: `name: string (up to 31 characters; a random player name when left out)`, `race: string | int (an id from sam_party_choices, e.g. "human", "goblin", "mymod:lizardfolk"; default "human")`, `class: string | int (an id from sam_party_choices, e.g. "warrior", "mymod:knight"; default "warrior")`, `sex: "male" | "female" (random when left out)`, `appearance: int (0-17, humans only; default 0)`, `tag: string (up to 31 characters; yours to read back, e.g. "mymod:2"; default your namespace)`, `wait_at_exit: boolean (default true)`, `respawn: boolean (default true)`, `grow_like_class: boolean (default true)`, `carry_on: boolean (default false: when every player is down and a member with this on still stands, the run goes on instead of ending)`, `move_to_exit: boolean ((new in 3.16.0) default true: while it carries the run, 20 s with no exit it can reach places it at the nearest exit)`, `pickup: "unowned" | "all" | "none" (what it picks up off the floor; default "unowned")` |

**Returns:** the new party member's uid (int), or nil/undefined when refused (the reason is in the log)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Party members are monsters, so every machine sees them the way it sees any ally the host spawned.

### `sam_take_item_from_ally(player, uid, item_uid, [count])`

Takes an item out of an ally's pockets into a player's backpack. count is how many (leave it out, or 0, for the whole stack; a part leaves the rest in the pockets under the old uid; more than the stack, or below 0, is bad_count). Barony's own pick-up places it, and it may join a stack there, so item.on_ally_transfer_done tells you the uid it ended up under (new_item_uid). Something the ally wears has to come off first (sam_monster_unequip_to_inventory).

Refused with backpack_full when the backpack has no free slot, even for an item that would have joined a stack (a player on another machine is not checked; their game places the item). For a player on another machine new_item_uid is 0, because their game gives the item its own uid, and a player whose game does not run S.A.M. answers stock_peer.

| argument | type |
|---|---|
| `player` | int (0-3) |
| `uid` | uid (the ally) |
| `item_uid` | uid (an item in the ally's pockets, from sam_monster_get_inventory) |
| `count` *(optional)* | int |

**Returns:** a table { ok, reason, text, ticket }. ok means ACCEPTED, not done: the outcome arrives as item.on_ally_transfer_done or item.on_ally_transfer_failed with the same ticket. Refused at the call: no_ally, not_owner, unknown_item, equipped, busy, backpack_full, bad_count, stock_peer.

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.


## Persistence

### `sam_delete_data(key)`

Delete a persisted per-mod key.

| argument | type |
|---|---|
| `key` | string |

**Returns:** true (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_player_data(player, key)`

Read back a per-player in-memory value set by sam_set_player_data.

| argument | type |
|---|---|
| `player` | int |
| `key` | string |

**Returns:** the stored value, or nil/undefined if unset

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.

### `sam_has_data(key)`

Whether a key exists, without loading it. This genuinely distinguishes stored-but-empty from never-stored: saving nil writes a real entry, so sam_has_data is true while sam_load_data gives you nothing back. Use sam_delete_data when you want a key to actually be gone.

| argument | type |
|---|---|
| `key` | string |

**Returns:** true if your mod has saved something under this key (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_list_data_keys()`

List the keys sam_save_data has written for your mod, so you can iterate stored state without having to remember every key name. Returns an empty table when nothing has been saved yet.

**Returns:** an array/table of every key your mod has saved

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_load_data(key)`

Read back a persisted per-mod value.

| argument | type |
|---|---|
| `key` | string |

**Returns:** the stored value, or nil/undefined if unset

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_save_data(key, value)`

Persist a value (number/string/bool/table) for the calling mod under savegames/sam_mod_data/<ns>/.

| argument | type |
|---|---|
| `key` | string |
| `value` | any |

**Returns:** true on success (boolean)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_set_player_data(player, key, value)`

Store a per-player value (number/string/bool/table) in memory for THIS session: the right tool for cooldowns, ability flags and stack counters you read often. Unlike sam_save_data it never touches disk, and it is cleared when a game starts.

| argument | type |
|---|---|
| `player` | int |
| `key` | string |
| `value` | any |

**Returns:** nothing

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet. A value written in player.on_player_joined (the lobby) is cleared when the game starts: set per-player state up in game.on_game_start or game.on_level_entered.

### `sam_world_bytes()`

How much of the savegame's mod-state budget is in use. sam_world_save shares one 64 KB allowance between every mod in the run.

**Returns:** bytes currently used across all mods (number); nil on a client

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.

### `sam_world_bytes_free()`

How much room is left before sam_world_save starts refusing writes. Check this before storing something large, rather than discovering the ceiling when a save quietly fails mid-run.

**Returns:** bytes still available (number); nil on a client

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.

### `sam_world_clear(key)`

Forget one key for the current character. The whole store is dropped automatically when a run ends, so you only need this to reset something mid-run.

| argument | type |
|---|---|
| `key` | string |

**Returns:** true if there was something to remove (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.

### `sam_world_keys()`

List the keys your mod has saved for this character. Handy for migrating an older save's data, or for showing the player what a mod is remembering about their run.

**Returns:** array of your mod's stored key names (strings)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.

### `sam_world_load(key)`

Read a value back from the current character's savegame. nil on a key you have never written is the signal that this is a fresh character: that is the natural place to run first-time setup, like anchoring a home floor.

| argument | type |
|---|---|
| `key` | string |

**Returns:** the stored value, or nil/undefined if this character never stored one

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.

### `sam_world_save(key, value)`

Save a value inside the CURRENT character's savegame. A brand new character starts with none of it, so a hub's unlock flags, a quest's progress or a bank balance cannot leak from one run into the next. Deliberately size-capped (8KB per value, 64KB across all mods) because oversized save data can produce a savegame that fails to load: keep flags and counters here and keep items in a stash chest, which the game persists properly on its own.

| argument | type |
|---|---|
| `key` | string |
| `value` | any JSON-able value |

**Returns:** true if stored, false if a size limit was hit (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.


## Pictures

### `sam_clear_entity_color(uid)`

Put an entity's own look back after sam_set_entity_color: its model and its flames. (new in 3.16.0)

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** true (boolean), also for an entity that had no colour; false, with the reason in the log, for a uid that names nothing

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every S.A.M player sees the old look again.

### `sam_clear_model(uid)`

Drop a script-set model and go back to whatever the entity would otherwise draw. Clients are told too, so a transformation can end cleanly.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Reaches every S.A.M player in order, so the entity goes back to its original look on their screens too.

### `sam_get_body_scale(uid)`

Read what sam_set_body_scale set. (new in 3.17.0)

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the size (number); 1 for anything nobody changed

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_entity_color(uid)`

Read back the colour a mod set on an entity with sam_set_entity_color. (new in 3.16.0)

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the colour set with sam_set_entity_color (0xRRGGBBAA), or nil/null when it has none or the uid names nothing

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy: the host sends every colour to every S.A.M player, including one who joins later, so a client can lag the host by a moment.

### `sam_get_entity_flag(uid, flag)`

Read one of Barony's entity flags by name. An unknown name gives you nil, never false: false is a real answer to a question like "is this passable", so handing it back for a typo would send your script down the wrong branch without a word. Readable on a client, but a client's copy of a flag is only as fresh as the last update the host sent about that entity.

| argument | type |
|---|---|
| `uid` | int |
| `flag` | string, one of: `BRIGHT`, `INVISIBLE`, `NOUPDATE`, `UPDATENEEDED`, `GENIUS`, `OVERDRAW`, `SPRITE`, `BLOCKSIGHT`, `BURNING`, `BURNABLE`, `UNCLICKABLE`, `PASSABLE`, `USERFLAG1`, `USERFLAG2`, `INVISIBLE_DITHER`, `NOCLIP_WALLS`, `NOCLIP_CREATURES`, `ENTITY_SKIP_CULLING`, `STASIS_DITHER` |

**Returns:** true or false (boolean), or nil/undefined if the flag name is not one of the ones listed, if the uid is gone, or if the uid is a shared engine marker (0, -2, -3, -4)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy of the entity. On a client it can lag the host, and a flag the host clears without telling clients can stay set there. Read on the host when the answer matters.

### `sam_get_image_size(image)`

The picture's own pixel size, so a script can centre or scale it instead of hard-coding the numbers it was exported at. Also the cheapest way to check a picture actually resolves.

| argument | type |
|---|---|
| `image` | string |

**Returns:** width, height (two numbers in Lua; a [w, h] array in JS/TS; nil/undefined if it could not be loaded)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_model(uid)`

Read back the model ID a script set on this entity, or the mod model a spawned entity was created with. Returns nil for an entity drawing its ordinary model.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** the model ID string, or nil if the entity has no script-set model

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Answers the same on every machine, because the model crosses the network by name. One exception: a player whose game never received the announcement -- it joined while the host already had more than 512 calls waiting for it, or it is not running S.A.M -- answers nil there. The host writes a line to the log when it has to refuse an announcement, so this is visible rather than silent.

### `sam_get_scale(uid)`

Read an entity's scale. The counterpart to sam_set_scale, which shipped without a reader. In JavaScript this returns an array.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** x, y, z scale (numbers), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy; on a client the scale is rounded to steps of 1/128.

### `sam_hide_image([player])`

Take the overlay away early. With no player it hides the overlay of the player the current event is about (outside an event: your own, and in splitscreen every local player's); -1 hides every player's in multiplayer.

| argument | type |
|---|---|
| `player` *(optional)* | int |

**Returns:** true if something was showing (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_hud_follower_image(id, uid, dx, dy, w, h, image, [color], [player])`

A PERSISTENT picture that rides on one follower's bar in Barony's own ally list (top right of the screen): dx and dy are from that bar's top-left corner, in virtual screen pixels, so a negative dx puts it just left of the bar. It moves with the list as it scrolls and animates, fades with it, and is hidden while that follower's bar is not shown (scrolled away, the list closed, the follower gone), then comes back on its own. The image takes the same names as sam_hud_image, "game:" paths included. Cleared with sam_hud_clear(id), like any HUD element. Use it for anything about one follower that belongs beside its health bar: a rank, a mood, a marker. (new in 3.16.0)

| argument | type |
|---|---|
| `id` | string |
| `uid` | uid |
| `dx` | int |
| `dy` | int |
| `w` | int |
| `h` | int |
| `image` | string |
| `color` *(optional)* | int (0xRRGGBBAA) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true when the picture is set (boolean); false for a uid that is not a creature's, or a picture that does not resolve

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. The bar is looked for in the lists of the players on the machine it is shown on, so show it on the screen of the follower's leader.

### `sam_hud_image(id, x, y, w, h, image, [color], [player])`

The image is a name from your mod.json "images" list, a path inside your mod folder, or "game:" and a path to one of Barony's own pictures ("game:images/ui/HUD/..."), which is read where it is so your mod never ships a copy ("game:" is new in 3.16.0). A PERSISTENT picture in the script HUD: a portrait, a custom gauge, a marker. Stays until sam_hud_clear(id) or the mod unloads, unlike the overlay. The parts of the HUD are drawn in the alphabetical order of their ids, texts and bars included, so name what lies behind "1_frame" and what lies on it "2_fill". w/h of 0 means the picture's own pixel size. The colour is MIXED into the art, so white (the default) leaves it untouched and the alpha byte fades it.

| argument | type |
|---|---|
| `id` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `image` | string |
| `color` *(optional)* | int (0xRRGGBBAA) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean)

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_is_visible(uid)`

Whether an entity is visible. The counterpart to sam_set_visible.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true if the entity is being drawn (boolean), or nil

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy of the entity. On a client it can lag the host, and a flag the host clears without telling clients can stay set there. Read on the host when the answer matters. When a monster's invisibility effect ends, every player now sees it again (while scripts are loaded).

### `sam_set_body_scale(uid, scale)`

Draw a creature or a player larger or smaller, with everything it wears and holds, growing from the floor under its feet. Call it again to grow a little at a time. (new in 3.17.0)

Looks only: its reach, its hitbox and where its shots start stay the same (sam_set_entity_size changes the hitbox). A player does not see their own body, so the first-person view does not change. Dropped at a floor change and not in the save: set it in game.on_game_start and again in game.on_level_entered.

| argument | type |
|---|---|
| `uid` | uid (a creature, a player's sam_get_player_uid, or anything with a model) |
| `scale` | number (0.2 to 5; 1 is its own size) |

**Returns:** true on success (boolean); false, with a warning in the log, for a uid that names nothing or a size out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the size, including one who joins later; a stock game sees the usual one.

### `sam_set_elevation(uid, z)`

Set how high an entity floats. This is the engine's raw z, the third value sam_get_position_precise gives you, so reading and writing it round-trips. Barony's z axis points DOWN (gravity adds to it), so negative numbers are up and 0 is the floor. Clamped to -1023..1023, which is what the network can carry. REFUSED on players and monsters: their height is rewritten from scratch by their own species code on every single frame, so the call would report success and be erased before the next frame drew. Lift a creature with a levitation effect instead. Also refused on a companion, whose own hover curve rewrites its height every tick for the same reason. Use this on props, ground items, spawned portals, and entities your script owns through sam_register_behavior (though if your own handler writes the height, it wins).

| argument | type |
|---|---|
| `uid` | int |
| `z` | number (the same z sam_get_position_precise returns; NEGATIVE IS UP) |

**Returns:** true on success (boolean); false for a player, a monster or a companion

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A ground item's height reaches S.A.M players. On a ground item this sets the height WITHOUT waking it, so an item you have already placed stays at the height you give it and it no longer matters whether you call this before or after sam_set_position. An item that is still falling or sliding is under the engine's physics and pulls itself back down, so lift items that are at rest.

### `sam_set_entity_color(uid, color, [opts])`

Colour one entity (0xRRGGBBAA; the last byte, AA, is the strength: FF the full colour, 80 half-way): its model (and a creature's limbs and gear) and the flames it gives off while it burns. "tint" keeps the model's shading, so a light model takes the colour best; "fill" repaints it, so a brown model becomes a clean blue one. Flames are washed toward the colour, so a prop set BURNABLE and lit with sam_set_on_fire burns in your colour; a dark colour gives a dark, smoky flame rather than true black. The entity itself does not change: sam_clear_entity_color puts its own look back exactly. Calling it again replaces the colour, so a script can pulse or fade one. (new in 3.16.0)

Not kept in the save file and dropped at a floor change (uids are not kept across floors): set it again after a load or on the new floor. Dropped when the entity is removed.

| argument | type |
|---|---|
| `uid` | uid |
| `color` | int (0xRRGGBBAA) |
| `opts` *(optional)* | table, one of: `model: boolean (the entity's model, and for a creature its limbs and gear; default true)`, `fire: boolean (the sprites it gives off, its flames while it burns; default true)`, `mode: string ("tint" multiplies and keeps the model's own shading; "fill" repaints every voxel in the colour, keeping only its brightness; default "tint")` |

**Returns:** true when the colour is set (boolean); false, with the reason in the log, for a uid that names nothing, an unknown mode, or model and fire both false

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the colour, including one who joins later; a stock game sees the entity's own look.

### `sam_set_entity_flag(uid, flag, on)`

Turn one of Barony's entity flags on or off, and tell the other players about it. PASSABLE for a decoration nobody should bump into, BLOCKSIGHT for a prop that should cast a shadow, UNCLICKABLE for scenery, BRIGHT for something that glows, BURNABLE to make a prop able to catch fire. Four flags are read-only here and the refusal tells you why: INVISIBLE belongs to sam_set_visible and BURNING to sam_set_on_fire, both of which know extra rules this one does not, while NOUPDATE and UPDATENEEDED are how the network sweep decides who to tell about what, and STASIS_DITHER is rewritten from the stasis effect on every frame so setting it would be undone before you saw it.

| argument | type |
|---|---|
| `uid` | int |
| `flag` | string, one of: `BRIGHT`, `GENIUS`, `OVERDRAW`, `SPRITE`, `BLOCKSIGHT`, `BURNABLE`, `UNCLICKABLE`, `PASSABLE`, `USERFLAG1`, `USERFLAG2`, `INVISIBLE_DITHER`, `NOCLIP_WALLS`, `NOCLIP_CREATURES`, `ENTITY_SKIP_CULLING` |
| `on` | boolean |

**Returns:** true on success (boolean); false for an unknown or read-only flag, or an entity you may not write to

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Also refused where the game rewrites the flag every frame: BLOCKSIGHT on players and monsters, INVISIBLE_DITHER on players, and BURNABLE on ground items.

### `sam_set_entity_size(uid, size, [size_y])`

Set an entity's collision box. The number is a half-extent in world units, 16 to a tile, so 4 is the usual monster and 0 means nothing collides with it. size_y defaults to the same value. Clamped to 0..127 in every mode: the network carries the size as one signed byte, so anything larger arrives negative on the other machines and turns the hitbox inside-out there while looking correct to you. Pair it with sam_set_scale when you grow a model and want the swing to match. Unlike sam_set_elevation this sticks, because the engine only writes sizes when an entity is created. In JavaScript a size that is not a whole number is refused, as in Lua.

| argument | type |
|---|---|
| `uid` | int |
| `size` | int (0-127, half-width in world units; 16 is one tile) |
| `size_y` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. On a player on another machine the new size reaches their own machine if it runs S.A.M; a player whose game does not run S.A.M is refused, because their machine could not be told and they would stick in doorways. A pinned prop's size reaches S.A.M players.

### `sam_set_model(uid, model_id)`

Swap any entity's model while the game is running. What crosses the wire is the model ID, never an index, so machines with different mod orders still agree. This is what makes transformations, boss phases and damage states possible; before it, a model was fixed at spawn.

| argument | type |
|---|---|
| `uid` | int |
| `model_id` | string ("ns:model" from your mod's models list) |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The model crosses BY NAME and in order, and a player who joins later is told as well, so every machine that has the mod draws the same model whatever order their mods loaded in. A player whose game does not run S.A.M keeps seeing the entity's original look.

### `sam_set_player_body(player, look, [options])`

Give a player a whole new body while the game is running: a wolf, a slime, a walking chest. The model takes the place of the player and everything they wear, and stands on the floor by itself. With one of your monsters as the look, its walking, attack and casting frames play too. options: hands (a model the player sees as their own hands; without it they see none) and lift (how far off the floor, for something that flies). (new in 3.20.0)

Looks only: the player keeps their speed, their stats and their equipment. For a creature's abilities call sam_transform as well; the body stays on through it. It stays on a new floor and is taken off when the run ends. It is not in the save: set it again in game.on_game_start.

| argument | type |
|---|---|
| `player` | int |
| `look` | string ("ns:model" from your mod's models list, or "ns:monster", one of your monsters with a "body") or nil to give the player their own body back |
| `options` *(optional)* | table |

**Returns:** true on success (boolean); false, with the reason in the log, for a look nobody registered or a monster whose body is made of parts

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game has the mod sees the body, including one who joins later. Anybody else sees the player as they were.

### `sam_set_scale(uid, scale)`

Scale an entity. A scale of 0 or less is REFUSED, not quietly treated as 1.0 the way it used to be, which turned a script easing a model down to nothing into a model that popped back to full size on the last frame. To make something disappear use sam_set_visible. Clamped at the bottom to 1/128 with a warning as well, because the wire packs scale into one byte as scale times 128, so anything smaller arrives as 0 and vanishes on every other machine. Clamped at 1.99 with a logged warning, in EVERY mode including singleplayer: Barony quantises scale on the wire in 1/128 steps with a cap just under 2, so a larger value looks right to you and wrong to everyone else. The clamp used to be skipped in singleplayer, which meant a mod authored at 3.0 worked for its author and was broken the moment anyone hosted it.

| argument | type |
|---|---|
| `uid` | int |
| `scale` | number (1.0 is normal) |

**Returns:** true on success (boolean); false for a scale of 0 or less

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Refused for players and slimes, whose scale the game rewrites every frame on every machine. A pinned prop's exact scale reaches S.A.M players.

### `sam_set_ui_color(target, color, [player])`

Recolour the game's own interface: the hotbar, the health bar, windows, buttons, any picture under images/ui. One line makes a neon pink action bar: sam_set_ui_color("images/ui/HUD/hotbar/*", 0xFF33CCFF). target is a picture's path as it is in the game's folder, or the start of one and * for every picture that begins so; a full path beats a *, and a longer start beats a shorter one. The last two digits of the colour are its strength: FF recolours fully, 80 half. Bright stays bright, dark stays dark and see-through stays see-through, so the shapes and shading are kept. It lasts until you take it away or the mods are unloaded, and it works from the top level of a script, so the menus have it too. Cheap: each picture is repainted once, not every frame. (new in 3.17.0)

A mod that only wants different pictures needs no script: a file at the same path in the mod folder is used instead of the game's own (docs/worlds-and-assets.md). Use this to recolour without shipping art, or to change it while the game runs.

| argument | type |
|---|---|
| `target` | string (a picture's path, or the start of one with * at the end) |
| `color` | int (0xRRGGBBAA; nil/null gives the game's own back) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false when the game has no such picture

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_set_ui_image(target, image, [player])`

Swap one of the game's own interface pictures for another while the game runs. target is as in sam_set_ui_color; image is a name from your mod.json "images" list, a path in your mod folder, or "game:" and a path to another of Barony's own pictures. The game stretches it to the place the old one had. A colour set on the same target is painted over the new picture. (new in 3.17.0)

| argument | type |
|---|---|
| `target` | string (a picture's path, or the start of one with * at the end) |
| `image` | string (nil/null gives the game's own back) |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false when the game has no such picture, or image does not resolve

**Multiplayer:** `screen`. Shows on one player's own screen, picked by the optional last argument `player`: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_set_visible(uid, visible)`

Show or hide an entity. The flag is REQUIRED: leaving it out is refused rather than guessed. A numeric 0 counts as false in both runtimes. Refused, with a logged reason, for players, monsters, ground items and a creature's LIMB (its weapon, shield, helmet or an arm), whose visibility the game rewrites every frame: use sam_apply_effect(player, "INVISIBLE", ticks) for a player or sam_apply_monster_effect(uid, "INVISIBLE", ticks) for a monster. On a limb INVISIBLE is how the game says the slot is EMPTY, so hiding one lasted a single tick; take the item off the creature instead. sam_set_model on a limb still works, which is how a cosmetic is floated in an empty hand. On props, spawned entities and companions it works even when they have a custom model.

| argument | type |
|---|---|
| `uid` | int |
| `visible` | boolean |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Players, monsters, ground items and a creature's limb are refused, because the game rewrites their visibility every frame; use sam_apply_effect(uid, 'INVISIBLE', ticks) for a creature. On props, spawned entities and companions it works even when they have a custom model, and the change reaches every player.

### `sam_show_image(player, image, [duration_ms], [alpha], [fit])`

Cover a player's screen with one of the mod's pictures, over the world AND the HUD, for duration_ms (0 or omitted = until sam_hide_image). This is the jumpscare / title-card / death-splash layer: it removes itself, so there is nothing to clean up. alpha is 0..255 (default 255). "contain" keeps the picture's aspect ratio; "stretch" (default) fills the view. In multiplayer it is drawn on that player's own machine, from its own copy of the mod.

| argument | type |
|---|---|
| `player` | int |
| `image` | string |
| `duration_ms` *(optional)* | int |
| `alpha` *(optional)* | int |
| `fit` *(optional)* | string, one of: `stretch`, `contain` |

**Returns:** true if the picture resolved (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_show_image_at(player, image, x, y, w, h, [duration_ms], [alpha])`

The same overlay, placed rather than full-screen. Coordinates are virtual screen pixels (the space sam_hud_text uses), so a fixed layout survives any resolution. w or h of 0 means the picture's own size on that axis. Still drawn over the HUD. For a picture that sits IN the HUD, use sam_hud_image.

| argument | type |
|---|---|
| `player` | int |
| `image` | string |
| `x` | int |
| `y` | int |
| `w` | int |
| `h` | int |
| `duration_ms` *(optional)* | int |
| `alpha` *(optional)* | int |

**Returns:** true if the picture resolved (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_world_image(id, image, x, y, [options], [player])`

Put a picture or a shape in the world, in tiles, until you clear it or its life is over: a warning on the floor before a blow lands, a glowing circle to stand in, a slash, a bullet, a shadow, a sign over a door. The same id again moves and changes it. Options: color 0xRRGGBBAA; life in seconds, fade_in and fade_out; size and size_y in tiles for a picture; for shapes radius, arc in radians (cone), length and width (line, and width for a ring) and fill (the seconds it takes to fill up from its middle, to show when the blow comes); height in tiles, vx, vy and rise in tiles a second, grow in tiles a second; angle and spin; follow = a uid it sticks to, x and y then being the distance from it, and turn_with = true to turn with it; frames and fps for a strip of pictures side by side; stand = true to stand up instead of lying on the floor; lit = true to be lit like the room; over = true to be drawn over everything; walls = true to end at a wall; seen = true to be drawn only where the player can see the place; once = true to stop on the last picture of a strip instead of starting over; flip. (new in 3.20.0)

It moves by itself, so set vx and life once instead of calling every tick: every call for a player on another machine is a message. It is only a picture and hurts nobody: check who stands in it with your own numbers.

| argument | type |
|---|---|
| `id` | string |
| `image` | string (an image as in sam_hud_image, or "shape:circle", "shape:ring", "shape:cone", "shape:line", "shape:square") |
| `x` | number |
| `y` | number |
| `options` *(optional)* | table/object |
| `player` *(optional)* | int (whose screen; left out: the player the current event is about, else this machine's own; -1: every player) |

**Returns:** true on success (boolean); false, with the reason in the log, for a picture that is not there or a bad option

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.

### `sam_world_image_clear([id], [player])`

Take away a picture sam_world_image put in the world, or all of them. A new floor and a new run clear them too. (new in 3.20.0)

| argument | type |
|---|---|
| `id` *(optional)* | string (left out: all of your mod's) |
| `player` *(optional)* | int (as in sam_world_image) |

**Returns:** how many pictures went (int)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.


## Player state

### `sam_add_move_speed(player, delta)`

Add to a player's move-speed multiplier (the result is clamped to [0.1, 3.0]). Additive counterpart to sam_set_move_speed: use it to stack a bonus onto whatever the multiplier already is (e.g. +0.1 on top of a 2.0 from another ability).

| argument | type |
|---|---|
| `player` | int |
| `delta` | number |

**Returns:** the new multiplier (number)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Reaches every S.A.M player's machine in order, like sam_set_move_speed. A player whose game does not run S.A.M still walks at vanilla speed.

### `sam_get_attack_speed(player)`

Read a player's attack speed multiplier. (new in 3.17.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** the multiplier (number); 1 when nobody changed it

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_class(player)`

Which class a player is, as an identifier you can act on: a custom class's "namespace:class" id, or the vanilla class's own name. Accepted by sam_patch_class, sam_add_class_passive and the rest, so you can read a player's class and then change it. It is not a display string; a custom class returns its id rather than its title. To ask "is this player that class", use sam_is_class.

A mod from before 2.7.0 whose scripts quote their own class's display name, and never its id, still gets the display name back.

| argument | type |
|---|---|
| `player` | int |

**Returns:** the class id (string; nil/undefined if invalid)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_floor()`

Get the current floor/dungeon level.

**Returns:** the current dungeon level (number, 0-based)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_hunger_rate(player)`

Read a player's hunger multiplier. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** the multiplier (number); 1 when nobody changed it

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_kills(player)`

Get the SAM-tracked per-player kill count for this session.

| argument | type |
|---|---|
| `player` | int |

**Returns:** kills this session (number)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_get_move_speed(player)`

Read a player's move-speed multiplier.

| argument | type |
|---|---|
| `player` | int |

**Returns:** the multiplier (number; 1.0 if unset/invalid)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Every S.A.M machine holds every player's multiplier, so a client can read anyone's and gets the host's answer.

### `sam_get_race(player)`

Get a player's race: a custom race's "namespace:race" id, or the vanilla race name ("human", "skeleton", …). Use it in a race behavior script to gate logic to players of that race.

| argument | type |
|---|---|
| `player` | int |

**Returns:** the race id (string; nil/undefined if invalid)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_shop_prices(player)`

Read a player's shop price multipliers. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** two numbers, what they pay and what they get (Lua: buy, sell = sam_get_shop_prices(p); JavaScript: an array of two); 1, 1 when nobody changed them

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_stat(player, stat)`

Read a live player stat.

| argument | type |
|---|---|
| `player` | int |
| `stat` | string, one of: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `HP`, `MAXHP`, `MP`, `MAXMP`, `GOLD`, `HUNGER`, `LEVEL`, `LVL`, `EXP` |

**Returns:** the stat value (number; 0 for an unknown stat). A refused call answers with nothing at all, never 0, because 0 is a real max HP

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. A client's own HUNGER is at most 5 seconds behind the host's.

### `sam_get_time_played()`

Get elapsed game ticks for the current run.

**Returns:** ticks since the run started (number, 50/sec)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_get_worn_weight(player)`

Read a player's worn weight multiplier. (new in 3.17.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** the multiplier (number); 1 when nobody changed it

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_is_class(player, class)`

Is this player that class? Takes a custom class's "namespace:class" id, its display name, or a vanilla class like "barbarian", in any case. Class scripts hear every player's events, so start an ability with it: if not sam_is_class(event.player, "mymod:knight") then return end (new in 3.17.0)

A name that is no class at all is false, and says so once in sam_log.txt.

| argument | type |
|---|---|
| `player` | int |
| `class` | string |

**Returns:** true if the player is that class (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_is_defending(player)`

Whether the player is actually blocking right now: the real engine state, not just the Defend button being down.

| argument | type |
|---|---|
| `player` | int |

**Returns:** whether the player is blocking (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_level_up(player, [count])`

Level a player up count times (default 1) through the real engine path: attribute rolls, HP/MP gain, the level-up screen and sound, and full client sync. These are the actual benefits, unlike bumping LVL with sam_set_stat. Fires the player.on_level_up hook once per level.

Grants exactly what the next count levels cost under the XP curve (sam_set_xp_curve), not a flat 100 each, so it still grants exactly count levels when a mod has changed the curve.

| argument | type |
|---|---|
| `player` | int |
| `count` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_play_sound(sound_id, [vol])`

Play a sound for every player. sound_id is a vanilla numeric index OR one of your mod's sounds: a file sounds/boom.ogg is "mymod:boom", or just "boom" from your own scripts. vol 0-255 (default 128).

A sound with several files plays one at random each time, and a sound's own volume (mod.json) multiplies vol. To CHANGE one of the game's sounds there is nothing to play: drop a file named after it in sounds/replace/ (docs/vanilla-sounds.md).

| argument | type |
|---|---|
| `sound_id` | int|string |
| `vol` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Plays once per computer, however many splitscreen players share it. A mod sound reaches the other players by NAME, so everyone hears the same sound whatever order their mods loaded in; a player without the mod hears nothing for it. A client's call is refused with one log line, so an event that fires on every machine never plays it twice and needs no sam_is_host() guard.

### `sam_set_attack_speed(player, mult)`

How fast a player swings: 1.3 is 30% faster, 0.5 half as fast. The whole swing changes, its wind-up and its recovery, for every melee weapon, bare hands, staves and thrown things. Bows, slings and crossbows draw and reload that much faster. (new in 3.17.0)

It is one number for the player, not one per weapon: set it in player.on_equip and put it back to 1 when the weapon comes off. It lasts until the run ends and is not in the save, so set it in game.on_game_start, which also fires when a save is continued.

| argument | type |
|---|---|
| `player` | int |
| `mult` | number (0.25 to 4; 1 is normal) |

**Returns:** true on success (boolean); false, with a warning in the log, for a bad player or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player's own machine makes their swing, so it is sent there. A player whose game does not run S.A.M swings at the normal speed.

### `sam_set_hunger_rate(player, rate)`

How fast a player gets hungry: 0 never, 0.5 half as fast, 2 twice as fast. What the game itself does to hunger (a ring of slow digestion, the race, a floor without hunger) still counts on top. (new in 3.20.0)

It lasts until the run ends and is not in the save, so set it in game.on_game_start, which also fires when a save is continued. An automaton's steam and an insectoid's energy are the same number, so they follow it too.

| argument | type |
|---|---|
| `player` | int |
| `rate` | number (0 to 10; 1 is normal) |

**Returns:** true on success (boolean); false, with a warning in the log, for a bad player or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Sent to every S.A.M player, so the bar on that player's screen agrees with the host.

### `sam_set_move_speed(player, mult)`

Set a player's move-speed multiplier, clamped to [0.1, 3.0]. 1.0 is normal speed.

| argument | type |
|---|---|
| `player` | int |
| `mult` | number |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Reaches every S.A.M player's machine in order, and is caught up at the start of every run. A player whose game does not run S.A.M still walks at vanilla speed, because their own machine computes their movement.

### `sam_set_shop_prices(player, buy, sell)`

What a player pays in shops and what they get there: 0.5, 2 is half price and double pay. The game works its price out first, trading skill and all, and this multiplies it. (new in 3.20.0)

Prices a player gets that are higher than what they pay are free money: they can buy and sell the same thing over and over. It lasts until the run ends and is not in the save, so set it in game.on_game_start, which also fires when a save is continued.

| argument | type |
|---|---|
| `player` | int |
| `buy` | number (0 to 10; 1 is normal) |
| `sell` | number (0 to 10; 1 is normal) |

**Returns:** true on success (boolean); false, with a warning in the log and nothing changed, for a bad player or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Sent to every S.A.M player. A player whose game does not run S.A.M trades at the usual prices.

### `sam_set_stat(player, stat, value)`

Set a live player stat, bounded (HP never exceeds MAXHP, stats clamped, etc.). The change reaches the player's own machine, and a LVL write updates every player's party display at once.

| argument | type |
|---|---|
| `player` | int |
| `stat` | string, one of: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `HP`, `MAXHP`, `MP`, `MAXMP`, `GOLD`, `HUNGER`, `LEVEL`, `LVL`, `EXP` |
| `value` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_worn_weight(player, mult)`

How much of its weight a player feels of what they WEAR and hold: 0 makes the heaviest armour weigh nothing, 0.5 half. The backpack and the gold count as always. The weight on the character sheet follows. (new in 3.17.0)

It lasts until the run ends and is not in the save, so set it in game.on_game_start, which also fires when a save is continued. For one item instead of everything worn, use sam_customize_item's weight.

| argument | type |
|---|---|
| `player` | int |
| `mult` | number (0 to 10; 1 is normal) |

**Returns:** true on success (boolean); false, with a warning in the log, for a bad player or a number out of range

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Sent to every S.A.M player. A player whose game does not run S.A.M feels the full weight.


## Presentation

### `sam_camera_shake(player, magnitude)`

Shake a player's camera. 1 is a nudge, ~10 a solid hit, 20+ violent. Feeds Barony's own shake channels so it decays naturally; for a remote client the host forwards it. In JavaScript player and magnitude are required.

| argument | type |
|---|---|
| `player` | int |
| `magnitude` | number (~1..20) |

**Returns:** true if accepted (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A shake for a player on another machine reaches their screen; nothing is sent to an empty player slot.

### `sam_damage_number(uid, amount, [type])`

The floating combat number the game shows on a hit. Lets a mod's custom damage read like real damage instead of being invisible.

| argument | type |
|---|---|
| `uid` | uid |
| `amount` | int |
| `type` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_gib(entity_uid, [sprite])`

Throw a chunk of gore off a creature. The optional sprite overrides the model.

The one member of the spawn family sam_spawn_particle could not carry: bang, poof, explosion and sleep all take a position, and a gib takes a PARENT: it inherits the creature's colour and flies off it.

| argument | type |
|---|---|
| `entity_uid` | uid |
| `sprite` *(optional)* | int |

**Returns:** true if a chunk was thrown (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The chunks are seen by every player. A custom gib sprite crosses as a model number, so use vanilla model numbers for gibs in multiplayer.

### `sam_hitstop(duration_ms)`

Singleplayer only. Briefly freeze enemy and projectile logic, a freeze-frame, for duration_ms (capped ~400). The player, HUD weapon and hand magic keep animating, so it reads as a punchy impact beat.

| argument | type |
|---|---|
| `duration_ms` | int |

**Returns:** true if accepted (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. In multiplayer it does nothing and says so once in the log: freezing the host's logic would desync the clients.

### `sam_impact_frame(player, r, g, b, [intensity], [duration_ms], [lines])`

The EXAGGERATED version of the flash: a colour pop PLUS manga speed lines converging on screen centre PLUS a bright core flare. Pair it with sam_camera_shake and sam_hitstop for a full impact beat. lines is the speed-line count (0 = a plain flash). In JavaScript player, r, g and b are required: a missing colour is refused instead of flashing black.

| argument | type |
|---|---|
| `player` | int |
| `r` | int |
| `g` | int |
| `b` | int |
| `intensity` *(optional)* | number (0..1) |
| `duration_ms` *(optional)* | int |
| `lines` *(optional)* | int |

**Returns:** true if accepted (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_play_sound_at(sound, tileX, tileY, [volume])`

Positional audio: it attenuates with distance and pans, so a trap firing across the level is quiet, and in co-op each player hears it from where THEY are.

| argument | type |
|---|---|
| `sound` | int|string |
| `tileX` | int |
| `tileY` | int |
| `volume` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player hears it from where they stand, and a mod sound goes by name. A client's call is refused with one log line, so an event that fires on every machine never plays it twice.

### `sam_play_sound_entity(sound, uid, [volume])`

The same, at an entity's position -- and if that entity is a monster or wears an item with its own "sounds" map, that map applies.

It plays once where the entity IS; it does not follow it as it moves.

| argument | type |
|---|---|
| `sound` | int|string |
| `uid` | uid |
| `volume` *(optional)* | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player hears it. A sound map's sound reaches a player without the mod as the game sound it replaces. A client's call is refused with one log line.

### `sam_screen_flash(player, r, g, b, [intensity], [duration_ms])`

Flash a player's whole screen in an RGB colour that fades to nothing: the anime "impact frame". intensity 0..1 is the peak opacity. Drawn on the machine the player lives on. In JavaScript player, r, g and b are required: a missing colour is refused instead of flashing black.

| argument | type |
|---|---|
| `player` | int |
| `r` | int |
| `g` | int |
| `b` | int |
| `intensity` *(optional)* | number (0..1) |
| `duration_ms` *(optional)* | int |

**Returns:** true if accepted (boolean)

**Multiplayer:** `screen`. Shows on the screen of the player `player` names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.

### `sam_spawn_particle(kind, tileX, tileY, [z], [scale])`

A vanilla particle burst at a tile, so a mod's own effect looks like part of the game.

| argument | type |
|---|---|
| `kind` | string, one of: `poof`, `explosion`, `bang`, `sleep` |
| `tileX` | int |
| `tileY` | int |
| `z` *(optional)* | number |
| `scale` *(optional)* | number |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A poof's scale is clamped to 0.01..655 with a warning, so every player sees the same size.


## Rewards

### `sam_get_item_category(item)`

The category of an item (WEAPON / ARMOR / GEM / POTION / SCROLL / SPELLBOOK / …). Pass an event's item_type to react by category, for example to reward the player for identifying any GEM.

| argument | type |
|---|---|
| `item` | any, one of: `numeric item id (e.g. an event's item_type)`, `vanilla name`, `"namespace:item"` |

**Returns:** the category name (string) e.g. "GEM", or nil/undefined if unknown

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_grant_gold(player, amount)`

Add gold to a player (clamped to >= 0), syncing the client HUD.

| argument | type |
|---|---|
| `player` | int |
| `amount` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_grant_item(player, item_name, [beatitude], [status], [count])`

Give an item to a player: a vanilla name (e.g. "IRON_DAGGER") or a custom "namespace:item". The optional beatitude, status and count shape the item. A grant never asks player.on_before_item_pickup, so it cannot be vetoed.

| argument | type |
|---|---|
| `player` | int |
| `item_name` | string |
| `beatitude` *(optional)* | int (default 0; negative is cursed, positive blessed) |
| `status` *(optional)* | int (0 BROKEN to 4 EXCELLENT, default 4) |
| `count` *(optional)* | int (default 1) |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player on another machine receives it through the game's own item packet, so this works even for a player whose game does not run S.A.M; a mod item arrives as a rock for a player whose game does not have that mod. In singleplayer, slots 1 to 3 are not players and are refused.

### `sam_item_id(name)`

Resolve an item's numeric type id: compare it against event fields like on_block's shield_type to react only to a specific item. Accepts a vanilla name or a custom "namespace:item".

| argument | type |
|---|---|
| `name` | string, one of: `vanilla ITEM name`, `"namespace:item" (custom)` |

**Returns:** the item's numeric type id (int), or nil/undefined if unknown

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_spawn_item(x, y, item_name, [status], [beatitude], [count])`

Spawn a ground item at a map tile. status, beatitude and count let you put an item back exactly as you found it. Without them a stash could record that you owned a cursed, worn ring and then only ever hand back a pristine one. The uid comes back so you can move it (sam_set_position) or clear it (sam_remove_entity) later; a uid is never 0, so an older `if sam_spawn_item(...)` check still behaves as it did.

| argument | type |
|---|---|
| `x` | int |
| `y` | int |
| `item_name` | string (a vanilla name, or a custom "namespace:item") |
| `status` *(optional)* | int (optional, default EXCELLENT; clamped BROKEN..EXCELLENT) |
| `beatitude` *(optional)* | int (optional, default 0; negative is cursed, positive blessed; clamped -100..100) |
| `count` *(optional)* | int (optional, default 1; clamped 1..1000) |

**Returns:** the spawned item's entity uid (int), or nil/undefined if the tile was invalid

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). A ground stack above 255 shows as its count modulo 256 on other players' screens (the game's own packet carries one byte), but picking it up gives the full count. Spawn smaller stacks if the display matters.


## Rules

### `sam_add_monster_stat_modifier(uid, stat, id, [add], [multiply])`

The same for one creature.

DIES WITH THE FLOOR. Monster tables are dropped on every level change, because the engine reuses entity uids and a remembered one can come to name something else. All the stats except VISION and SNEAK_VISION work on a creature (a creature has no light of its own, so those two are refused); SPEED scales how fast it walks, chases and flees. Refused for a uid that is not a living monster, a player's included: players have sam_add_stat_modifier.

| argument | type |
|---|---|
| `uid` | uid |
| `stat` | string, one of: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `AC`, `ATTACK`, `SPEED` |
| `id` | string |
| `add` *(optional)* | number |
| `multiply` *(optional)* | number |

**Returns:** true if it took (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_add_stat_modifier(player, stat, id, [add], [multiply])`

Contribute to one of a player's computed stats. Adds are summed and multipliers multiplied ACROSS EVERY MOD, then applied as (base + adds) * multipliers, so two mods each giving +2 STR give +4, and two each halving give a quarter. Neither mod has to know the other exists. SPEED takes a multiplier only (add must be 0): a player's speed and a monster's are scaled from different bases, so an add would mean different things on each. VISION and SNEAK_VISION are EXTRA tiles on the radius of the player's own light, for seeing in the dark: VISION wherever Perception's light bonus goes (every light they carry, sneaking or not), SNEAK_VISION only while sneaking without a light source, which is the Gremlin's Improved Sneak Vision (+2 in the engine). For these two the formula runs over S.A.M's part only: (the custom race's vision / sneak_vision + adds) * multipliers, capped at -4..6 and -6..6, then the engine's own bonus (Perception, an eyepatch, the Gremlin's +2) is added untouched. So grant sight with add; a multiplier scales only what the race and other mods gave, and x0 cancels that without blinding anyone. Add is limited to +-10000 and multiply to 100.

The id is yours, and scoped to your mod: another mod using the same word gets an entry of its own, and cannot replace or remove yours. Adding again with the same id REPLACES that contribution, which makes a per-tick "recalculate my buff" loop safe, and sam_remove_stat_modifier takes back everything under it and touches nothing else. Survives floors (these are keyed by player slot, because a player's entity is rebuilt on the stairs and its uid changes) but not a new run: a new character, or a loaded save, starts with none, so re-apply anything permanent in game.on_game_start. The totals reach every S.A.M player's machine in order, since a player's own character sheet and walking speed are computed there.

| argument | type |
|---|---|
| `player` | int |
| `stat` | string, one of: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `AC`, `ATTACK`, `SPEED`, `VISION`, `SNEAK_VISION` |
| `id` | string |
| `add` *(optional)* | number |
| `multiply` *(optional)* | number |

**Returns:** true if it took (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_clear_immunities()`

Drop every immunity YOUR MOD declared, per player, per creature and per species.

Immunities belong to the mods that set them. A creature two mods made immune stays immune until both have let go, so this never cancels another mod's.

**Returns:** how many were removed (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_clear_stat_modifiers([player])`

Take back every modifier YOUR MOD made, from one player, or with no argument from every player and every monster, which is what a mod's teardown wants. Other mods' contributions are left alone.

| argument | type |
|---|---|
| `player` *(optional)* | int |

**Returns:** how many were removed (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_clear_xp_curve()`

Take back your mod's XP curve. Levels no other mod has set go back to a flat 100; a level another mod also set keeps that mod's threshold.

**Returns:** how many of YOUR MOD's entries were removed (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_get_stat_modifier(player, stat, id)`

Read back what your own id currently contributes, so a mod does not have to remember. Only your mod's ids are visible to you.

| argument | type |
|---|---|
| `player` | int |
| `stat` | string, one of: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `AC`, `ATTACK`, `SPEED`, `VISION`, `SNEAK_VISION` |
| `id` | string |

**Returns:** a table/object with add and multiply, or nil

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_xp_threshold(level)`

Read the current threshold. Answers 100 unless a mod said otherwise, so it is also how to read vanilla's number.

| argument | type |
|---|---|
| `level` | int |

**Returns:** what that level costs right now (int)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_grant_xp(player, amount)`

Give a player experience. Crossing the threshold levels them up naturally on the next tick, firing player.on_level_up, and respects any curve set with sam_set_xp_curve.

Nothing granted an arbitrary amount before this: sam_level_up adds whole levels and sam_set_stat("EXP") is an absolute write.

| argument | type |
|---|---|
| `player` | int |
| `amount` | int |

**Returns:** the player's experience afterwards, or nil (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_is_immune(uid, effect)`

Ask before wasting a cast, which is impossible in vanilla.

It answers about the MOD table only. Barony's own immunities are a switch with no way to query it, so a false here does not promise the effect will land.

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** whether a mod has made it immune (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_remove_monster_stat_modifier(uid, id)`

The monster twin of sam_remove_stat_modifier.

| argument | type |
|---|---|
| `uid` | uid |
| `id` | string |

**Returns:** how many stats carried that id (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_remove_stat_modifier(player, id)`

Take back everything your mod contributed under one id, across every stat, leaving other mods' contributions alone.

| argument | type |
|---|---|
| `player` | int |
| `id` | string |

**Returns:** how many stats carried that id (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_set_immunity(player, effect, [on])`

Make a player immune to a named effect: poison, curse, polymorph, anything the game has.

Barony's own immunities are a hardcoded species switch inside setEffect with no table and no way to ask it anything. This is a table your mod owns, checked before that switch runs. Survives floors but not a new run, like the stat modifiers. If two mods make the player immune, it lasts until both turn it off.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `on` *(optional)* | boolean |

**Returns:** true if it took (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_monster_immunity(uid, effect, [on])`

Make one creature immune to a named effect.

Dies with the floor, like the monster stat modifiers and for the same reason. Use sam_set_species_immunity for something permanent. Turning it on is refused for a uid that is not a living monster; use sam_set_immunity for a player.

| argument | type |
|---|---|
| `uid` | uid |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `on` *(optional)* | boolean |

**Returns:** true if it took (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_species_immunity(species, effect, [on])`

Make every creature of a kind immune to an effect, now and later. Skeletons that cannot be poisoned, automatons that cannot be charmed.

Unlike the per-creature form this survives floors, because a species is not a uid.

| argument | type |
|---|---|
| `species` | string, one of: `human`, `rat`, `goblin`, `slime`, `troll`, `bat`, `spider`, `ghoul`, `skeleton`, `scorpion`, `imp`, `crab`, `gnome`, `demon`, `succubus`, `mimic`, `lich`, `minotaur`, `devil`, `shopkeeper`, `kobold`, `scarab`, `crystalgolem`, `incubus`, `vampire`, `shadow`, `cockatrice`, `insectoid`, `goatman`, `automaton`, `lichice`, `lichfire`, `sentrybot`, `spellbot`, `gyrobot`, `dummybot`, `bugbear`, `dryad`, `myconid`, `salamander`, `gremlin`, `revenant_skull`, `minimimic`, `monster_adorcised_weapon`, `flame_elemental`, `hologram`, `moth`, `earth_elemental`, `duck_small` |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `on` *(optional)* | boolean |

**Returns:** true if it took (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_xp_curve(level, threshold)`

How much experience the next level costs. Barony's is a flat 100 at every level (the vanilla scaling is literally commented out beside it in the engine) so every progression mod has had to fake it by writing EXP directly. The XP bar follows the curve, on clients too, and sam_level_up grants what the curve charges.

Level -1 sets the flat value for EVERY level, which is the one-line version of a slower or faster game. Naming a level overrides just that one, so a whole curve is a handful of calls. A threshold under 1 is refused: the engine grants a level on every tick that EXP reaches the threshold, so it would level the player up forever. If two mods set the same level, the most recent one is in force; each mod's entries are its own, so when one clears its curve the other's shows through.

| argument | type |
|---|---|
| `level` | int |
| `threshold` | int |

**Returns:** true if it took (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A curve declared when your mod loads reaches clients on the first floor. The XP bar and a client's own EXP stay correct above 255 on S.A.M clients; a player whose game does not run S.A.M sees EXP modulo 256 on the bar.


## Settings

### `sam_get_setting(id)`

The value one of your settings holds right now on THIS machine: what the player confirmed in Settings, else what your settings file held at load, else the default. Cheap: read it when you need it rather than caching it.

| argument | type |
|---|---|
| `id` | string |

**Returns:** the value in force: a number for a slider or number, a boolean for a toggle, a string for a dropdown or text; nil/undefined for an id this mod never registered

**Multiplayer:** `local`. Answers for the machine running the script. Per machine. The host's slider is the host's; a joiner's slider is the joiner's. A mod that needs one value everywhere reads it on the host and sends it with sam_send_packet.

### `sam_list_settings()`

Everything your mod declared with sam_register_setting and what each one holds now. min and max appear only when declared, step only for a slider, options only for a dropdown. For a debug print or a panel of your own; the game's Settings screen already shows the same rows.

**Returns:** array of { id, type, label, value, default, min?, max?, step?, options? } for this mod's settings, in registration order (array)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_register_setting(id, spec)`

Give your mod its own row in Settings > General, in a MOD SETTINGS section under your mod's name, in both the main menu and the pause menu. A slider needs min and max and takes an optional step (values are snapped to it); a toggle takes a boolean default; a dropdown needs options and defaults to the first one; a number takes an optional min and max; a text holds up to 31 characters and may leave the default out (empty). The default must fit the declaration. The value in force is what the player confirmed in Settings, else what your mod's own settings file holds from an earlier run, else the default: it is read from the file the first time each id is registered per load, so a value survives a restart and survives the mod being unloaded, and it is never in config.json. Call it at top level, next to sam_register_action; registering the same id again refreshes the declaration and keeps the current value when the new declaration still accepts it.

The player's edits are a copy until Confirm: Discard changes nothing and fires nothing, Restore Defaults stages every mod setting's default and Confirm makes it real. Read a value with sam_get_setting when you need it, or listen to mod.on_setting_changed; do not cache it at load. A mod with many settings makes the General tab long (it scrolls).

| argument | type |
|---|---|
| `id` | string |
| `spec` | table, one of: `type: "slider" | "toggle" | "dropdown" | "number" | "text"`, `label: string`, `tip: string (tooltip)`, `default: number | boolean | string`, `min, max: number (slider: required, within +-1e9, at most 1000000 steps apart; number: optional, finite)`, `step: number (slider: 0 = continuous)`, `options: array of strings (dropdown)` |

**Returns:** true if the setting exists now (boolean); false, with the reason in the log, for a bad declaration

**Multiplayer:** `all`. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.

### `sam_set_setting(id, value)`

Change one of your settings from the script: validated against the declaration (a slider is snapped to its step), written to your settings file at once, and announced with mod.on_setting_changed with source "script". Setting the value already in force is true and silent. The Settings screen shows the new value the next time it opens.

If the player has the Settings window open and has moved that same setting, their Confirm wins over your call.

| argument | type |
|---|---|
| `id` | string |
| `value` | number | boolean | string |

**Returns:** true if the value is now in force (boolean); false, with the reason in the log, for an unregistered id, a value of the wrong kind, a slider or number outside its range, a dropdown value that is not one of its options, or a text longer than 31 characters

**Multiplayer:** `local`. Answers for the machine running the script. Changes this machine's value only.


## Sound & music

### `sam_get_music()`

What is playing right now: one of a mod's tracks ("mymod:boss") or a vanilla name ("mines02", "shop").

A vanilla track a mod replaced answers with the VANILLA name, since that is what the game asked for. Works on clients: it reports what this machine is playing.

**Returns:** the track playing on this machine, or nil (string)

**Multiplayer:** `local`. Answers for the machine running the script.

### `sam_list_music()`

The ids sam_play_music and a monster's "music" accept. /sam_music in the console prints the same, plus the vanilla names a replacement can target.

**Returns:** every track a loaded mod declares (table/array)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_list_sounds()`

The ids sam_play_sound accepts. /sam_sounds in the console prints the same; /sam_sounds vanilla <text> searches the game's own.

**Returns:** every sound a loaded mod adds (table/array)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_play_music(track, [fade_seconds], [loop], [persist])`

Take over the music for every player -- a boss fight, a cutscene, a victory sting. track is a file in your mod's music/ folder: "boss" from your own scripts, or "mymod:boss". It plays until sam_stop_music(), or until the floor changes unless persist is true. "game:" and a name plays one of Barony's own tracks: game:herxboss, game:minotaur, game:devil, game:shop, game:mines_combat (new in 3.20.0); /sam_music vanilla in the console lists them all.

fade_seconds defaults to 1.5; 0 cuts straight to it. A track that does not loop hands the music back when it ends, which makes a sting. A monster can have a theme with no script at all (its "music" field), and a script's track outranks it.

| argument | type |
|---|---|
| `track` | string |
| `fade_seconds` *(optional)* | number |
| `loop` *(optional)* | boolean |
| `persist` *(optional)* | boolean |

**Returns:** true if it started (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player hears it, including a player who joins while it plays, and it is dropped when a game ends or a new one starts. "Until the floor changes" really means the floor; it used to last until the area name changed.

### `sam_stop_music()`

Hand the music back. The game crossfades to whatever it would have been playing.

**Returns:** whether a script's track was playing (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_stop_sound(sound)`

Stop every playing copy of one of your sounds, for every player. The way to end a sound declared with "loop": true, which otherwise plays until the floor changes.

| argument | type |
|---|---|
| `sound` | string |

**Returns:** how many copies stopped on this machine (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0. Reaches S.A.M players in order after the play it stops.


## Spells

### `sam_cast_spell(player, spell)`

Immediately FIRE a spell/bolt from a player in the direction they face (free, no mana). Great for 'shoot on block'. Accepts the number sam_get_tome_spell returns, like sam_cast_spell_at and sam_cast_spell_pos. Don't call from an on_spell_cast handler.

| argument | type |
|---|---|
| `player` | int |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |

**Returns:** true if a projectile spawned (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_cast_spell_at(player, target_uid, spell)`

Fire a spell AIMED at an entity (aims the bolt toward it) instead of straight ahead. Free cast, host-only.

| argument | type |
|---|---|
| `player` | int |
| `target_uid` | uid |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |

**Returns:** the missile's uid (int), or nil/undefined

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_cast_spell_pos(player, tile_x, tile_y, spell)`

Fire a spell aimed at a map tile. Free cast, host-only.

| argument | type |
|---|---|
| `player` | int |
| `tile_x` | int |
| `tile_y` | int |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |

**Returns:** the missile's uid (int), or nil/undefined

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_hotbar(player)`

Read what is on a player's hotbar right now. slot is 0 to 9, the numbering a class's starting_items hotbar_slot uses. kind is "spell" or "item". For a spell, name is a mod spell's "namespace:spell" or a vanilla spell's internal name and type is the spell's id; for an item, name is the item's internal name (a mod item's "namespace:item") and type is its item type number. uid is the item's uid. Empty slots are left out. Read only: no script call sets a hotbar slot (the game's own auto-add can still place an item or spell that a script grants, when the player has that option on and a slot is free).

The hotbar is part of the screen of the machine its player plays on, so only a player who plays on this machine can be read: the host gets nil for a remote player, and a joiner gets nil for everyone but themselves. A custom race or class's starting_spells are put on the first free slots when a character is created, after the class layout is applied, The bar is built before game.on_game_start fires on the host and in singleplayer, so it can be read in that event or later. While a character is shapeshifted the game swaps the form's own bar into the slots, so the call returns the form's bar. Only a new game gets the placement: a loaded saved game keeps the bar it was saved with.

| argument | type |
|---|---|
| `player` | int |

**Returns:** an array of { slot, kind, name, type, uid }, one per occupied hotbar slot, or nil/undefined when this machine cannot see that player's bar

**Multiplayer:** `local`. Answers for the machine running the script. Given a player on another machine (`player`), it is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil for a player on another machine, and logs it once for each such player. A seat nobody plays on also returns nil, with nothing logged.

### `sam_get_spells(player)`

List the spells a player currently knows.

| argument | type |
|---|---|
| `player` | int |

**Returns:** array/table of the spells the player knows (a mod's spell as its "namespace:spell", a vanilla one as its internal name), or nil if this machine cannot see that player's spells

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own. A remote player's spells are reported by NAME, so they are right whatever order the mods loaded in.

### `sam_get_tome_spell(uid)`

Which spell a spellbook or a spell tome contains. This is the bridge from an item to the spell functions: pair it with sam_grant_spell to teach whatever a book holds without hardcoding the pairing. Anything that is not a book returns nil.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** the spell id (number), nil if the item teaches no spell, or false when the uid names no item this machine can see

**Multiplayer:** `read`. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns false, not nil, when the uid names no item this machine can see, because nil already means the item teaches no spell. On the host it reads a remote player's items from the copy their game reports.

### `sam_grant_spell(player, spell)`

Teach a player a spell: a vanilla SPELL_ name, a custom "namespace:spell", or the number sam_get_tome_spell returns. player.on_spell_learned fires once, on the host, when the spell is actually learned.

| argument | type |
|---|---|
| `player` | int |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |

**Returns:** true on success (boolean); for a player on another machine, true means the call was sent

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Carried to the player's own machine, where their spell list lives. Works for every player whose game runs S.A.M; a player without S.A.M is refused with a warning. When granting to another player prefer the NAME, because a mod's spell numbers follow mod load order. If their game refuses (the spell is already known), the reason shows in the host's log.

### `sam_monster_cast_spell(uid, spell, [at])`

Make a monster (or a companion) cast a spell along its own facing. Free cast, host-only. With at (new in 3.19.0) it casts at a creature ({ uid }) or a tile ({ x, y }), as a player aims, without turning its body. Spells that need a target or a place (a touch spell, a wall, an area, a summon) need it: without it they do little or nothing.

Barony spares a player's friends from that player's own spells only: a cloud a companion makes (a spore or mycelium bomb) hurts its own party too. Reach is Barony's own for a creature's cast: the spell's distance, at least 4 tiles, plus one, cut short by a wall. A touch spell needs a uid in reach and in sight, and answers false without a word in the log when it is not; anything wrong with the table is false with the reason in the log. Spells cast on a wall (Tunnel, Windgate) are refused. charge does what holding a focus does for a player: a holy one (spell_foci_light_...) helps every friend around the caster, a dark one (spell_foci_dark_...) opens in front of it, up to 4 tiles away. The creature needs no focus in its hand, and its charge does not build up by itself: wait as long as you want it to take.

| argument | type |
|---|---|
| `uid` | uid |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |
| `at` *(optional)* | table (new in 3.19.0), one of: `uid: the creature or thing to cast at`, `x, y: the tile to cast at, instead of uid`, `charge: 1 to 127, for a focus` |

**Returns:** the missile's uid (int), or nil/undefined. With at: the missile's uid, true when the spell went out without a missile, or false when it did not

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_player_knows_spell(player, spell)`

Check whether a player already knows a spell (vanilla or custom).

| argument | type |
|---|---|
| `player` | int |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |

**Returns:** whether the player knows it (boolean), or nil if this machine cannot see that player's spells

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own.

### `sam_remove_spell(player, spell)`

Un-learn a spell. Also takes the spell's item out of the backpack and hotbar (and a vanilla spell's shapeshift twin), and drops it from the selected, hotbar-alternate and quick-cast slots. It happens at the end of the tick, so removing a spell inside a cast or item handler is safe. Until then sam_player_knows_spell still answers true, and a sam_grant_spell of the same spell CANCELS the queued removal -- so "remove the vanilla spell, then grant my own version of it" in one handler leaves the player with the spell rather than with neither. The counterpart to sam_grant_spell.

| argument | type |
|---|---|
| `player` | int |
| `spell` | string, one of: `vanilla SPELL_ name`, `"namespace:spell" (custom)` |

**Returns:** true if the player knew it and it is queued for removal (boolean); for a player on another machine, true means the call was sent

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `player`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Carried to the player's own machine. Works for every player whose game runs S.A.M; a player without S.A.M is refused with a warning.


## Status effects

### `sam_apply_effect(player, effect, ticks, [strength])`

Apply a status effect to a player for N ticks (50 ticks = 1s). Optional strength sets the tier/magnitude for effects that carry one (e.g. GROWTH stacks). Omit it for the plain default. Targets the player, never a monster.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `ticks` | int |
| `strength` *(optional)* | int |

**Returns:** true unless immune/refused (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_clear_effects(player)`

Strip EVERY active status effect from a player at once: buffs and debuffs, vanilla and custom.

| argument | type |
|---|---|
| `player` | int |

**Returns:** how many effects were cleared (int)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.

### `sam_end_transform(player)`

Give a player their own shape back, whatever changed it: sam_transform, a spell or a potion. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** true when the player was in a form and is not any more (boolean); false for a player in their own shape

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_get_effect_duration(player, effect)`

How many ticks of an effect are left (50 = 1s), so a debuff can scale or decay by time remaining.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** remaining ticks (int; 0 if inactive, -1 if permanent; nil on a client)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). A client does not count effect timers (it only knows whether an effect is on), so its call is refused and returns nil rather than a misleading 0.

### `sam_get_effect_strength(player, effect)`

The effect's strength/magnitude for effects that store one (GROWTH tiers, potion STR).

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** strength/tier (int; 0 if inactive)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_get_effects(player)`

Every active effect on a player at once: react to "any debuff" or strip all buffs without polling each effect by name. Names match the effect events in Lua and JavaScript alike: the lowercase vanilla name ("poisoned"), a mod's "namespace:effect" id, or "CUSTOM:<id>" for an unnamed custom slot, so a list from here can be compared directly against an event's effect_name.

Lua used to name vanilla effects in capitals here. A Lua script comparing against "POISONED" must compare against "poisoned" now.

| argument | type |
|---|---|
| `player` | int |

**Returns:** array/table of { name, ticks, strength }

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript). A client does not count effect timers, so the ticks it could give would be wrong; its call is refused.

### `sam_get_form(player)`

Read what a player is turned into right now. Their race is sam_get_race and does not change. (new in 3.20.0)

| argument | type |
|---|---|
| `player` | int |

**Returns:** the creature the player is turned into (string, one of sam_transform's names), or nil in their own shape

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_has_effect(player, effect)`

Check whether a player currently has a status effect.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** whether the effect is active (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_remove_effect(player, effect)`

Clear a status effect from a player.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_effect_duration(player, effect, ticks)`

Retime an ALREADY-ACTIVE effect in place, without re-triggering it. No-op if the effect isn't active (never spawns a fresh one). 50 ticks = 1s.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `ticks` | int |

**Returns:** true if the effect was active and retimed (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_effect_strength(player, effect, strength)`

Change the magnitude/tier of an ALREADY-ACTIVE effect while keeping its remaining duration. strength 1-255.

| argument | type |
|---|---|
| `player` | int |
| `effect` | string, one of: `ASLEEP`, `POISONED`, `STUNNED`, `CONFUSED`, `DRUNK`, `INVISIBLE`, `BLIND`, `GREASY`, `MESSY`, `FAST`, `PARALYZED`, `LEVITATING`, `TELEPATH`, `VOMITING`, `BLEEDING`, `SLOW`, `MAGICRESIST`, `MAGICREFLECT`, `VAMPIRICAURA`, `SHRINE_RED_BUFF`, `SHRINE_GREEN_BUFF`, `SHRINE_BLUE_BUFF`, `HP_REGEN`, `MP_REGEN`, `PACIFY`, `POLYMORPH`, `KNOCKBACK`, `WITHDRAWAL`, `POTION_STR`, `SHAPESHIFT`, `WEBBED`, `FEAR`, `MAGICAMPLIFY`, `DISORIENTED`, `SHADOW_TAGGED`, `TROLLS_BLOOD`, `FLUTTER`, `DASH`, `DISTRACTED_COOLDOWN`, `MIMIC_LOCKED`, `ROOTED`, `NAUSEA_PROTECTION`, `CON_BONUS`, `PWR`, `AGILITY`, `RALLY`, `MARIGOLD`, `ENSEMBLE_FLUTE`, `ENSEMBLE_LYRE`, `ENSEMBLE_DRUM`, `ENSEMBLE_LUTE`, `ENSEMBLE_HORN`, `LIFT`, `GUARD_SPIRIT`, `GUARD_BODY`, `DIVINE_GUARD`, `NIMBLENESS`, `GREATER_MIGHT`, `COUNSEL`, `STURDINESS`, `BLESS_FOOD`, `PINPOINT`, `PENANCE`, `SACRED_PATH`, `DETECT_ENEMY`, `BLOOD_WARD`, `TRUE_BLOOD`, `DIVINE_ZEAL`, `MAXIMISE`, `MINIMISE`, `WEAKNESS`, `INCOHERENCE`, `OVERCHARGE`, `ENVENOM_WEAPON`, `MAGIC_GREASE`, `COMMAND`, `MIMIC_VOID`, `CURSE_FLESH`, `NUMBING_BOLT`, `DELAY_PAIN`, `SEEK_CREATURE`, `TABOO`, `COURAGE`, `COWARDICE`, `SPORES`, `ABUNDANCE`, `GREATER_ABUNDANCE`, `PRESERVE`, `MIST_FORM`, `FORCE_SHIELD`, `LIGHTEN_LOAD`, `ATTRACT_ITEMS`, `RETURN_ITEM`, `DEMESNE_DOOR`, `REFLECTOR_SHIELD`, `DIZZY`, `SPIN`, `CRITICAL_SPELL`, `MAGIC_WELL`, `STATIC`, `ABSORB_MAGIC`, `FLAME_CLOAK`, `DUSTED`, `NOISE_VISIBILITY`, `RATION_SPICY`, `RATION_SOUR`, `RATION_BITTER`, `RATION_HEARTY`, `RATION_HERBAL`, `RATION_SWEET`, `GROWTH`, `THORNS`, `BLADEVINES`, `BASTION_MUSHROOM`, `BASTION_ROOTS`, `FOCI_LIGHT_PEACE`, `FOCI_LIGHT_JUSTICE`, `FOCI_LIGHT_PROVIDENCE`, `FOCI_LIGHT_PURITY`, `FOCI_LIGHT_SANCTUARY`, `STASIS`, `HP_MP_REGEN`, `DISRUPTED`, `FROST`, `MAGICIANS_ARMOR`, `PROJECT_SPIRIT`, `DEFY_FLESH`, `PINPOINT_DAMAGE`, `SALAMANDER_HEART`, `DIVINE_FIRE`, `HEALING_WORD`, `HOLY_FIRE`, `SIGIL`, `SANCTUARY`, `DUCKED` |
| `strength` | int |

**Returns:** true if the effect was active and changed (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_transform(player, creature, [ticks])`

Turn a player into a creature for ticks (50 = 1 second), or until sam_end_transform when ticks is left out. rat, spider, troll and imp play like that creature: its speed, strength and hands, and no equipment. Every other name changes the body and keeps the equipment. A new form replaces the old one. (new in 3.20.0)

Water washes a form off, except rat, spider, troll and imp, as it does in the game. To look like something else, for example a wolf that runs like a rat, call sam_set_player_body as well.

| argument | type |
|---|---|
| `player` | int |
| `creature` | string, one of: `rat`, `spider`, `troll`, `imp`, `human`, `skeleton`, `vampire`, `succubus`, `incubus`, `goatman`, `goblin`, `insectoid`, `automaton`, `gnome`, `gremlin`, `dryad`, `myconid`, `salamander` |
| `ticks` *(optional)* | int |

**Returns:** true on success (boolean); false, with the reason in the log, for a creature that is not in the list or a player who is immune

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player sees the new shape, also one without S.A.M.


## Terrain

### `sam_find_entities(x, y, radiusTiles, [kind])`

Entities of a KIND near a tile. "portal" includes the portals behind the bosses and the last one of the game (new in 3.18.0), which are there but hidden until they open: ask sam_is_visible. This is the gap sam_get_nearby_entities leaves: that one skips anything which is not a monster or a player, so doors, chests, levers, gold and dropped items were invisible to scripts. A kind you spell wrong is logged by name and returns nothing, rather than returning the empty list that looks exactly like "nothing nearby"; each distinct wrong word is reported once. It never returns the engine's shared marker uids (particles, flames, a client's own local effects), so every uid it returns works with the other functions.

| argument | type |
|---|---|
| `x` | int |
| `y` | int |
| `radiusTiles` | number |
| `kind` *(optional)* | string, one of: `any`, `player`, `monster`, `item`, `gold`, `door`, `iron_door`, `chest`, `fountain`, `sink`, `switch`, `gate`, `ladder`, `portal`, `boulder`, `gib`, `other` |

**Returns:** array of uids

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Never returns the engine's shared marker uids (particles, flames, a client's own local effects), so every uid it returns can be used with the other functions. Nor the parts of the first-person view, a player's hands and held things (new in 3.18.0). Each machine answers from its own copy, which on a client can lag the host.

### `sam_get_container_items(uid)`

What is inside a chest, or what a creature is carrying. For a creature, sam_monster_get_inventory also tells worn gear from pockets and gives each item's uid.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** array of tables { type, name, count, status, beatitude, identified } or nil

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_light_at(x, y, [player])`

How lit a tile is, computed exactly the way the engine computes it, so the number you get back is the number monster vision thresholds on rather than an approximation of it. Barony keeps one SHARED lightmap holding light that is there for everyone (a wall torch, a lit room) plus one per camera that also holds that player's own glow. This reads the shared one by default, because that is the one the AI reads. Pass a player index if you want what that player's screen actually shows instead.

| argument | type |
|---|---|
| `x` | int |
| `y` | int |
| `player` *(optional)* | int |

**Returns:** a light level from 0 to 255 (number)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. The shared lightmap the monster AI reads exists only on the host, so a client's call is refused with a warning. It answers with nothing at all rather than 0, because 0 is a real light level: pitch darkness.

### `sam_get_room(x, y, [most_tiles])`

The room a place is in: its size, its doors, its openings and every tile you can stand on. For anything that happens room by room: lock the doors and start a fight, fill a room with monsters, put the camera in its middle. (new in 3.20.0)

Barony's caves have no rooms, so there a "room" ends where it narrows to one tile, and closed is false for a big open cavern.

| argument | type |
|---|---|
| `x` | number |
| `y` | number |
| `most_tiles` *(optional)* | int (1 to 4096, default 400) |

**Returns:** a table/object with x1, y1, x2, y2 (its corners, in tiles), tiles (how many), closed (false when it is bigger than most_tiles), doors (a list of { x, y, uid, open }), gaps (a list of { x, y } where it goes on through an opening one tile wide) and floor (a list of { x, y }), or nil/null where there is no room: in a wall, a doorway or a passage one tile wide

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_tile(x, y)`

Read one map tile. Liquid comes from the FLOOR tile, and the engine decides which tiles are liquid from their image filename, so a mod's own tile named "...lava..." reports as lava here too.

| argument | type |
|---|---|
| `x` | int |
| `y` | int |

**Returns:** table { wall, floor, ceiling, solid, water, lava, walkable } or nil for a tile off the map

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_is_spawnable(x, y)`

Is this a sane place to put something: in bounds, not inside a wall, not lava. Check before spawning instead of dropping a monster into rock.

| argument | type |
|---|---|
| `x` | int |
| `y` | int |

**Returns:** boolean

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_is_tile_diggable(x, y)`

Whether the map's rules allow digging here: it returns false for water and lava, the Hell and fortress edges, and any tile marked no-dig. It does NOT check that there is a wall to dig, so it is true on ordinary open floor too. Pair it with sam_get_tile if you need something solid to be there. Out-of-bounds coordinates return false rather than reading past the map.

| argument | type |
|---|---|
| `x` | int (tile) |
| `y` | int (tile) |

**Returns:** true if this tile's terrain permits digging (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_line_of_sight(x1, y1, x2, y2, [blockedByEntities])`

Can a straight line get from A to B? This is the engine's own trace, so it agrees with what is drawn, unlike plain distance, which sees through solid rock.

| argument | type |
|---|---|
| `x1` | int |
| `y1` | int |
| `x2` | int |
| `y2` | int |
| `blockedByEntities` *(optional)* | boolean |

**Returns:** visible, blockedX, blockedY (blocked coords are -1 when visible)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_set_tile(x, y, layer, tileId)`

Write one map tile: dig a passage, wall something in, flood a room. Refuses out of bounds rather than corrupting the map array. Check sam_tiles_connected afterwards if the edit could seal the exit.

| argument | type |
|---|---|
| `x` | int |
| `y` | int |
| `layer` | int (0=floor, 1=wall, 2=ceiling) |
| `tileId` | int |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Edits reach every S.A.M player in the order they were made, including a player who finishes loading late. A player whose game does not run S.A.M sees only dug walls (a wall set to 0), not placed walls or floor and ceiling changes. Tile ids only mean the same tile when every player has the same mods.

### `sam_tile_id(name)`

The number sam_set_tile takes and sam_get_tile gives, for a wall, floor or ceiling you know by name. (new in 3.19.0)

Ask again each time the game starts instead of writing the number down: a mod's tiles come after the game's own, so their numbers depend on which mods are loaded.

| argument | type |
|---|---|
| `name` | string, one of: `"namespace:tile" (one of a mod's "tiles")`, `a tile of the game by its file name, e.g. "GrayBrick" for images/tiles/GrayBrick.png` |

**Returns:** the tile's number (int), or nil/undefined if there is no such tile

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_tiles_connected(x1, y1, x2, y2, [flying], [barred])`

Can something WALK (or fly) from A to B at all? The softlock check: after a mod edits terrain, ask whether the exit is still reachable before committing. With barred true, a shut gate and a locked iron door are in the way too, so it answers whether a player can get there right now (new in 3.20.0).

| argument | type |
|---|---|
| `x1` | int |
| `y1` | int |
| `x2` | int |
| `y2` | int |
| `flying` *(optional)* | boolean |
| `barred` *(optional)* | boolean |

**Returns:** boolean

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Answers correctly on a client after the host changes terrain.


## Timers

### `sam_cancel_timer(id)`

Cancel a pending timer by id (for the calling mod).

| argument | type |
|---|---|
| `id` | string |

**Returns:** nothing

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_set_repeating_timer(id, interval_ticks, callback)`

Run `callback` (a function) every interval_ticks until cancelled.

| argument | type |
|---|---|
| `id` | string |
| `interval_ticks` | int |
| `callback` | any |

**Returns:** nothing

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Timers run on the host only. Every machine drops all timers when a run starts, so set them from game.on_game_start or later, never from top-level script code. A timer callback is not an event: a screen call inside it with no player shows on the host's screen.

### `sam_set_timer(id, delay_ticks, callback)`

Run `callback` (a function) once after delay_ticks (50/sec). Replaces any timer with the same id.

| argument | type |
|---|---|
| `id` | string |
| `delay_ticks` | int |
| `callback` | any |

**Returns:** nothing

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Timers run on the host only. Every machine drops all timers when a run starts, so set them from game.on_game_start or later, never from top-level script code. A timer callback is not an event: a screen call inside it with no player shows on the host's screen, so keep the player in a local and pass it.


## Truth

### `sam_get_ac(uid)`

Armor class as the damage formula sees it, gear included.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** number

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_effective_stat(uid, stat)`

A stat as the game actually uses it (gear, effects and curses folded in) rather than the raw number on the sheet.

| argument | type |
|---|---|
| `uid` | uid |
| `stat` | string, one of: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `HP`, `MAXHP`, `MP`, `MAXMP`, `GOLD`, `HUNGER`, `LEVEL`, `LVL`, `EXP` |

**Returns:** number

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`uid`), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_flag(flag)`

Read a lobby setting the host chose at game start. Lets a mod adapt to the run it is actually in: skip a hunger mechanic when hunger is off, or scale difficulty when hardcore is on.

| argument | type |
|---|---|
| `flag` | string, one of: `cheats`, `friendlyfire`, `minotaurs`, `hunger`, `traps`, `hardcore`, `classic`, `keep_inventory`, `lifesaving`, `assist_items` |

**Returns:** true or false, or nil if the flag name is unknown (the valid list is logged)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_monster_name(uid)`

For a mod's custom monster this is the variant name it was given ("Rathalos"). A plain vanilla creature carries an empty variant name, so this falls back to the species name and never hands a script an empty string. DISPLAY only: a named creature answers with its own epithet (a shopkeeper is "Adrian"), and no call takes that back. To clone or patch what you are looking at, use sam_get_monster_type, which returns the species name that sam_spawn_monster and sam_patch_monster accept.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the creature's DISPLAY name (string; nil if not a creature)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_monster_type(uid)`

Identify a creature by name instead of the raw integer in an event payload. NOTE this is the BASE type: a custom monster is a variant of a vanilla species, so a mod's "Rathalos" built on a bat answers "bat". Use sam_get_monster_name for the variant's own name, or sam_monster_has_trait to tell modded creatures apart.

| argument | type |
|---|---|
| `uid` | uid |

**Returns:** the species name, e.g. "skeleton" (string; nil if not a creature)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_get_seed()`

Read the seed identifying this run. Pair it with sam_random when you want per-run variety.

**Returns:** the run's unique game key (number)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_skill(uid, skill, [effective])`

A proficiency rank. Accepts both spellings: "PRO_SWORD" (the class schema) and "sword" (what player.on_proficiency_increased hands you). effective (default true) includes the equipment bonus the game actually uses; pass false for the raw trained rank. Ranks were completely unreadable before this, even though the framework has always fired the event.

| argument | type |
|---|---|
| `uid` | uid |
| `skill` | string |
| `effective` *(optional)* | boolean |

**Returns:** a proficiency rank from 0 to 100 (number)

**Multiplayer:** `read`. The host can read every creature; a client can read only its own player's uid (`uid`), and anything else is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_is_enemy(uid_a, uid_b)`

Would these two fight? The engine's own allegiance answer, so charm, race and faction are all accounted for.

| argument | type |
|---|---|
| `uid_a` | uid |
| `uid_b` | uid |

**Returns:** boolean

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_is_friend(uid_a, uid_b)`

The other side of sam_is_enemy: allies, followers and charmed creatures.

| argument | type |
|---|---|
| `uid_a` | uid |
| `uid_b` | uid |

**Returns:** boolean

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_is_ghost(player)`

Whether a dead player is walking around as a ghost. Worth checking before granting items or applying effects, since a ghost is not an ordinary player.

| argument | type |
|---|---|
| `player` | int |

**Returns:** true if that player is currently a ghost (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_is_spirit_ghost(player)`

The stricter ghost test: a spirit ghost specifically, rather than any ghost state.

| argument | type |
|---|---|
| `player` | int |

**Returns:** true if that player is a spirit ghost (boolean)

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_monster_has_trait(uid, trait)`

Reads back what the mod declared in JSON. Without this a mod can SAY a monster is undead and the engine agrees, but the mod's own script cannot ask, so a "bonus vs undead" rule had no way to test for undead. False for every vanilla monster, so it is a no-op without a mod.

| argument | type |
|---|---|
| `uid` | uid |
| `trait` | string |

**Returns:** boolean

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript.

### `sam_random(stream, min, max)`

Deterministic random drawn from a named stream owned by your mod. The same run seed, the same stream and the same order of calls give the same number, which ordinary random() cannot promise.

| argument | type |
|---|---|
| `stream` | string (any name; each stream is independent) |
| `min` | int |
| `max` | int |

**Returns:** an integer in [min, max]

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.

### `sam_random_chance(stream, percent)`

Rolls a percentage chance. 0 or less is always false and 100 or more is always true, so you never have to clamp. Drawn from one of your mod's named streams, so the same run and the same call order give the same rolls.

| argument | type |
|---|---|
| `stream` | string |
| `percent` | number (0 to 100) |

**Returns:** true or false

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, `undefined` in JavaScript. Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.

### `sam_random_float(stream)`

A deterministic fraction from one of your mod's named streams. The same run, the same stream and the same call order give the same number.

| argument | type |
|---|---|
| `stream` | string (any name; each stream is independent) |

**Returns:** a number from 0.0 to 1.0

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.

### `sam_random_from_list(stream, list)`

Picks one entry at random, deterministically. Note that Lua lists start at 1 and JavaScript arrays start at 0; each version follows its own language, so the same list gives the same element in both.

| argument | type |
|---|---|
| `stream` | string |
| `list` | table/array |

**Returns:** one element, or nil for an empty list

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.

### `sam_random_weighted(stream, weights)`

Picks a key with probability proportional to its weight, for loot tables and spawn tables. Weights need not add up to anything in particular, and a weight of zero or less can never come up. Number keys count by their text in Lua and JavaScript alike ({[1]=5} and {1:5} both mean the key "1"), and the key comes back as a string.

| argument | type |
|---|---|
| `stream` | string |
| `weights` | table/object of key to weight |

**Returns:** one key, or nil if no weight is positive

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.


## World

### `sam_apply_force(uid, force, angle, [ticks])`

Shove an entity, using the engine's own knockback. The angle is a Barony yaw in radians, the same number sam_get_facing gives you, so away-from-you is atan2(theirY - myY, theirX - myX). This is deliberately not a raw velocity write: both act functions throw velocity away unless the knockback effect is active, and a player takes the impulse in a completely different field from a monster, so a hand-written version does nothing at all to the two targets you would actually aim it at. It pulls as well as it pushes (new in 3.18.0): before, a creature on its way to you could not be moved your way any faster than it walks. The optional ticks is how long the stagger lasts and defaults to 30, which is what the engine uses. Force is capped at 7 because a single step bigger than that can jump clean over a wall instead of hitting it. Returns false, with a logged reason, for a creature that refuses knockback outright: liches, minotaurs, the devil and shopkeepers are immune, and the engine's own knockback does nothing to them either. It also returns false for anything whose behaviour never reads velocity at all, which includes the decorative portals sam_spawn_portal creates: use sam_move_entity on those. The angle is wrapped into 0 to 2 pi for you, because the network carries it as a fixed-point number that overflows past about 128 radians.

| argument | type |
|---|---|
| `uid` | int |
| `force` | number (0.6 is an arrow hit, 1.4 a strong one, 7 the ceiling) |
| `angle` | number (radians, same as sam_get_facing) |
| `ticks` *(optional)* | int |

**Returns:** true if something will act on the shove (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A resting gold bag moves too (it used to do nothing on any machine), and a shoved item or bag slides on every player's screen and ends where the host's copy comes to rest.

### `sam_can_stand(uid, tile_x, tile_y)`

Ask whether THIS entity could stand on that tile. Different from sam_is_spawnable, which only reads the map and cannot see other entities or the asker's own collision profile: levitation, body size and the pass-through set all change the answer. Check with this before sam_set_position instead of dropping a monster inside a wall. True is necessary but not sufficient for a player teleport, which applies extra rules of its own (no teleporting on the minotaur levels, and MFLAG_DISABLETELEPORT maps).

| argument | type |
|---|---|
| `uid` | int |
| `tile_x` | int |
| `tile_y` | int |

**Returns:** true if that entity would fit at that tile (boolean); false if it is blocked, or the tile is off the map, or the uid is gone; nil on a client

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). The entity grid this test reads exists only on the host, so a client's call is refused with a warning and returns nil ("cannot answer here") rather than a confident false.

### `sam_companion_punch(uid)`

Make a companion THRUST forward for a few ticks: the punch motion. Call it repeatedly on a fast repeating timer (e.g. every 3 ticks) during an ability to read as a continuous ORA-ORA flurry. Purely visual on the companion itself; combine with sam_cast_spell (forward projectile + real damage) and/or sam_get_nearby_entities + sam_deal_damage for the hits.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true if uid is a live companion (boolean); false otherwise

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The lunge is animated on every S.A.M player's machine.

### `sam_get_exit_position()`

Where the ladder or portal off this floor is, found the same way the game's own dowsing does it. The portals behind the bosses and the last one of the game count as well, once they have opened (new in 3.18.0). In JavaScript this returns an array.

**Returns:** tile x, y of the way onward, or nil if none was found

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_inventory(player)`

List a player's inventory. Use each item's uid with the item functions and sam_remove_item. name is the vanilla internal name, or a mod item's own "namespace:item" id (in Lua and JavaScript alike), so it can be told apart from other mod items and fed back into sam_grant_item. equipped is true only for the exact item being worn, so a spare identical ring in the bag does not count; it agrees with sam_is_item_equipped.

| argument | type |
|---|---|
| `player` | int |

**Returns:** a list of items, each { uid, type, name, count, beatitude, status, identified, equipped, appearance (new in 3.16.0) }; empty for an invalid player; nil if this machine cannot see that player's backpack

**Multiplayer:** `read`. The host can read every player; a client can read only its own player (`player`), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own. The uids a remote player's list gives you work with every item function: readers answer from the host's copy, writers are carried to that player's machine. A remote player's item crosses as a type NUMBER, and a mod's item numbers follow the order that machine's mods loaded, so the host names it from its own table: right when both machines load the same mods in the same order, wrong otherwise. An item whose type this host has no definition for is left out of that player's list entirely rather than guessed at.

### `sam_get_map_flags()`

The rules this particular map sets. Worth checking before a mod grants levitation or teleports someone, because a map that forbids it will simply undo your effect and the player will not know why.

**Returns:** a table/object of booleans (no_digging, no_teleport, no_levitation, no_opening, no_messages, no_hunger, gen_adjacent) plus perimeter_gap, which is a tile count

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_map_seed()`

The per-floor generation seed, which is the same number on the host and on every client because a client rebuilds the floor from it. Distinct from sam_get_seed, which identifies the whole run.

**Returns:** the seed this floor was generated from (number)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_playable_bounds()`

The rectangle the level generator is actually allowed to use, which excludes the perimeter gap some maps reserve. A spawner that ignores this can place things inside the outer wall. In JavaScript this returns an array.

**Returns:** x1, y1, x2, y2 in tiles, upper bounds exclusive

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_player_uid(player)`

Get a player's entity uid, so the uid-based world-ops (get/set position) can act on that player's body.

| argument | type |
|---|---|
| `player` | int |

**Returns:** the player's entity uid (int), or nil/undefined if not in-game

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_get_position(uid)`

Read any entity's map-tile position (player, monster or ground item). Get a player's uid with sam_get_player_uid.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** tile x, tile y (two values in Lua; an [x, y] array in JS), or nil/undefined if the uid is gone

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.

### `sam_is_damage_immune(uid)`

Whether a script has made this entity immune to damage with sam_set_damage_immune.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true or false (boolean); nil on a client

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). The immunity set exists only on the host, so a client's call returns nil rather than a confident false.

### `sam_is_dark_level()`

Whether this floor is one of the unlit ones.

**Returns:** true on a dark floor (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_move_entity(uid, dx, dy)`

Nudge an entity by a relative distance, sliding along whatever it runs into rather than stopping dead or passing through. The answer is the distance it MANAGED, so 0 means something is right there and 0.3 out of a requested 2 means it hit a corner: a plain true or false would have hidden the difference. Distances are in tiles, like every other spatial call here, and a long move is walked in short steps so it cannot skip over a wall: the engine's collision test only looks at where you land, not at the path, so a single two-tile step used to step clean over a one-tile wall and report the whole distance as clear. A ground item or gold bag is woken, so it settles exactly like a dropped item (drops to the floor, falls into a pit, floats on water), in singleplayer too. Use sam_set_position to teleport, or sam_apply_force to shove.

| argument | type |
|---|---|
| `uid` | int |
| `dx` | number (tiles, can be fractional) |
| `dy` | number (tiles, can be fractional) |

**Returns:** how far it actually moved, in tiles (number), or nil/undefined if the uid is refused

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). On a connected player it really moves them: their own machine applies the move through its own collision, and the returned distance is what the host computed. A player whose game does not run S.A.M is corrected with the engine's own position packet, which can occasionally be lost. A ground item or gold bag moves for every player. Moving a prop Barony never updates on a client (a gate, a torch) reaches players who run S.A.M; a player without S.A.M keeps seeing the old spot, and the log says so once.

### `sam_remove_entity(uid)`

Remove a non-player world entity by uid: a sam_spawn_portal marker, a spawned monster, a companion, a ground item, etc. Refuses players (use the normal death/teleport paths for those). Frees any light the entity owned, and closes the chest UI first if it is a chest somebody has open. A follower is also taken off its leader's follower list and ally HUD, on the leader's own machine too. The removal is QUEUED and happens on the next frame, so the uid still resolves for the rest of the current event. That is deliberate: your handler was called from inside the engine, which is still holding a pointer to that entity, so freeing it immediately corrupted memory.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true on success (boolean); false for an unknown uid or a player

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Removing a follower also takes it out of its leader's follower list and ally HUD, on the leader's own machine too.

### `sam_remove_item(item_uid)`

Remove a whole item stack from a player's inventory by its uid (from sam_get_inventory). Refuses an equipped item; unequip it first. The removal is queued and happens at the end of the tick, so it is safe inside an item event.

| argument | type |
|---|---|
| `item_uid` | int |

**Returns:** true on success (boolean); false if the item is missing or currently equipped

**Multiplayer:** `owner`. The state lives on the player's own machine: on the host, a call about a player on another machine (named by `item_uid`) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.

### `sam_set_chest_stash(chest_uid, [on], [name])`

Turn an existing chest into permanent storage. Its contents then live in the player's savegame instead of on the floor, surviving descending, dying later, quitting and loading. This is the game's own void-chest storage, so the window, the networking and the save round-trip are all vanilla. Every stash with the same name shares one set of contents, and so does every stash without a name; each name is a stash of its own, for all mods together, so begin it with your mod's namespace. The chest window holds 12 stacks. For more room make pages: call this again with another name while the chest is open, and the window shows that stash. Converting a chest that already holds loot hides that loot until you turn the stash back off; prefer converting an empty one. (name: new in 3.20.0)

Two players cannot have the same stash open at once. A named stash belongs to the run: the host's savegame keeps it, and a new character starts with empty ones.

| argument | type |
|---|---|
| `chest_uid` | int (from sam_find_entities with kind "chest", or the on_chest_opened event) |
| `on` *(optional)* | boolean (optional, default true) |
| `name` *(optional)* | string (up to 64 characters) |

**Returns:** true if the chest was converted (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_damage_immune(uid, on)`

Make a player or a monster stop taking damage, or let them take damage again. It works at the one place every point of damage to a CREATURE is applied, right beside the engine's own invulnerabilities, so for a creature nothing gets through by another route. Anything else is refused and the refusal says why: chests, doors, furniture and breakable decorations do not have health in that sense, they carry their own separate pools that a hit decrements directly, and no immunity here could reach them. The hit still lands, the sound still plays and the knockback still happens; only the loss of health is stopped, which is what invulnerable means everywhere else in Barony. You could already do this from an on_before_damage handler, and still can; this costs nothing per hit and needs no bookkeeping. It is session state: never saved, and cleared on every floor and at the start of a run, because entity uids restart from 1 on each level and a leftover entry would hand your boss's invulnerability to a rat downstairs.

| argument | type |
|---|---|
| `uid` | int |
| `on` | boolean |

**Returns:** true on success (boolean); false for anything that is not a player or a monster

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_glow(uid, opts)`

Make anything glow: a shot, a monster, a player, something your script placed. light = one of the game's own lights, by its name in data/lights.json (magic_blue, magic_red, magic_green, player_torch and others): it follows the thing around. sparks = ticks between two sparks behind it (1 is a thick trail, 20 a slow one, 0 none). The sparks are small copies of the thing itself; spark = the name of one of your models makes them look like that instead, which a glowing monster wants. bright = false lets a dark room darken it (by default it does not). Calling it again replaces the glow. (new in 3.18.0)

A light costs more than a spark. Give one to the first few shots of a volley, not to all forty.

| argument | type |
|---|---|
| `uid` | int |
| `opts` | table/object, or nil to take it away: { light, sparks, spark, bright } |

**Returns:** true on success (boolean); false, with the reason in the log, for a uid that names nothing or a light the game does not have

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player sees it. Each machine makes the light and the sparks itself, so nothing is sent while it glows.

### `sam_set_map_flag(flag, [on])`

Set one of this floor's own rules, the ones a map is given in the level editor and sam_get_map_flags reads: no_digging (walls cannot be dug or broken), no_teleport, no_levitation, no_opening (locks cannot be opened by magic), no_messages (the messages a player gets on arriving) and no_hunger (nobody gets hungrier here). It holds until the party leaves; the next floor has its own rules. A safe town is no_digging and no_hunger. (new in 3.17.0)

| argument | type |
|---|---|
| `flag` | string, one of: `no_digging`, `no_teleport`, `no_levitation`, `no_opening`, `no_messages`, `no_hunger` |
| `on` *(optional)* | bool (default true) |

**Returns:** true when the rule was set (boolean); false for a name that is not one of these

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every machine is told, late joiners as well.

### `sam_set_on_fire(uid, [on])`

Set something alight, or put it out with sam_set_on_fire(uid, false). The answer is whether it is burning NOW, which is deliberately not what the engine's own function returns: that one answers false for an entity that was already on fire, so a script retrying on false would retry for ever. Two things stop a fire starting and each logs its reason. An entity that is not BURNABLE will never light (turn the flag on with sam_set_entity_flag first), and skeletons, automatons, anyone in a machinist apron and anyone wearing an amulet of burning resistance are immune. One thing to know about props: the burn timer only runs for players and monsters, so a chest or a decoration you light stays lit for the rest of the level and hurts nothing. That is useful for a brazier, and the second argument is how you undo it.

| argument | type |
|---|---|
| `uid` | int |
| `on` *(optional)* | boolean (optional, defaults to true) |

**Returns:** true if the entity is on fire once the call finishes (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_set_position(uid, tile_x, tile_y)`

Move an entity to a map tile. Players go through the safe teleport path and cannot tunnel into walls; everything else is relocated and re-broadcast to clients. Anything that is not a player is placed where you asked even when the tile is blocked, because putting a decoration inside a wall alcove is a real thing mods do, but you get a logged warning: a monster dropped into a wall is stuck there for good. Call sam_can_stand first when the answer matters. A shared engine marker uid (0 or a negative number) and a limb uid are both refused with a reason.

| argument | type |
|---|---|
| `uid` | int |
| `tile_x` | int |
| `tile_y` | int |

**Returns:** true on success (boolean); false if refused (out of bounds, or a player teleport blocked by a wall)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Items, gold bags and pinned props reach every player that can be told: S.A.M players see props Barony never updates on a client (a gate, a torch) move too, while a player without S.A.M keeps seeing the old spot and the log says so once. A teleported player on another machine does not snap back. A ground item or a bag of gold that has already come to REST stays at rest: it is placed exactly where you ask -- in mid-air, over a pit, inside a wall alcove -- and it does not fall, in any mode. Use sam_apply_force when you want it to fall or slide; that call wakes the item on purpose. An item still in flight is simply moved mid-fall and lands where it lands.

### `sam_spawn_chest(tile_x, tile_y, [opts])`

Put a chest on a tile. It is empty unless loot is true, which fills it as the game fills the chests of this floor. locked makes it need a key or a lockpick; facing turns it, in radians, as in sam_set_facing. Fill it yourself with sam_add_item_to_container, or make it a stash that is kept in the savegame with sam_set_chest_stash. (new in 3.20.0)

A tile with a wall, without a floor, or with somebody or something on it is refused. It stays on this floor: a town that is entered again needs it again.

| argument | type |
|---|---|
| `tile_x` | int |
| `tile_y` | int |
| `opts` *(optional)* | table/object { loot, locked, facing } |

**Returns:** the chest's uid (int), or nil/null with the reason in the log

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it and can open it. A player whose game does not run S.A.M sees it and cannot.

### `sam_spawn_companion(player, model_id, [scale])`

Spawn a floating COMPANION (a JoJo-style "Stand" / familiar) that renders one of your custom .vox models and trails the player a short distance behind, with a gentle hover. Follows the player every frame and faces where they face. The optional scale (default 1.0) sizes the model; it is clamped to 1.99 with a warning, the most the network can carry. Drive the punch motion with sam_companion_punch, and clear it with sam_remove_entity. It's a decorative follower (PASSABLE, no AI, does no damage on its own; pair it with sam_cast_spell / sam_deal_damage for the actual attack). Re-spawn it on each new floor (entities are cleared on descent).

| argument | type |
|---|---|
| `player` | int |
| `model_id` | string, one of: `a registered custom model id, e.g. "mymod:star_platinum"` |
| `scale` *(optional)* | number |

**Returns:** the new companion's entity uid (int), or nil/undefined (bad player / unregistered model / on a client)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every S.A.M player sees it follow and animate. A player whose game does not run S.A.M cannot draw a companion's mod model at all.

### `sam_spawn_exit(tile_x, tile_y, [opts])`

Put a way off this floor on a tile. Players use it as they use the game's own: look at it and hold Use, and the party goes. look is "trapdoor" (the default, the ordinary way down), "portal", "dark_portal" or "gold_portal". label is what the prompt over it says (up to 60 characters), for example "Go to town"; left out, the game's own words. Where it leads: map is a map by name, as in sam_travel_to_map; floor is a floor number; both together are that map as that floor; neither is the next floor. seed asks for a certain layout, as in sam_travel_to_level. A map or a look that does not exist is refused here, not when somebody walks over to it. It is removed with sam_remove_entity, and it does not outlive the floor: make it again in game.on_level_entered. sam_find_entities lists it under "portal", as it now does the portals placed in the level editor. (new in 3.17.0)

Barony's way off a floor needs Use HELD, not tapped, so nobody leaves by accident; a test that presses Use must hold it (sam_press_input(0, "Use", 70)).

| argument | type |
|---|---|
| `tile_x` | int |
| `tile_y` | int |
| `opts` *(optional)* | table/object { look, label, map, floor, secret, seed } |

**Returns:** the exit's uid (int), or nil/null with the reason in the log

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it, its label and its look, and any of them can use it. A player whose game does not run S.A.M sees no label.

### `sam_spawn_monster(tile_x, tile_y, monster_name, [shop_type])`

Summon a monster at a map tile. "shopkeeper" makes a working shop; the optional shop_type (0-14) picks the store kind.

The game lets some creatures spawn asleep: one goblin in eight, one shopkeeper in twenty, for half a minute or longer. A sleeping shopkeeper does not trade. When it has to be awake, call sam_remove_monster_effect(uid, "ASLEEP") a few ticks later.

| argument | type |
|---|---|
| `tile_x` | int |
| `tile_y` | int |
| `monster_name` | string, one of: `vanilla monster name, e.g. "skeleton", "shopkeeper"` |
| `shop_type` *(optional)* | int |

**Returns:** the new monster's uid (int), or nil/undefined if the name is unknown or the tile is blocked

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).

### `sam_spawn_portal(tile_x, tile_y)`

Spawn a purely DECORATIVE portal (the swirling vortex) at a map tile: it animates and glows but is never interactive and never sends anyone to the next floor. Walkable, so a player can stand on it. Returns the uid so you can move it (sam_set_position) or clear it (sam_remove_entity), e.g. a portal-gun marker. In JavaScript both tile arguments are required.

| argument | type |
|---|---|
| `tile_x` | int |
| `tile_y` | int |

**Returns:** the new portal's entity uid (int), or nil/undefined if the tile is out of bounds

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it (it used to show on the host only).

### `sam_travel_to_level(floor, [opts])`

Send the party to any floor, including BACK UP, which the game otherwise never does: a ladder only ever counts upward, so before this no hub, home base or shop you walk back to was possible. The trip is deferred exactly as a ladder defers it, so it is safe to call from inside an event handler. Refused, with a logged reason, on a client, while another level change is already under way, or before a game has started. Nothing on the old floor is preserved: put anything that must survive in a stash chest or in sam_world_save. A floor is made anew every time, with new rooms (the same ones when the run was started from a seed), unless you ask for the layout it had: read sam_get_map_seed() while you are there, keep it, and pass it as opts.seed to come back to the same rooms (new in 3.17.0). Floor 0 and the floor the party is already on work online too (new in 3.17.0). The game has no floors of its own past 35: a number past them needs sam_travel_to_map, which takes any map as any floor (examples/EndlessMode). opts.secret follows one rule in both runtimes: in Lua, { secret = 0 } means not secret, as in JavaScript.

| argument | type |
|---|---|
| `floor` | int (absolute floor number, 0-250; up to 100 before 3.18.0) |
| `opts` *(optional)* | table/object (optional): { secret = true } reads the floor from the secret levels list; { seed = n } asks for a certain layout |

**Returns:** true if the trip was accepted (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The engine's periodic level-change reminder is held back while a change is pending, so a player cannot be sent to the wrong floor. In Lua, opts.secret = 0 now means not secret, as it does in JavaScript.

### `sam_travel_to_map(map, [opts])`

Send the party to a map BY NAME: a town, a boss arena, a dungeon of your own, or one of the game's own maps. The file is maps/<name>.lmp in your mod or in the game; when maps/<name>00.lmp exists as well it is a set of rooms and a floor is generated from it. No levels.txt entry is needed. floor is the floor NUMBER the party is on while it is there, which decides what monsters, loot and shops are like; left out, the number stays as it is. The way off that map leads to that number plus one unless your mod says otherwise (sam_spawn_exit, player.on_before_exit). The map's name is remembered in the savegame, so a run saved in your town continues in your town; without the mod, that save starts on the ordinary floor of the same number. sam_get_level_info().map is the name while you are there. (new in 3.17.0)

As with every trip, nothing on the floor left behind is kept, and coming back makes the map anew: keep what must last in sam_world_save or a stash chest, and put your people and exits out again in game.on_level_entered. Barony counts no Steam achievements on a map a mod supplies.

| argument | type |
|---|---|
| `map` | string (a file in maps/, without .lmp) |
| `opts` *(optional)* | table/object { floor: int 0-250, secret: bool, seed: int } |

**Returns:** true if the trip was accepted (boolean); false, with the reason in the log

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Everybody travels. A joiner loads the map from its own copy of the mod, so the mod must be on every machine, as it must for any map or model.


## Your own logic

### `sam_attach_behavior(uid, behavior)`

Attach one of your registered behaviours to a live monster. It runs AFTER vanilla AI each frame rather than replacing it, so the creature still fights and paths normally and your code layers on top.

| argument | type |
|---|---|
| `uid` | int |
| `behavior` | string (a name you passed to sam_register_behavior) |

**Returns:** true on success (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_detach_behavior(uid)`

Remove whatever behaviour a script attached to this entity. Safe on a uid that has none.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** true (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.

### `sam_get_entity_facing(uid)`

Read which way an entity is pointing. sam_get_facing takes a PLAYER index and reads where that player looks; this takes an entity uid, which is what a behaviour is handed. Feed it straight to sam_spawn_projectile to fire where the thing is aiming. Always in [0, 2π): an entity whose raw yaw was negative used to read as nil.

| argument | type |
|---|---|
| `uid` | int |

**Returns:** the facing in radians in [0, 2π) (number), or nil/undefined for an unknown uid

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy of the entity. On a client it can lag the host, and a flag the host clears without telling clients can stay set there. Read on the host when the answer matters.

### `sam_look_at(uid, target_uid)`

Turn one entity to face another. This is the one a turret wants: it does the trigonometry so you do not have to. Because your behaviour owns the entity, the engine has no opinion about which way it points; you do. Refuses to turn a PLAYER: their facing belongs to whoever is holding the mouse, and a script fighting their input every frame would feel broken.

| argument | type |
|---|---|
| `uid` | int (the entity to turn) |
| `target_uid` | int (what to face) |

**Returns:** true if it turned (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A spawned entity turns smoothly on every player's screen; a pinned prop turns for S.A.M players.

### `sam_register_behavior(name, fn)`

Give a name to a function that will BE an entity's brain. Barony runs every entity through a function pointer once per frame; this puts yours behind one. Your function is called with the entity's uid, once per frame, for every entity you spawned with that behaviour, and everything else in this reference is available inside it, so it can look around, move, shoot, damage, or open a window. Nothing about what it does comes from a list. Register at the top of your script rather than inside a handler, so the name exists before you spawn anything with it. Registering the same name twice replaces the function, and entities already in the world follow the new code. Behaviours are dropped when mods reload.

| argument | type |
|---|---|
| `name` | string ("behaviour", or "namespace:behaviour") |
| `fn` | function(uid) |

**Returns:** true if registered (boolean)

**Multiplayer:** `any`. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.

### `sam_set_entity_facing(uid, radians)`

Point an entity at an angle. The primitive under sam_look_at, for when you are computing a direction yourself: a sweep, a spin, a lead on a moving target. The angle is normalised, so a behaviour that keeps adding to it will not drift out of range.

| argument | type |
|---|---|
| `uid` | int |
| `radians` | number (the same convention sam_get_facing returns and sam_spawn_projectile takes) |

**Returns:** true if it turned (boolean)

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A spawned entity turns smoothly on every player's screen; a pinned prop turns for S.A.M players.

### `sam_spawn_entity(tile_x, tile_y, behaviour, [model])`

Put something in the world that runs your behaviour. This is the other half of sam_register_behavior: that one supplies the code, this gives it a body. The entity starts passable with no collision of its own, because your behaviour decides what it collides with. Leave model empty and it is invisible, which is almost never what you want.

| argument | type |
|---|---|
| `tile_x` | number (fractional tiles allowed) |
| `tile_y` | number |
| `behaviour` | string (a name you registered) |
| `model` *(optional)* | string (optional: a model from your mod's "models", or a vanilla model index) |

**Returns:** the new entity's uid (int), or nil/undefined

**Multiplayer:** `host`. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it move, turn, rise and fall smoothly, and its mod model is sent by NAME, so a player whose mods loaded in another order still sees the right model; sam_get_model(uid) answers the model it was spawned with on every machine. A player whose game does not run S.A.M sees a spawned entity with a special vanilla model (a torch, door, gate, chest lid, portal or gold bag) behave like that object, and it may stay where it first appeared: use a mod model or an ordinary vanilla model for anything that moves.


## Events

Handle these in `on_event(e)`. Every script receives every event; check `e.name`.
Most events fire only on the host, which is where your script's runtime code runs; the
**Multiplayer:** line under each says where and for whom.

### `<namespace>:<hook_name>`

Fires a script calls sam_fire_hook("namespace:name", event); delivered cross-runtime (Lua<->JS<->TS) to every loaded script's on_event.

| field | type |
|---|---|
| `name` | string |
| `<any user field>` | any |

not a fixed event: the name is author-defined and MUST contain a colon; only number/bool/string fields survive the crossing; host-only; recursion capped at depth 8

**Multiplayer:** Fires on the machine that calls sam_fire_hook, which is the host (a client's call is refused).

### `game.on_game_end`

Fires the game is won or the party wipes.

| field | type |
|---|---|
| `player` | int |
| `won` | int |
| `floor_reached` | int |
| `kills` | int |
| `time_played` | int |

won is 0/1

**Multiplayer:** Fires on the host, once per run (a party wipe and every win path alike). While a party member with carry_on carries the run on after every player is down, the run has not ended: it fires when it does, naming the last player who fell.

### `game.on_game_start`

Fires a new game begins.

| field | type |
|---|---|
| `player` | int |
| `class_id` | int |
| `class_name` | string |
| `race` | int |
| `race_name` | string |

**Multiplayer:** Fires on the host, once for every player.

### `game.on_level_entered`

Fires a floor finishes loading.

| field | type |
|---|---|
| `player` | int |
| `floor` | int |
| `level_name` | string |

**Multiplayer:** Fires on the host, once for every connected player on every arrival (ladders, portals, teleports and sam_travel_to_level alike).

### `game.on_speed_changed`

Fires the simulation speed really changes: a sam_set_game_speed or /sam_gamespeed that set a different value, a temporary window ending, and the reset to 1x when a run ends or a new one starts.

| field | type |
|---|---|
| `old_percent` | int |
| `new_percent` | int |
| `temporary` | int |

A HUD that shows the speed listens here and reads sam_get_game_speed(); it does not need to poll.

Percent, because event fields are whole numbers: 100 is 1x, 250 is 2.5x. temporary is 0/1: 1 while a timed window is running, 0 when one has ended or a plain set was made. The value is already stored when this fires, so sam_get_game_speed() inside the handler is the exact new multiplier. Setting the value already set fires nothing.

**Multiplayer:** Fires on the host, in singleplayer.

### `item.on_ally_transfer_done`

Fires an item moved between a player and an ally, the tick after sam_give_item_to_ally or sam_take_item_from_ally accepted it.

| field | type |
|---|---|
| `player` | int |
| `uid` | uid (the ally) |
| `ticket` | int (the ticket the call returned) |
| `item_uid` | uid (the item you named) |
| `new_item_uid` | uid (the item where it ended up: the same uid for a whole stack given to an ally, a new one for a part, for a take and when it joined a stack) |
| `count` | int (how many moved) |

Every transfer ends in exactly one of this and item.on_ally_transfer_failed. Match your own by ticket.

**Multiplayer:** Fires on the host.

### `item.on_ally_transfer_failed`

Fires a transfer that a call accepted could not be finished.

| field | type |
|---|---|
| `player` | int |
| `uid` | uid (the ally) |
| `ticket` | int |
| `item_uid` | uid |
| `reason` | string (ally_gone, player_gone, item_gone, equipped, cursed, bad_count, pockets_full, backpack_full, stock_peer, link_reset, no_answer) |

On the host's own machine nothing is lost: the item never left where it was. For a player on another machine, link_reset (their connection was repaired while the question was out) and no_answer (their game did not answer in 5 seconds) can mean the item already left them; the log says so, and an answer that still comes puts it back. A run that ends while a transfer waits takes it with it, with no event.

**Multiplayer:** Fires on the host.

### `item.on_before_monster_equip`

> Cancellable: return `false` to stop it.

Fires an ally is about to be allowed to wear an item: sam_monster_can_equip and sam_monster_equip_item ask, after every built-in check has passed.

| field | type |
|---|---|
| `uid` | uid (the ally) |
| `leader` | int (the player it follows) |
| `slot` | string |
| `item_uid` | uid (0 when sam_monster_can_equip was asked about an item type) |
| `item_type` | int |
| `item_name` | string |
| `message` | string |

Return false to refuse; the caller gets reason mod_veto and message as its text. Set e.message to say why ("Only warriors wear that."). Every mod receives it: check sam_party_get_info(e.uid) or your own tag before deciding for an ally that is not yours.

The framework ships no rules of its own for this; a mod that never listens changes nothing. It does not fire for sam_monster_unequip_to_inventory.

**Multiplayer:** Fires on the host, each time one of those calls reaches this point.

### `lobby.on_card_input`

Fires the host pressed a control on a card a mod shows in a lobby slot.

| field | type |
|---|---|
| `mod` | string (the namespace that owns the card) |
| `slot` | int |
| `control` | string (the control id from the card; "title" for the title box) |
| `input` | string ("prev", "next", "click" or "text") |
| `text` | string (the typed title, for input "text") |

Change your own state and redraw with sam_lobby_set_card; the card shows only what you send. Every mod receives it: check e.mod first.

The title box sends what was typed, untrimmed and possibly empty: trim it and keep the old title when nothing is left.

**Multiplayer:** Fires on the host.

### `lobby.on_lobby_opened`

Fires the lobby screen has been built, before anyone presses anything.

| field | type |
|---|---|
| `loading_save` | int (1 for a lobby that continues a saved game) |
| `online` | int (1 when hosting online; 0 for a local lobby) |

Forget the last lobby's choices here: the cards of an earlier lobby are gone, and so is a difficulty count. A lobby for a saved game takes no cards.

**Multiplayer:** Fires on the host, and in a local lobby. A client's lobby fires nothing: it asks the host for the cards instead.

### `lobby.on_slot_action`

Fires the host pressed one of a mod's links on an empty player slot.

| field | type |
|---|---|
| `mod` | string (the namespace that registered it) |
| `action` | string (the id given to sam_lobby_add_slot_action) |
| `slot` | int |

Usually answered with sam_lobby_set_card(e.slot, ...). Every mod receives it: check e.mod against your own namespace first.

**Multiplayer:** Fires on the host.

### `mod.on_setting_changed`

Fires the value one of a mod's settings holds really changes: the player pressed Confirm in Settings (source "ui"), pressed Restore Defaults and then Confirm ("reset"), or a script called sam_set_setting ("script").

| field | type |
|---|---|
| `mod` | string |
| `id` | string |
| `type` | string ("slider", "toggle", "dropdown", "number", "text") |
| `old` | string |
| `new` | string |
| `source` | string ("ui", "script", "reset") |

A mod that keeps a derived value (a speed table, a HUD line) recomputes it here instead of polling sam_get_setting every tick.

old and new are TEXT, because an event field is a whole number or a string and a slider's 0.5 is neither: "2.5", "true", "run". Use tonumber(e.new) / e.new == "true", or simply call sam_get_setting(e.id), which already answers the new value (it is stored and written to disk before this fires). Once per setting that changed: nothing fires for a Confirm that changed nothing, for Discard, or for sam_set_setting with the value already in force. Every loaded mod hears every mod's changes, so check e.mod against your own namespace first.

**Multiplayer:** Fires on the machine whose setting changed.

### `on_action_pressed`

Fires a BOUND action goes down, for example when the player presses whatever they have "Use" mapped to.

| field | type |
|---|---|
| `player` | int |
| `action` | string |
| `binding` | string |

no player. prefix. This is the one to use for button-mapped abilities: it reads Barony's named actions, so it follows the player's own keybinds and can never collide with them (it claims no key of its own), and it sees mouse buttons, which the raw-key hooks cannot. Observation only, so vanilla blocking/attacking/hotbar keep working. `binding` is the physical input ("Mouse3") for prompts, and is that player's OWN binding (a joiner's comes from their game). Single-fire per press; use sam_is_action_held for continuous checks. While the chat box or the console has the keyboard, every bound action reads as not held and no press fires, on every machine and in singleplayer -- an action that was already down when the box opened still fires its release. On a splitscreen machine that applies to every seat while one of them is typing, because the game's text focus belongs to the machine and not to a seat. A joiner's buttons reach the host from the moment their game says hello, and anything they were already holding at that moment is reported as a press, so press and release stay paired.

**Multiplayer:** Fires on the host (and in singleplayer), for every player: each local seat, and each joiner's buttons as their game reports them. A joiner whose game does not run S.A.M produces none.

### `on_action_released`

Fires a bound action goes back up.

| field | type |
|---|---|
| `player` | int |
| `action` | string |
| `binding` | string |

no player. prefix; the release twin of on_action_pressed

**Multiplayer:** Fires on the host (and in singleplayer), for every player, the same way as on_action_pressed.

### `on_before_damage`

> Cancellable: return `false` to stop it.

Fires before a player's HP is reduced (bracketed around Entity::modHP).

| field | type |
|---|---|
| `player` | int |
| `damage` | int |

no player. prefix. Call sam_modify_damage(player, new) to reduce or cancel the incoming hit

**Multiplayer:** Fires on the host, for every player.

### `on_before_effect_applied`

> Cancellable: return `false` to stop it.

Fires a status effect is about to be applied to any creature, before the engine's own immunity checks.

| field | type |
|---|---|
| `uid` | uid |
| `player` | int |
| `effect` | int |
| `effect_name` | string |
| `strength` | int |
| `duration_ticks` | int |
| `was_active` | int |
| `immune` | int |

no player. prefix, and player is -1 for a monster. The scarcest kind of hook: returning false REFUSES the effect outright. You can also rewrite duration_ticks and strength (so a mod can halve a poison rather than only blocking it) or clear the pre-filled `immune` field to let something through that sam_set_immunity would have stopped. Fires only for an effect being APPLIED, never a removal: a gate over removals would trap a creature in whatever it was already carrying. A rewritten duration_ticks of 0 refuses the effect, like strength 0 does; a negative one makes it permanent (-1). Host-side.

**Multiplayer:** Fires on the host.

### `on_before_monster_damage`

> Cancellable: return `false` to stop it.

Fires before a monster's HP is reduced.

| field | type |
|---|---|
| `monster_uid` | int |
| `monster_type` | int |
| `damage` | int |

Rewrite the number with sam_modify_monster_damage(n). Set 0 to negate the hit entirely. Not cancellable by returning false.

**Multiplayer:** Fires on the host.

### `on_damage_multiplier`

> Cancellable: return `false` to stop it.

Fires while a hit's damage multiplier is being decided, after every vanilla effect has had its say.

| field | type |
|---|---|
| `target_uid` | uid |
| `attacker_uid` | uid |
| `damage_type` | int |
| `multiplier_x1000` | int |
| `projectile_uid` | uid |
| `spell_id` | int |

no player. prefix. Fires for melee, arrows and every magic path -- one choke point covers all three. The multiplier crosses as THOUSANDTHS because the event bus carries whole numbers only: 1000 is normal damage, 1500 is +50%, 0 is immune. Contribute with sam_add_damage_multiplier (positives add, negatives multiply, the engine's own rule) or assign multiplier_x1000 directly for an absolute override; returning false makes the hit do nothing. attacker_uid is real here, unlike on_before_damage where it is always 0.

**Multiplayer:** Fires on the host.

### `on_key_pressed`

Fires a supported RAW key transitions to down (A-Z, 0-9, F1-F12).

| field | type |
|---|---|
| `player` | int |
| `key_name` | string |
| `held` | int |

no player. prefix; single-fire per press: use sam_is_key_held for continuous checks. Reads the PHYSICAL key and ignores the player's keybinds, so it can collide with whatever they've bound there, and it can't see mouse buttons: prefer on_action_pressed unless you specifically want a raw key. While the chat box or the console has the keyboard, every key reads as not held and no press fires, on every machine and in singleplayer -- a key that was already down when the box opened still fires its release. On a splitscreen machine that applies to every seat while one of them is typing. A joiner's keys reach the host from the moment their game says hello, and anything they were already holding at that moment is reported as a press, so press and release stay paired.

**Multiplayer:** Fires on the host, for every player: the host's keyboard (player is the seat holding it) and each joiner's keys (A-Z, 0-9, F1-F12) as their game reports them, a moment after the press. A joiner whose game does not run S.A.M produces no key events.

### `on_key_released`

Fires a supported key transitions to up (A-Z, 0-9, F1-F12).

| field | type |
|---|---|
| `player` | int |
| `key_name` | string |

no player. prefix; no `held` field (present only on press)

**Multiplayer:** Fires on the host, for every player, the same way as on_key_pressed.

### `on_monster_damaged`

Fires any monster takes damage.

| field | type |
|---|---|
| `monster_uid` | uid |
| `monster_type` | int |
| `damage` | int |
| `hp` | int |
| `max_hp` | int |
| `killer_uid` | uid |
| `floor` | int |

no player. prefix; use killer_uid to identify the attacker (0 = environmental)

**Multiplayer:** Fires on the host.

### `on_monster_died`

Fires any monster dies (melee, ranged, magic, or scripted).

| field | type |
|---|---|
| `monster_uid` | uid |
| `monster_type` | int |
| `hp` | int |
| `max_hp` | int |
| `killer_uid` | uid |
| `floor` | int |

no player. prefix; the reliable kill hook for ranged/magic (player.on_kill is melee-only). killer_uid > 0 means an actual killer (skip traps/starvation)

**Multiplayer:** Fires on the host.

### `on_packet`

Fires a mod-defined message sent with sam_send_packet arrives.

| field | type |
|---|---|
| `from` | int (the sender's player index; 0 is the host) |
| `tag` | string |
| `payload` | string |

no player. prefix. The only event a client's own scripts run besides player.on_before_equip, player.on_before_spell_cast and player.on_game_over, which makes it how a host tells a client's script something and the client answers (sam_send_packet from inside the handler). Packets arrive in the order they were sent.

**Multiplayer:** Fires on the machine the packet was sent to: a client's scripts for a packet from the host, the host's scripts for a packet from a client.

### `on_projectile_hit`

Fires a projectile from sam_spawn_projectile hits a wall or an entity.

| field | type |
|---|---|
| `projectile` | int (the uid sam_spawn_projectile returned) |
| `target` | int (the uid it struck, or 0 for a wall) |
| `x` | int (tile) |
| `y` | int (tile) |
| `damage` | int (the damage the projectile was configured with) |
| `flies_on` | int (new in 3.18.0: 1 = it bounced or went through and flies on, 0 = it stops here) |

a shot that bounces or pierces fires it at every wall and creature, with flies_on = 1; the last time it is 0. It fires just BEFORE the projectile is removed, so the uid is still valid when your handler runs but will not be a moment later -- removing it yourself from here is safe. target is 0 for a wall, so check it before treating the hit as a creature. .damage is what the projectile CARRIES, not what landed: it is reported unchanged on a wall, and on anything without a health bar nothing was actually dealt. It fires on the host, like the spawn call.

**Multiplayer:** Fires on the host.

### `on_tick`

Fires every game tick (50/sec), for every script that defines on_tick(event).

| field | type |
|---|---|
| `tick_count` | int |
| `delta_ticks` | int |

no player. prefix; delivered to the separate on_tick(event) handler, not on_event; host-only and silent

**Multiplayer:** Fires on the host only (and in singleplayer). A client gets no tick: update HUD and panels when something changes and pass the player, because every call for a remote player is a network message.

### `party.on_member_died`

> Cancellable: return `false` to stop it.

Fires a party member has died, before its gear drops.

| field | type |
|---|---|
| `uid` | uid |
| `leader` | int (the player it follows, even while they are down) |
| `tag` | string |
| `mod` | string |
| `member_name` | string |
| `will_respawn` | int (1 when its respawn option is on) |
| `message` | string |

Return false and it does not come back (a permadeath mode); it changes nothing for a member whose respawn is off. message is what every player is told ("Brienne will rejoin the party on the next floor."): set it to translate it, or to "" for silence.

Gear follows a player's rule: with Keep Inventory on, the member keeps everything and its body drops nothing; without it, the body drops everything as usual and it comes back with nothing.

**Multiplayer:** Fires on the host, for every party member, whichever mod made it: check e.mod or e.tag.

### `party.on_member_spawned`

Fires a party member has been made by sam_party_spawn, or a fallen one has come back beside its leader on a new floor.

| field | type |
|---|---|
| `uid` | uid |
| `leader` | int |
| `tag` | string |
| `mod` | string (the namespace that spawned it) |
| `member_name` | string |
| `class` | string |
| `race` | string |
| `respawned` | int (1 when it came back from the dead) |
| `message` | string |

message is what the leader is told when it comes back ("Brienne rejoins the party."); set e.message to translate it, or to "" to say nothing. It is empty for a fresh spawn.

**Multiplayer:** Fires on the host, once per member it makes or brings back.

### `party.on_waiting_at_exit`

> Cancellable: return `false` to stop it.

Fires a player tried an exit that is waiting for a party member: one set to wait_at_exit is alive on this floor and more than 4 tiles from it.

| field | type |
|---|---|
| `player` | int (who tried the exit) |
| `exit_uid` | uid |
| `waiting` | int (how many are missing) |
| `first_uid` | uid |
| `first_name` | string |
| `attempt` | int (1 the first time this exit is tried with someone missing, counting up) |
| `message` | string |

Return false to let the party go now (a party member is a follower, so Barony still brings it to the next floor beside its leader, as it does every follower). Otherwise the missing members are sent to the exit and the player is told message ("Waiting for Brienne to reach the exit..."). attempt lets a mod give up after a few tries, so a member stuck behind a wall cannot hold the party up; if nothing gives up, a try 20 seconds after the first at that exit goes anyway, without firing this. Check sam_party_get_info(e.first_uid).mod before giving up, so you only decide for your own members.

Vanilla's own "assemble your party" check for the players runs first; this fires only once the players are together. While every player is down and the members are taking the party to an exit themselves, it does not fire at all (nobody clicked): that exit waits up to 20 seconds for the rest on its own.

**Multiplayer:** Fires on the host, for the player who tried the exit, on every kind of exit (ladders and every portal).

### `player.on_attack_start`

Fires a player starts an attack swing (any weapon).

| field | type |
|---|---|
| `player` | int |
| `weapon_type` | int |
| `target_uid` | uid |

**Multiplayer:** Fires on the host, for every player.

### `player.on_became_ghost`

Fires a dead player becomes a ghost.

| field | type |
|---|---|
| `player` | int |

Pairs with sam_is_ghost. Fires once on the transition, not every frame while dead.

**Multiplayer:** Fires on the host, for every player.

### `player.on_before_equip`

> Cancellable: return `false` to stop it.

Fires before a player equips an item.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `category` | int |

Return false to refuse the equip. Use it for class or race restrictions the vanilla slot rules cannot express. It covers wielding from the item menu, the hotbar and Alt+right-click, as well as the equip-by-Use path. Starting gear, shops and grants are never asked. A refusal is SILENT: the framework used to print an English "You cannot equip that." that no mod could suppress and that was untranslated on a non-English install, and it no longer says anything at all. Say why yourself, with sam_hud_text: this handler runs on the equipping player's own machine, so a screen call for that player works in the host's game and in a joiner's alike, while sam_message and sam_play_sound are host functions and are refused there. Read carefully too: sam_get_player_data is a host function and returns nil in a joiner's game, so a restriction driven by data you stored with sam_set_player_data passes on every joiner and blocks only the host -- it fails OPEN, silently. Decide from something every machine can see: sam_get_class, sam_get_race, sam_get_stat and the item argument are all readable there. If you must use your own data, send it to the joiner's machine yourself (sam_send_packet in game.on_game_start, stored by their on_packet) and read that copy here.

**Multiplayer:** Fires on the equipping player's own machine, before anything is equipped or sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked.

### `player.on_before_exit`

> Cancellable: return `false` to stop it.

Fires the party is about to leave the floor by a ladder, a portal or an exit a script made (new in 3.17.0).

| field | type |
|---|---|
| `player` | int |
| `exit_uid` | uid |
| `kind` | string ("ladder", "portal", "custom", "victory", "mod" for sam_spawn_exit, "other") |
| `x` | int |
| `y` | int |
| `floor` | int |
| `map` | string (this map's name when the party came here by name, else empty) |
| `to_floor` | int (where an exit from sam_spawn_exit leads; -1 when it names no floor, and for the game's own) |
| `to_map` | string (the same, for a map) |
| `message` | string |

Return false to keep the party here; the player who pressed is told e.message, which you may change ("" says nothing). To send the party somewhere ELSE, return false, set message to "" and call sam_travel_to_map or sam_travel_to_level: that is how the ordinary way down can lead to a town first. After a refusal the same exit asks again only half a second later. kind "victory" is a portal that ends the run: refuse it and the game goes on (the last one, in the Sanctum, was "other" before 3.18.0). sam_travel_to_level and sam_travel_to_map themselves do not ask: a script that calls them has decided. When every player is down and a party member takes the exit, player is a player who is waiting for it.

**Multiplayer:** Fires on the host, for every player, before anything has changed.

### `player.on_before_gold_collected`

> Cancellable: return `false` to stop it.

Fires a player is about to pick up gold (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `uid` | uid (the pile) |
| `amount` | int |

Return false and the gold stays where it lies; the player can try again. Set e.amount to give more or less (0 or more). What the player's race adds is already in it. player.on_gold_collected follows with the final amount.

**Multiplayer:** Fires on the host, for every player.

### `player.on_before_hit`

> Cancellable: return `false` to stop it.

Fires a player's melee swing has connected and the damage is decided, but not yet applied.

| field | type |
|---|---|
| `player` | int |
| `attacker_uid` | uid |
| `target_uid` | uid |
| `target_type` | int |
| `damage` | int |
| `backstab` | int |
| `flanking` | int |
| `weapon_type` | int |
| `charge` | int |
| `max_charge` | int |
| `fully_charged` | int |

The only place in the engine where the attacker, the crit state and a writable damage figure are all available at once. backstab and flanking are Barony's nearest thing to a critical hit and die as locals everywhere else, so this is the only way to see one. charge is how far the swing was wound up, 0 to max_charge (30, or less under the Ensemble flute), and fully_charged is 1 for a swing held all the way. Such a swing does double damage in vanilla (a rapier a little more), already counted in damage. Rewrite with sam_modify_value or `event.damage = x`; returning false makes the blow land for nothing. Host-side, melee only -- arrows and spells do not come through here, use on_damage_multiplier for those.

**Multiplayer:** Fires on the host, for every player.

### `player.on_before_item_buy`

> Cancellable: return `false` to stop it.

Fires a player is about to buy from a shop (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `item_name` | string |
| `price` | int (gold for one) |
| `shopkeeper_uid` | uid |

Return false and nothing changes hands. It is asked only about something the player can pay for. To change prices use sam_set_shop_prices. A refusal is SILENT. Say why with sam_hud_text, which shows on that player's screen on either machine; sam_message and sam_play_sound are host functions and are refused in a joiner's game.

**Multiplayer:** Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked.

### `player.on_before_item_drop`

> Cancellable: return `false` to stop it.

Fires a player is about to drop an item on the floor (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `item_uid` | uid |
| `item_type` | int |
| `item_name` | string |
| `count` | int (how many of the stack) |

Return false and it stays in the backpack, still worn if it was worn. It covers dropping from the item menu and dragging or shift-clicking an item out of the backpack. Putting it in a chest, selling it, throwing it and what a dead player leaves behind are not asked. A refusal is SILENT. Say why with sam_hud_text, which shows on that player's screen on either machine; sam_message and sam_play_sound are host functions and are refused in a joiner's game.

**Multiplayer:** Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked.

### `player.on_before_item_pickup`

> Cancellable: return `false` to stop it.

Fires before an item the player walked over enters the inventory.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `item_count` | int |
| `category` | int |

Return false to refuse the pickup; the item stays on the floor. Only fires for genuine world pickups, never for starting gear or internal grants.

**Multiplayer:** Fires on the host, for every player (a client's pickup is decided there). A grant with sam_grant_item never fires it.

### `player.on_before_item_sell`

> Cancellable: return `false` to stop it.

Fires a player is about to sell to a shop (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `item_uid` | uid |
| `item_type` | int |
| `item_name` | string |
| `price` | int (gold for one) |
| `shopkeeper_uid` | uid |

Return false and the player keeps the item. It is asked only about something this shop takes. A refusal is SILENT. Say why with sam_hud_text, which shows on that player's screen on either machine; sam_message and sam_play_sound are host functions and are refused in a joiner's game.

**Multiplayer:** Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked.

### `player.on_before_revive`

> Cancellable: return `false` to stop it.

Fires before a dead player is brought back.

| field | type |
|---|---|
| `player` | int |
| `floor` | int (the floor being loaded) |
| `keep_gear` | int (1 when the server has keep-inventory on) |

Return false to refuse the revive. This is the hook for a permadeath rule or a resurrection cost. floor is the floor being loaded and keep_gear is 1 when the server keeps inventory on death, so a cost can depend on both. The FIRST floor load of a run is never asked -- there is no level-change packet at that point to carry an answer to the clients on, so a run that begins with a dead player in the party (loading a co-op save) revives them as vanilla does. A player you refuse stays dead for the rest of the run: their body is taken down again on every later floor, player.on_death does NOT fire a second time, and on every machine they get a camera to watch from with no fresh game-over prompt.

**Multiplayer:** Fires on the host only (or in splitscreen singleplayer), once per dead player, before the level change. Its answer applies on every machine; a joiner's game no longer asks its own scripts.

### `player.on_before_shot`

> Cancellable: return `false` to stop it.

Fires a player's bow, sling or crossbow is about to let an arrow, a rock or a bolt go (new in 3.17.0).

| field | type |
|---|---|
| `player` | int |
| `weapon_uid` | int (the item's uid) |
| `weapon_type` | int |
| `ammo_type` | int (the quiver's item type; -1 for the weapon's own shot) |

Return false and nothing leaves the weapon: no arrow, no sound, no wear, and no arrow taken from the quiver. Do your own thing instead: a shell from sam_spawn_projectile, or sam_deal_damage on whoever stands in the way. player.on_attack_start has already fired. A joiner's own game takes the arrow from their quiver before it asks, so there the arrow is spent all the same.

**Multiplayer:** Fires on the host, for every player.

### `player.on_before_spell_cast`

> Cancellable: return `false` to stop it.

Fires a player is about to start casting a spell (from 3.15.0).

| field | type |
|---|---|
| `player` | int |
| `spell_id` | int |
| `spell_name` | string |

Return false to stop the cast before it begins: no casting animation, no mana, no gold and no bolt, and player.on_spell_cast does not fire, so a refused cast costs nothing in single-player or online. Use it for what a spell needs before it may go (the armour worn, the ground ahead, a cooldown) and do the spell's work in player.on_spell_cast, which fires when the cast is let go. spell_name is the same as player.on_spell_cast's. The game's own refusals come first (not enough mana or gold, paralysed, asleep), so this is asked only about a cast that would otherwise start. It covers a player's own casts from the spell list, the hotbar and a spellbook; magic staffs, scrolls and sam_cast_spell are not asked. A refusal is SILENT. Say why with sam_hud_text: this handler runs on the caster's own machine, so a screen call for that player works in the host's game and in a joiner's alike, while sam_message and sam_play_sound are host functions and are refused in a joiner's game. Decide from what that machine can see: the caster's own equipped items (sam_get_equipped_item, sam_get_equipped_item_id), facing, position and the map's tiles are all readable there; sam_get_player_data is not (it returns nil in a joiner's game, so a check built on it passes there). The player can still turn and move while the casting animation plays, so if the answer can change by the time the cast is let go, check again in player.on_spell_cast (a cancel there costs nothing online, but in single-player the animation has already spent most of the mana).

**Multiplayer:** Fires on the caster's own machine when the cast starts, before anything is spent or sent: the host for its own and splitscreen players, the joiner's own game for a joiner. A joiner whose game does not run S.A.M is never asked.

### `player.on_before_spell_learned`

> Cancellable: return `false` to stop it.

Fires a player is about to learn a spell from a spellbook or tome (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `spell_id` | int |
| `spell_name` | string |

Return false and the spell is not learned and the book is not used up or damaged. Use it for what a spell needs before it may be learned: a class, a level, a quest. spell_name is the same as player.on_spell_learned's. A spell a script gives with sam_grant_spell is not asked. A refusal is SILENT. Say why with sam_hud_text, which shows on that player's screen on either machine; sam_message and sam_play_sound are host functions and are refused in a joiner's game.

**Multiplayer:** Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked.

### `player.on_before_use`

> Cancellable: return `false` to stop it.

Fires a player is about to use something in the world: a door, a chest, a fountain, a ladder, an item on the floor, a creature (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `uid` | uid (the thing) |
| `kind` | string (what sam_get_entity_type says) |
| `floor_x` | int |
| `floor_y` | int |

Return false and nothing happens: the door stays shut, the item stays on the floor, the shop stays closed. It is asked once for each press on a thing within reach, before the game does anything. A key press that opens your own follower's menu is not asked, and neither is a ghost. For one case only, the narrower events say more: player.on_before_item_pickup, player.on_before_exit, player.on_before_gold_collected.

**Multiplayer:** Fires on the host, for every player. A refused joiner may hear the door or see the chest move for a moment on their own screen.

### `player.on_bleed_tick`

Fires bleeding ticks damage on a player.

| field | type |
|---|---|
| `player` | int |
| `damage` | int |
| `stacks_remaining` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_block`

Fires a player blocks a hit while defending with a shield (partial or full).

| field | type |
|---|---|
| `player` | int |
| `shield_type` | int |
| `full_block` | int |
| `damage_taken` | int |
| `attacker_uid` | uid |
| `attacker_type` | int |
| `damage_blocked` | int |

Fires on ANY block while actively defending with a shield and getting hit, not on right-click alone. full_block is 1 when all damage was negated (0 on a partial block); damage_taken is what leaked through. shield_type is the blocking shield's item id; gate with sam_item_id("namespace:item") to react only to your own shield.

**Multiplayer:** Fires on the host, for every player.

### `player.on_callout`

> Cancellable: return `false` to stop it.

Fires a player uses the callout / ping command.

| field | type |
|---|---|
| `player` | int |
| `cmd` | int |
| `type` | int |
| `target_uid` | uid |
| `x` | int |
| `y` | int |
| `help_flags` | int |

A free player-driven input channel: a mod can treat a callout as a custom command without binding a key. Return false to hide the ping.

**Multiplayer:** Fires on the host, for every player (a joiner's ping arrives there). A veto hides the ping from everyone; on a S.A.M joiner it also takes the marker off their own screen, but their ping sound has already played. A joiner without S.A.M keeps their own marker.

### `player.on_chest_opened`

Fires a player opens a chest.

| field | type |
|---|---|
| `player` | int |
| `chest_uid` | uid |
| `floor_x` | int |
| `floor_y` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_damage_taken`

Fires a player takes damage from any source.

| field | type |
|---|---|
| `player` | int |
| `damage` | int |
| `hp` | int |
| `maxhp` | int |
| `lethal` | int |
| `source_uid` | uid |
| `source_type` | int |

read-only, and fires AFTER the HP is already gone: use it to react (a sound, a screen effect, a counter). To CHANGE how much lands, use on_before_damage, which fires ahead of the hit and can also negate it.

**Multiplayer:** Fires on the host, for every player.

### `player.on_death`

Fires a player dies.

| field | type |
|---|---|
| `player` | int |
| `killer_type` | int |
| `killer_uid` | uid |
| `killer_monster` | int |
| `obituary` | string |

**Multiplayer:** Fires on the host, for every player.

### `player.on_effect_applied`

Fires a status effect is newly applied to a player (a genuine off→on transition, not a refresh).

| field | type |
|---|---|
| `player` | int |
| `effect_name` | string |
| `duration_ticks` | int |
| `strength` | int |

Re-applying an already-active effect does NOT re-fire this. To watch a refresh or stack change, poll sam_get_effect_strength / sam_get_effect_duration in on_tick.

**Multiplayer:** Fires on the host, for every player.

### `player.on_effect_expired`

Fires a status effect runs out on a player.

| field | type |
|---|---|
| `player` | int |
| `effect` | int |

The counterpart to player.on_effect_applied. Use it to clean up anything the effect granted.

**Multiplayer:** Fires on the host, for every player.

### `player.on_effect_removed`

Fires a status effect ends (cleared or expired).

| field | type |
|---|---|
| `player` | int |
| `effect_name` | string |
| `effect` | int |

the numeric `effect` id is only present on expiry

**Multiplayer:** Fires on the host, for every player.

### `player.on_equip`

Fires a player equips an item.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `slot` | string |

slot is a lowercase name, e.g. "cloak"

**Multiplayer:** Fires on the host, for every player (a joiner's equip arrives there as the game's own echo).

### `player.on_floor_change`

Fires the party takes a ladder to a new floor.

| field | type |
|---|---|
| `player` | int |
| `initiator` | int (the player who climbed) |
| `old_floor` | int |
| `new_floor` | int |

It cannot be stopped: player.on_before_exit is the one to refuse (new in 3.17.0). Fires once for EVERY connected player, so check player == initiator to act once per descent. Ladders only: portals, teleporters and sam_travel_to_level do not fire it, while game.on_level_entered fires for every player on every arrival. new_floor is an estimate (a secret branch can change it). A good place to reset per-floor state.

**Multiplayer:** Fires on the host, once for every connected player when the party takes a ladder; initiator is the player who climbed.

### `player.on_form_changed`

Fires a player turned into a creature or back, whatever did it: sam_transform, a spell, a potion, water, or the time running out (new in 3.20.0).

| field | type |
|---|---|
| `player` | int |
| `form` | string |
| `previous` | string |

form and previous are creature names such as "troll", and "" for the player's own shape. A saved game that is loaded while in a form does not fire it.

**Multiplayer:** Fires on the host, for every player.

### `player.on_game_over`

Fires a player's game-over window opens on their own machine.

| field | type |
|---|---|
| `player` | int |
| `tutorial` | int |
| `survived` | int |
| `placement` | int |
| `made_top` | int |

Your last chance to write per-run state with sam_save_data (a file on that machine) before the run is gone. Not cancellable.

**Multiplayer:** Fires on the dying player's own machine (a client's own game for a client) when that player's game-over window opens. In co-op that can be a death while others still live (survived tells you), not only the end of the run. While a party member with carry_on carries the run on after every player is down, the Dismiss window does not fire it; the final window, when the party is wiped, does, so a player who fell earlier while another still stood gets it a second time then. The host never sees a remote player's.

### `player.on_gold_collected`

Fires a player picks up gold.

| field | type |
|---|---|
| `player` | int |
| `amount` | int |
| `total_gold` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_hit`

Fires a player's melee weapon hits an entity.

| field | type |
|---|---|
| `player` | int |
| `target_uid` | uid |
| `target_type` | int |
| `damage` | int |
| `weapon_type` | int |
| `lethal` | int |
| `charge` | int |
| `max_charge` | int |
| `fully_charged` | int |

melee only; lethal is 0/1. charge is how far the swing was wound up, 0 to max_charge (30, or less under the Ensemble flute); fully_charged is 1 for a swing held all the way. Such a swing does double damage in vanilla (a rapier a little more), already counted in damage.

**Multiplayer:** Fires on the host, for every player (melee is resolved there).

### `player.on_hunger_change`

Fires hunger crosses a tier edge.

| field | type |
|---|---|
| `player` | int |
| `hunger` | int |
| `hunger_level` | int |
| `old_hunger_level` | int |

**Multiplayer:** Fires on the host, for every player (hunger is counted there).

### `player.on_item_action`

Fires a player picks the entry sam_set_item_action put in an item's menu (new in 3.17.0).

| field | type |
|---|---|
| `player` | int |
| `item_uid` | int |
| `item_type` | int |
| `item_name` | string (as sam_get_inventory gives it: "gem_rock", or "mymod:item") |
| `action` | string (the words of the entry) |

Every mod hears every pick, so compare item_name and action. The item is still there and unchanged: use sam_remove_item or sam_set_item_count when it should be used up.

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_bought`

Fires a player buys from a shop.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `gold_spent` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_broken`

Fires a player's equipped item breaks.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `slot` | string |

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_dropped`

Fires a player drops an item.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `floor_x` | int |
| `floor_y` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_identified`

Fires a player identifies an item.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `item_name` | string |

**Multiplayer:** Fires on the host, for every player, once per identification: directly for the host's own players, and as reported by a joiner's own game (appraisal, a scroll or spell, a curse revealed on equip, a carried sam_identify_item). A joiner whose game does not run S.A.M reports nothing, except a curse the host sees on its copy of their worn item.

### `player.on_item_picked`

Fires a player answers a sam_pick_item question (new in 3.18.0).

| field | type |
|---|---|
| `player` | int |
| `mod` | string (the namespace of the mod that asked) |
| `id` | string (its name for the question) |
| `item_uid` | int (0: they chose nothing) |
| `item_type` | int (-1 for nothing) |
| `item_name` | string (as sam_get_inventory gives it, or empty) |

Every mod hears every answer, so compare mod and id.

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_pickup`

Fires a player picks an item up off the ground.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `count` | int |
| `item_name` | string |

in-world pickups only: does NOT fire for starting inventory. gate with sam_item_id("ns:item") == event.item_type to react to your own item

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_sold`

Fires a player sells to a shop.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `gold_received` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_item_use`

> Cancellable: return `false` to stop it.

Fires a player uses a consumable (potion / scroll / food).

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `item_count` | int |
| `category` | string |

**Multiplayer:** Fires on the host, for every player. A joiner whose game runs S.A.M asks the host before using anything deliberately, so a veto uses up nothing and an allowed use happens one network round trip later. For a joiner without S.A.M (or in the first moment of a game) a veto stops the effect, but their game has already used the item up.

### `player.on_kill`

Fires a player's melee blow kills an entity.

| field | type |
|---|---|
| `player` | int |
| `target_uid` | uid |
| `target_type` | int |
| `was_lethal` | int |

melee only; for ranged/magic kills use on_monster_died and its killer_uid

**Multiplayer:** Fires on the host, for every player (melee is resolved there).

### `player.on_level_up`

Fires a player gains a level.

| field | type |
|---|---|
| `player` | int |
| `level` | int |
| `amount` | int |
| `stats` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_miss`

Fires a player's melee swing connects with nothing.

| field | type |
|---|---|
| `player` | int |
| `target_uid` | uid |
| `weapon_type` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_player_joined`

Fires a client joins the lobby.

| field | type |
|---|---|
| `player` | int |
| `player_index` | int |
| `player_name` | string |
| `class_id` | int |
| `race` | int |

carries the slot twice: player_index is the historical name and player is the same number, so that a screen call written with no player inside this handler is about the joiner. It is still a lobby notification -- anything sent to the joiner here is dropped.

**Multiplayer:** Fires on the host, in the lobby, when a client joins. It is a lobby notification only: per-player state written here (sam_set_player_data) is cleared when the game starts, and anything sent to the joiner here is dropped. Set per-player state up in game.on_game_start or game.on_level_entered.

### `player.on_player_left`

Fires a client leaves, times out or is kicked, in the lobby or in a game.

| field | type |
|---|---|
| `player` | int |
| `player_index` | int |
| `player_name` | string |

carries the slot twice: player_index is the historical name and player is the same number, there so that a screen call written with no player inside this handler is about the player who left rather than about the host. They have already gone, so such a call is refused -- name the players who are still here.

**Multiplayer:** Fires on the host, exactly once per departure: a leave, a keep-alive drop or a kick (including /kick), in the lobby or in a game. It pairs with player.on_player_joined.

### `player.on_player_revived`

Fires a dead player comes back: on a new floor, or when their ghost respawns.

| field | type |
|---|---|
| `player` | int |
| `revived_by` | int |
| `floor` | int |
| `revive_type` | string ("floor_load" or "ghost_respawn") |

**Multiplayer:** Fires on the host. floor_load fires once the new level has loaded, just before game.on_level_entered; ghost_respawn fires when a dead player's ghost respawns (the host's own or a joiner's).

### `player.on_poison_tick`

Fires poison ticks damage on a player.

| field | type |
|---|---|
| `player` | int |
| `damage` | int |
| `stacks_remaining` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_proficiency_increased`

Fires a skill rank goes up.

| field | type |
|---|---|
| `player` | int |
| `proficiency` | int |
| `proficiency_name` | string |
| `old_rank` | int |
| `new_rank` | int |

**Multiplayer:** Fires on the host, for every player.

### `player.on_shop_entered`

Fires a player opens trade with a shopkeeper.

| field | type |
|---|---|
| `player` | int |
| `shopkeeper_uid` | uid |

**Multiplayer:** Fires on the host, for every player.

### `player.on_spell_cast`

> Cancellable: return `false` to stop it.

Fires a player casts a spell.

| field | type |
|---|---|
| `player` | int |
| `spell_id` | int |
| `spell_name` | string |
| `target_uid` | uid |

For a spell that came from a mod, spell_name is the id its JSON declared (for example "mymod:summon_rats"), the same form sam_get_spells reports (before 3.5.0 it was an internal name like spell_sam_mymod_summon_rats). A vanilla spell answers with the engine's name, such as "spell_forcebolt". Returning false cancels the cast: no bolt, no fizzle message, and no Sorcery skill-up. In multiplayer nothing has been spent yet. In single-player most of the mana is already gone, because the casting animation spends it before this event, so a cancelled cast is not free there: to refuse a cast before it costs anything, return false from player.on_before_spell_cast instead (from 3.15.0). A spell with projectile_type "none" sends no bolt (from 3.14.1), and so plays no cast sound: let its cast go on and do the spell's work (and any sound) here; on a player's own cast its mana is spent like any cast's. This event fires before a beginner's fumble and the swimming check, so the work also happens on a cast that then fails.

**Multiplayer:** Fires on the host, for every player (a joiner's cast arrives before mana is spent; in single-player the casting animation has already spent most of it).

### `player.on_spell_failed`

Fires a cast fizzles or is blocked.

| field | type |
|---|---|
| `player` | int |
| `spell_id` | int |
| `spell_name` | string |
| `reason` | string |

For a spell that came from a mod, spell_name is the id its JSON declared (for example "mymod:summon_rats"), the same form sam_get_spells reports (before 3.5.0 it was an internal name like spell_sam_mymod_summon_rats). A vanilla spell answers with the engine's name, such as "spell_forcebolt". 

**Multiplayer:** Fires on the host, for every player: a fizzle from the host's own cast, and not_enough_mana as reported by the caster's own game. A joiner whose game does not run S.A.M reports no mana failures.

### `player.on_spell_learned`

Fires a player learns a spell.

| field | type |
|---|---|
| `player` | int |
| `spell_id` | int |
| `spell_name` | string |

For a spell that came from a mod, spell_name is the id its JSON declared (for example "mymod:summon_rats"), the same form sam_get_spells reports (before 3.5.0 it was an internal name like spell_sam_mymod_summon_rats). A vanilla spell answers with the engine's name, such as "spell_forcebolt". 

**Multiplayer:** Fires on the host, for every player, once, when the spell is actually learned: a joiner's own game reports it (including a carried sam_grant_spell). A joiner whose game does not run S.A.M reports nothing.

### `player.on_status_effect_tick`

Fires an active status effect ticks.

| field | type |
|---|---|
| `player` | int |
| `effect` | int |
| `effect_name` | string |
| `ticks_remaining` | int |

throttled to ~1/sec

**Multiplayer:** Fires on the host, for every player (effect timers are counted there).

### `player.on_unequip`

Fires a player unequips an item.

| field | type |
|---|---|
| `player` | int |
| `item_type` | int |
| `item_count` | int |
| `slot` | string |

**Multiplayer:** Fires on the host, for every player (a joiner's unequip arrives there as the game's own echo).

### `player.on_use_entity`

Fires a player presses Use on something a mod made usable with sam_set_usable (target "usable"), or uses their own follower with a modifier key a mod claimed with sam_claim_use (target "own_follower", new in 3.16.0).

| field | type |
|---|---|
| `player` | int |
| `uid` | uid (the thing or creature) |
| `target` | string (usable or own_follower) |
| `shift` | int (1 if a Shift key was held, else 0) |
| `ctrl` | int (1 if a Ctrl key was held, else 0) |
| `alt` | int (1 if an Alt key was held, else 0) |

Fires only for a use some mod asked for; every other use does what it always did. Barony did nothing for this press, so do what it is for here (open your own panel, for example). Every mod sees every one of these: for "usable" compare e.uid with the uid you kept, for "own_follower" check e.shift / e.ctrl / e.alt for the key you claimed. A usable thing is within arm's reach; for a follower, distance is yours to check.

**Multiplayer:** Fires on the host. The host's own player fires it at once; a joiner's game sends it, and the host first checks that the thing is still usable and near that player, or that the player still leads that monster. A joiner whose game does not run S.A.M never sends one.

### `player.on_xp_gained`

Fires a player gains XP from a kill.

| field | type |
|---|---|
| `player` | int |
| `amount` | int |
| `source_type` | string |
| `monster_type` | int |

The engine's one value-rewrite hook: set event.amount (or use sam_modify_value) and the engine adopts it. Set it to 0 to detach levelling from kills entirely.

**Multiplayer:** Fires on the host, for every player.

### `ui.on_cancel`

Fires the player presses Escape, or B on a controller (new in 3.18.0), while a panel you opened with modal = true is on their screen (new in 3.16.0). It fires once for each modal panel open there, to that panel's owner. With no modal panel open, or while the inventory, a chest or a shop is open, Escape is left to the game.

| field | type |
|---|---|
| `player` | int (who pressed it) |
| `mod` | string (owning namespace) |
| `panel` | string |
| `widget` | string (always empty) |
| `value` | string (always empty) |

S.A.M does not close the panel: call sam_ui_close from your handler, or the press does nothing at all (the pause menu does not open either). A controller's back button (B) fires it as well (new in 3.18.0). In split screen only the player with the keyboard can press it.

**Multiplayer:** Fires on the host (in singleplayer, locally), with player = who pressed. A client's press is sent to the host and does not fire in the client's own scripts.

### `ui.on_click`

Fires the player clicks a button you placed with sam_ui_button or sam_ui_item_button (new in 3.16.0).

| field | type |
|---|---|
| `player` | int (who clicked) |
| `mod` | string (owning namespace) |
| `panel` | string |
| `widget` | string (the button id) |
| `value` | string (empty for a button) |
| `shift` | int (1 if a Shift key was held, else 0; nil/undefined from a game older than this field, 3.16.0) |

only reachable while the panel is open with modal = true: a non-modal panel gives the player no cursor to click with. Answer the clicking player by passing .player to the panel calls (or leave the player out: inside this event it defaults to the clicker).

**Multiplayer:** Fires on the host (in singleplayer, locally), with player = who clicked. A client's click is sent to the host and does not fire in the client's own scripts.

### `ui.on_item_drop`

Fires a player drags one of their items onto a button of yours and lets go (new in 3.18.0). The item goes back to where it was.

| field | type |
|---|---|
| `player` | int |
| `mod` | string (owning namespace) |
| `panel` | string |
| `widget` | string (the button id) |
| `item_uid` | int |
| `item_type` | int |
| `item_name` | string (as sam_get_inventory gives it) |

The button has to be reachable while the inventory is open: put its panel there with sam_ui_attach. Not for spells, or for an item that is still in a chest or a shop.

**Multiplayer:** Fires on the host, for every player.

### `ui.on_right_click`

Fires the player right-clicks a button you placed with sam_ui_button or sam_ui_item_button, in a panel opened with modal = true (new in 3.16.0) or attached to an open window (new in 3.18.0). A controller's alternate action button on the button it has focused counts too (read in the code, not tested). A right-click anywhere else is left to the game..

| field | type |
|---|---|
| `player` | int (who clicked) |
| `mod` | string (owning namespace) |
| `panel` | string |
| `widget` | string (the button id) |
| `value` | string (always empty) |
| `shift` | int (1 if a Shift key was held, else 0) |

its own event, so a mod that only handles ui.on_click is unaffected by right-clicks. Only the player with the keyboard and mouse can right-click.

**Multiplayer:** Fires on the host (in singleplayer, locally), with player = who clicked. A client's right-click is sent to the host and does not fire in the client's own scripts.

### `ui.on_select`

Fires the player clicks a row in a list you built with sam_ui_list / sam_ui_list_add.

| field | type |
|---|---|
| `player` | int (who clicked) |
| `mod` | string |
| `panel` | string |
| `widget` | string (the LIST's id, not the row's) |
| `value` | string (the row_id you passed to sam_ui_list_add) |

the row is in .value and the list is in .widget: easy to swap by accident. Give each row a row_id you can act on directly, such as an item id.

**Multiplayer:** Fires on the host (in singleplayer, locally), with player = who clicked the row. A client's click is sent to the host and does not fire in the client's own scripts.

### `ui.on_submit`

Fires the player commits the contents of a text box placed with sam_ui_input.

| field | type |
|---|---|
| `player` | int (who typed) |
| `mod` | string |
| `panel` | string |
| `widget` | string (the input id) |
| `value` | string (what they typed) |

you can also read the box at any time with sam_ui_input_text; this event just tells you when they finished.

**Multiplayer:** Fires on the host (in singleplayer, locally), with player = who typed. A client's submit is sent to the host and does not fire in the client's own scripts.

### `ui.on_window_close`

Fires a player closes one of the game's own windows (new in 3.18.0).

| field | type |
|---|---|
| `player` | int |
| `window` | string (as ui.on_window_open) |

It also fires when the game closes them, on a floor change for example.

**Multiplayer:** Fires on the host, for every player.

### `ui.on_window_open`

Fires a player opens one of the game's own windows (new in 3.18.0).

| field | type |
|---|---|
| `player` | int |
| `window` | string (inventory, character (the preview with your worn items), backpack, spells, chest, shop, tinker, alchemy, feather, scroll, mail, assist, sheet, skills, book, sign, map, log) |

The inventory key opens three at once: inventory, character and backpack.

**Multiplayer:** Fires on the host, for every player.

### `world.on_before_chest_fill`

> Cancellable: return `false` to stop it.

Fires a chest (or a mimic, which is a chest with legs) is about to be filled, after its type and quality floor are decided and before any item is made.

| field | type |
|---|---|
| `chest_uid` | int |
| `is_mimic` | int (0/1) |
| `x` | int (tile) |
| `y` | int (tile) |
| `floor` | int |
| `chest_type` | int (0 random, 1 garbage, 2 food, 3 treasure, 4 equipment, 5 tools, 6 magic, 7 potions, 8 empty) |
| `min_quality` | int (the level floor deep chests use for weapons and armour: 0, 5 from floor 18, 10 from floor 32) |

Rewrite chest_type to change what the engine fills it with, min_quality to raise or drop the deep-floor threshold, or return false to leave it EMPTY and fill it yourself from world.on_chest_filled with sam_add_item_to_container (the vampire quest book is still placed).

The map's own chests are filled while the level is built, on the loader thread, so this fires only for a chest summoned during play (a spell, a script). For the chests a floor came with, use game.on_level_entered + sam_find_entities(x, y, r, "chest") + the container functions; the loot TABLES do apply to them.

**Multiplayer:** Fires on the host, on the main thread only, for a chest filled during play.

### `world.on_before_chest_open`

> Cancellable: return `false` to stop it.

Fires before a chest opens.

| field | type |
|---|---|
| `player` | int |
| `chest_uid` | int |

Return false to keep the chest shut. Combine with sam_spawn_monsters for a mimic or an ambush.

**Multiplayer:** Fires on the host, for every player.

### `world.on_before_loot_roll`

Fires before the engine rolls a random item from the item sheet during play: a shopkeeper stocking, a creature's starting gear, a chest summoned during play, the lockpick capstone reward, the potion an alchemy skill-up teaches, /sam_loot, /itemlevelcurve and sam_roll_loot. It does NOT fire for the rolls made while a floor is generated (floor items, the map's own chests, the mimics made from them): those run on the level loader's thread, where scripts cannot be entered, and are governed by the loot tables.

| field | type |
|---|---|
| `category` | string (WEAPON .. BOOK; "ANY" for the any-category gold-value draw) |
| `min_level` | int (-1 for a gold-value draw) |
| `max_level` | int (-1 for a gold-value draw) |
| `min_value` | int (-1 for a level draw) |
| `max_value` | int (-1 for a level draw) |
| `item_type` | int (-1; set it to force a type) |
| `context` | string (floor chest shop monster recipe console other) |
| `floor` | int |
| `shop_type` | int (-1 unless context is shop) |
| `shop_uid` | int (-1 unless context is shop) |
| `chest_uid` | int (-1 unless context is chest) |
| `chest_type` | int (-1 unless context is chest) |
| `monster_uid` | int (-1 unless context is monster) |
| `monster_type` | int (-1 unless context is monster) |

Rewrite category, min_level and max_level to change the pool the roll draws from (the Hamlet rock fix is `if e.context == "shop" then e.min_level = 0 end`), or set item_type to a valid item to skip the roll entirely. A forced type costs the dungeon's random generator nothing; a handler that changes nothing leaves it exactly where vanilla leaves it. Not cancellable: every caller makes an item of whatever comes back, so "no item" is a per-site decision (world.on_before_chest_fill, world.on_before_shop_stock, world.on_fixture_loot).

context == "recipe" is an alchemy recipe being learned, not a drop: a randomizer that forces artifacts here teaches the player to brew one. A chest's uid is -1 while the chest is a mimic being built. The lockpick reward arrives with min_value/max_value (80..600 gold) and category "ANY".

**Multiplayer:** Fires on the host, on the main thread only (never on the level loader's thread, never on a client), for every roll during play.

### `world.on_before_shop_stock`

> Cancellable: return `false` to stop it.

Fires a shopkeeper is about to stock its store, after the map's and the editor's flags decided the store type, the item count, the shop level and the blessing tier, and before any item is made.

| field | type |
|---|---|
| `shopkeeper_uid` | int |
| `floor` | int |
| `store_type` | int (0 arms, 1 hats, 2 jewelry, 3 books, 4 apothecary, 5 staves, 6 food, 7 hardware, 8 hunting, 9 general, 10 mysterious; -1 = generate nothing) |
| `num_items` | int |
| `shop_level` | int (the level window's top; the floor number, at least 15 in a Shopping Spree run) |
| `blessed` | int (1..3, how blessed the good gear may be) |

Rewrite the four fields, or return false to have the shopkeeper generate nothing (it keeps its store label) and stock it yourself from world.on_shop_stocked with sam_set_shop_stock. shop_level is the top of the level window the store rolls with; store 0 and 8 also apply MINIMUMS from floor 18 (weapons from level 10), which is what an all-level-0 sheet trips over -- see world.on_before_loot_roll for that fix.

Fires on the shopkeeper's first tick, not at map generation, so it fires for every shopkeeper (placed by the map or spawned). The data-driven consumables (the bottom-right row) are added after this whatever you return.

**Multiplayer:** Fires on the host, for every shopkeeper on its first tick.

### `world.on_before_spellbook_reroll`

Fires a roll produced a spellbook and the engine is about to replace it with a spell drawn from the spell table (its drop_table floor, its school rotation, its difficulty ladder), before that candidate list is built.

| field | type |
|---|---|
| `item_type` | int (the spellbook the item roll picked) |
| `item_level` | int (the floor the re-draw is for) |
| `keep` | int (0; set 1 to keep the picked book and skip the re-draw) |
| `spell_id` | int (-1; set a spell with a book to force it, skipping the school rotation and the ladder) |
| `allow_hidden` | int (0; set 1 to let sheet-hidden spells -- class, race, monster books -- into the normal draw) |
| `context` | string |
| `floor` | int |

keep = 1 is what makes a level-patched class spellbook survive: without it the re-draw throws the book away whatever its level. sam_set_spell_droppable is the table form of allow_hidden for one spell at a time and needs no handler.

A forced spell_id with no spellbook or tome is ignored with a log line and the normal re-draw goes ahead. Keeping the book costs the random generator nothing; forcing or allowing changes what the draw consumes.

**Multiplayer:** Fires on the host, on the main thread only, for every spellbook rolled during play (shops, monster pockets, a summoned chest, sam_roll_loot).

### `world.on_boulder_triggered`

> Cancellable: return `false` to stop it.

Fires a boulder trap is about to drop a boulder.

| field | type |
|---|---|
| `uid` | uid (the trap; new in 3.20.0) |
| `floor_x` | int |
| `floor_y` | int |

New in 3.20.0: return false and no boulder falls. The trap waits for its next signal.

**Multiplayer:** Fires on the host.

### `world.on_chest_filled`

Fires a chest's (or mimic's) inventory has been generated and laid out, or left empty because world.on_before_chest_fill said so.

| field | type |
|---|---|
| `chest_uid` | int |
| `is_mimic` | int (0/1) |
| `x` | int (tile) |
| `y` | int (tile) |
| `floor` | int |
| `chest_type` | int |
| `item_count` | int |

Add or remove with sam_add_item_to_container / sam_remove_item_from_container; read with sam_get_container_items.

Same limit as world.on_before_chest_fill: not for the chests a floor is generated with.

**Multiplayer:** Fires on the host, on the main thread only, for a chest filled during play.

### `world.on_chest_found`

Fires a player first walks up close to a chest (proximity: fires once per chest, NOT on opening it).

| field | type |
|---|---|
| `player` | int |
| `chest_uid` | uid |
| `floor_x` | int |
| `floor_y` | int |

This is "spotted a chest nearby", not "opened a chest". For the moment a player actually opens one, use player.on_chest_opened.

**Multiplayer:** Fires on the host, for every player.

### `world.on_creature_landed`

Fires a creature thrown with sam_throw_creature hits something or comes down (new in 3.20.0).

| field | type |
|---|---|
| `uid` | uid |
| `by_uid` | uid (who carried it, or 0) |
| `hit_uid` | uid (the creature or thing it hit, or 0) |
| `hit_wall` | int |
| `floor_x` | int |
| `floor_y` | int |
| `speed` | number (tiles a second) |

Once a throw. hit_wall is 0/1. hit_uid 0 and hit_wall 0: it came down without hitting anything. floor_x and floor_y are where that was, before it steps to a free spot: ask sam_get_tile whether that was lava.

**Multiplayer:** Fires on the host.

### `world.on_door_opened`

Fires a player opens a wooden door.

| field | type |
|---|---|
| `player` | int |
| `door` | uid |
| `status` | int |
| `type` | string |

opens only (not closes); wooden doors only, not iron gates. status is the swing direction (1 or 2)

**Multiplayer:** Fires on the host, for every player.

### `world.on_fixture_loot`

> Cancellable: return `false` to stop it.

Fires one of the small fixtures that never consult the item sheet is about to hand out an item: a fountain's potion splash (goatmen), a sink's ring, the luckstone a boulder leaves when it blocks the only way on, and the lockpick capstone's chest reward.

| field | type |
|---|---|
| `source` | string (fountain, sink, boulder, lockpick) |
| `player` | int (-1 for a boulder: nobody in particular caused it) |
| `x` | int (tile) |
| `y` | int (tile) |
| `floor` | int |
| `item_type` | int |
| `status` | int |
| `beatitude` | int |
| `count` | int |

Rewrite the item, or return false for no item at all (the fixture still counts as used; a boulder is still removed and its message still shown; the lockpick still trains the skill).

A fountain potion whose type you change loses the potion's standard appearance (it belonged to the old type) and takes 0. The lockpick reward was ALSO a world.on_before_loot_roll (category "ANY", min_value/max_value) a moment earlier, in the chest context.

**Multiplayer:** Fires on the host, for the player who used the fixture (player is -1 for a boulder).

### `world.on_fountain_used`

Fires a player drinks from / uses a fountain.

| field | type |
|---|---|
| `player` | int |
| `fountain` | uid |
| `effect` | int |

fires once, just before the fountain dries up. effect is the fountain's rolled effect type

**Multiplayer:** Fires on the host, for every player.

### `world.on_item_deployed`

> Cancellable: return `false` to stop it.

Fires a thrown gadget lands and something must be built there.

| field | type |
|---|---|
| `item_type` | int |
| `player` | int |
| `x` | int |
| `y` | int |
| `status` | int |
| `beatitude` | int |

Return false after spawning your own thing, to skip the engine's built-in gadget list. This is how a mod makes custom traps and turrets.

player is -1 when a monster threw it

**Multiplayer:** Fires on the host (a thrown gadget lands there), for every player.

### `world.on_loot_rolled`

Fires after a rolled item's final type is known (after the spellbook re-draw and the thrown-weapon status rule) and the item exists: every roll world.on_before_loot_roll covers, plus a monster's rolled worn slots and pockets and a troll's or ghoul's rolled loot, which run no post-processing in vanilla and get this event directly.

| field | type |
|---|---|
| `item_type` | int |
| `status` | int (0 BROKEN .. 4 EXCELLENT) |
| `beatitude` | int |
| `count` | int |
| `appearance` | int |
| `identified` | int (0/1) |
| `is_fallback` | int (1 when the pool was empty and the roll returned GEM_ROCK or the sam_set_loot_fallback item) |
| `was_spellbook_rerolled` | int (1 when the engine re-drew a spellbook from the spell table) |
| `context` | string |
| `floor` | int |
| `shop_type` | int |
| `shop_uid` | int |
| `chest_uid` | int |
| `chest_type` | int |
| `monster_uid` | int |
| `monster_type` | int |

Rewrite any of the six writable fields and the item takes them (a floor entity's skill[10..15], or the Item itself). item_type must be a valid item or the rolled one is kept and the log says so. is_fallback is the honest way to catch the rock: a garbage chest's rock is a real rock.

For the floor items placed while a level is generated this event does not fire (loader thread); read them from game.on_level_entered with sam_find_entities(x, y, r, "item") instead. At a monster's worn slots and pockets was_spellbook_rerolled is always 0, because vanilla never re-draws those.

**Multiplayer:** Fires on the host, on the main thread only, for every rolled item during play.

### `world.on_map_script`

Fires a map's Text Source runs a script with @sam=namespace:name in it (new in 3.17.0).

| field | type |
|---|---|
| `script` | string (what follows @sam=, up to the first comma) |
| `args` | string (everything after that comma, or "") |
| `x` | int (tile) |
| `y` | int (tile) |
| `uid` | uid (only with @attached.sam=: the thing the script is attached to) |

In Barony's map editor, put this in a Text Source: @script @sam=mymod:ambush,3,goblin. It runs when the Text Source gets power (a switch, a pressure plate, a signal timer); with @triggerif=always it runs when the floor starts. No spaces inside the tag: Barony ends a tag at a space. Every mod hears every map script, so check e.script. @attached.sam= runs once for each thing the script is attached to and gives its uid.

**Multiplayer:** Fires on the host.

### `world.on_monster_attack_start`

Fires a creature that is not a player begins a melee swing, before the blow lands (new in 3.19.0).

| field | type |
|---|---|
| `uid` | uid (the attacker) |
| `target_uid` | uid (its current target, 0 when none) |
| `weapon_type` | int (-1 with bare hands or claws) |

The blow lands when the wind-up ends, about 10 ticks later for most creatures, so there is time to answer it (sam_monster_parry). It can still miss, and target_uid is who the creature is after, not necessarily who is hit. Bows, thrown weapons, staves and spells do not fire it. It fires for every creature, allies and enemies alike, and often: return early when the uid is none of yours. Do not call sam_monster_attack on the same creature from inside the handler: that fires it again.

**Multiplayer:** Fires on the host.

### `world.on_monster_healed`

Fires a creature that is not a player gets HP back from a healing spell or a thrown healing potion (new in 3.16.0).

| field | type |
|---|---|
| `uid` | uid (the creature healed) |
| `amount` | int (the HP actually restored) |
| `healer_uid` | uid (0 when unknown) |
| `source` | string ("spell" or "potion") |

amount is what landed, after the clamp to maximum health, so it is never 0: a heal on a creature already at full HP fires nothing. An area heal fires once per creature it healed, so check e.uid. Players are not reported (a player's own heal is not a creature here). It covers healing spells (an area heal, a single-target heal, a heal pulse, the holy beam and a creature casting a heal on itself) and a thrown healing potion's hit. A potion a creature drinks, regeneration, food and sam_heal do not fire it. healer_uid is 0 when the engine has no healer to name. Before this, player.on_spell_cast reported target_uid 0 for a healing spell and no event named a potion's thrower.

**Multiplayer:** Fires on the host.

### `world.on_monster_inventory`

Fires a creature's species init has finished making its starting gear (worn slots and pockets alike), on its first tick.

| field | type |
|---|---|
| `monster_uid` | int |
| `monster_type` | int |
| `monster_name` | string (the creature's own name, else the species name) |
| `floor` | int |
| `item_count` | int (pockets) |
| `worn_count` | int (equipped slots) |
| `is_shopkeeper` | int (0/1) |

This is the one place to reach the ~700 hardcoded species gear tables without an engine edit per species: read with sam_get_container_items, rewrite pockets with sam_add_item_to_container / sam_remove_item_from_container and worn slots with sam_monster_equip. Pockets are what the creature drops on death.

A shopkeeper's store has already been stocked by now (world.on_before_shop_stock and world.on_shop_stocked fired inside its init).

**Multiplayer:** Fires on the host, for every creature on its first tick.

### `world.on_monster_spawned`

Fires a monster is summoned at runtime.

| field | type |
|---|---|
| `monster_uid` | uid |
| `monster_type` | int |
| `monster_name` | string |
| `floor_x` | int |
| `floor_y` | int |
| `floor` | int |

**Multiplayer:** Fires on the host.

### `world.on_monster_spell_cast`

Fires a monster casts a spell (new in 3.16.0).

| field | type |
|---|---|
| `uid` | uid (the caster) |
| `spell_id` | int |
| `spell_name` | string |
| `target_uid` | uid (0 when none) |
| `leader` | int (the player it follows, -1 when none) |

spell_name is in the same form as player.on_spell_cast. A zap from a magic staff the monster holds is not a cast and does not fire it. A player's cast fires player.on_spell_cast, not this. It fires once per projectile (some bosses fire volleys). Do not make the caster cast from inside the handler: that fires it again. target_uid is the monster's current target, not necessarily what the spell hits.

**Multiplayer:** Fires on the host, for every monster's cast, allies and enemies alike: check e.uid.

### `world.on_orb_placed`

Fires a player places an orb on a pedestal.

| field | type |
|---|---|
| `player` | int |
| `pedestal` | uid |
| `orb_type` | int |
| `correct` | int |

correct is 1 when the orb matched the pedestal (ritual advanced), 0 for the wrong orb

**Multiplayer:** Fires on the host, for every player.

### `world.on_projectile_hit`

Fires an arrow, a bolt or a sling stone strikes an entity (a spell does not fire this).

| field | type |
|---|---|
| `player` | int |
| `shooter_uid` | uid |
| `target_uid` | uid |
| `target_type` | int |

player is the shooter's index, or -1 when a monster or trap fired it. target_type is the struck monster's type, or -1 for a non-creature (chest, etc.)

**Multiplayer:** Fires on the host.

### `world.on_shop_stocked`

Fires a shopkeeper's stock has been generated, laid out by price and had its consumables added (potions are normalised right after).

| field | type |
|---|---|
| `shopkeeper_uid` | int |
| `store_type` | int |
| `floor` | int |
| `item_count` | int (the consumables included) |

Rewrite the stock with sam_set_shop_stock, or adjust it with sam_add_item_to_container / sam_remove_item_from_container; both lay the slots out again.

**Multiplayer:** Fires on the host, for every shopkeeper on its first tick.

### `world.on_sink_used`

Fires a player uses a sink.

| field | type |
|---|---|
| `player` | int |
| `sink` | uid |
| `outcome_code` | int |
| `outcome` | string |

outcome is one of "ring" / "slime" / "nutrition" / "damage"

**Multiplayer:** Fires on the host, for every player.

### `world.on_switch_toggled`

Fires a player flips a lever or switch.

| field | type |
|---|---|
| `player` | int |
| `switch` | uid |
| `state` | int |

state is the NEW value after the flip (1 = on / powered, 0 = off)

**Multiplayer:** Fires on the host, for every player.

### `world.on_teleport`

Fires a player uses a teleporter (pad or tunnel-spell).

| field | type |
|---|---|
| `player` | int |
| `teleporter` | uid |
| `type` | int |
| `dest_x` | int |
| `dest_y` | int |

same-floor teleport only; dest_x/dest_y are the destination tile. For descending floors use player.on_floor_change

**Multiplayer:** Fires on the host, for every player.

### `world.on_trap_triggered`

> Cancellable: return `false` to stop it.

Fires an arrow, spear or magic trap is about to go off.

| field | type |
|---|---|
| `trap_type` | string (arrow, spike or magic) |
| `uid` | uid (the trap; new in 3.20.0) |
| `player` | int |
| `floor_x` | int |
| `floor_y` | int |
| `damage` | int (arrow and spike) |
| `spell` | int (magic: the spell's number) |
| `spell_name` | string (magic; new in 3.20.0) |

carries `damage` for physical traps OR `spell` for magic traps, not both. player is -1 when a monster or the dungeon set it off, which for a magic or spike trap is ALWAYS: only an arrow trap names a player. New in 3.20.0: return false and the trap does not go off. Spears then stay in until their next signal, an arrow trap keeps its arrow, and a magic trap asks again a moment later, as it always tries again. Set e.damage for how hard an arrow or the spears hit, or e.spell_name for what a magic trap casts: a vanilla SPELL_ name or your own namespace:spell. A name nothing knows leaves the trap's own spell.

**Multiplayer:** Fires on the host.

