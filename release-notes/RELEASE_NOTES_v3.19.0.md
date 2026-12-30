# S.A.M Framework v3.19.0

**Companions that parry, sneak and throw, places with their own walls and skies, and an installer that looks like the rest of S.A.M.**
A mod can now tell a companion to parry, hold up its shield, sneak, throw a bomb or a bot, and aim a spell. Mods can add their
own walls, floors, pools and skies next to the game's. 5 new script functions and 1 new event: 411 functions, 111 events.

As before, S.A.M adds nothing to the game by itself. All of this waits for a mod that uses it.

**Playing with friends? Everybody should update.** A player on an older S.A.M can still join, but sees some of the new things
wrong. For example, a companion that parried keeps its arm up until its next swing.

Thanks to **RumpleIVSkin**, who made all of the companion moves and wrote their tests.

## Companions that fight smarter, by RumpleIVSkin

- `sam_monster_parry` makes a creature parry with the melee weapon in its hand, for 0.7 seconds. It works for kinds that have a
  weapon arm, such as humans and skeletons, and not for a rat or a spider.
- `sam_monster_defend` makes it hold up its shield for up to 10 seconds.
- `sam_set_monster_sneaking`: other creatures notice it only from about half the distance.
- `sam_monster_throw_item` makes it throw one tinkering gadget from its pockets: a bomb, a decoy or a bot. A mod's own item can
  be thrown too, with the trait `tinker_throwable`. A bot an ally throws joins the player it follows and counts toward that
  player's limit. The answer says why when it cannot be thrown.
- `sam_monster_cast_spell` can aim: at a creature or at a tile. Touch spells, walls, areas and summons work now, and a spell
  focus can be charged.
- `world.on_monster_attack_start` tells your script that a creature began to swing, about a fifth of a second before the blow
  lands. That is enough time to answer with a parry.
- Name tags can have a `glint`: a band of light that passes over the name every three seconds.

## Your own walls, floors and skies

- `tiles` in `mod.json` adds your own pictures. They can move (up to 8 frames) and can be water or lava.
- `paint_maps` says on which map they appear. The game's own places keep their looks.
- `sam_tile_id` gives a tile's number, so a script can change a wall while people play.
- `examples/WaveArena` is a whole mode built on it: two arenas, 40 waves, four bosses, a merchant, and armor sets that get
  stronger the more pieces you wear.
- How to: [Your own walls, floors and skies](https://github.com/spider12223/SAM-Framework/blob/main/docs/worlds-and-assets.md#your-own-walls-floors-and-skies-new-in-3190).

## A new look for the installer

- The installer now looks like the Mod Builder website, with the same frames, buttons, colours and fonts.
- It is sharp on screens where Windows makes everything bigger (125% and up). Before, it was blurry there.
- What it installs, and how it keeps your original game, did not change.
- The link to the Mod Builder on the last screen can be clicked.

## Repairs

- **Late messages online.** While a mod was sending a lot on a bad connection, a teleport and other messages that must arrive
  could reach a joining player up to 11 seconds late. They come soon now.
- **Looking up.** `sam_get_camera` gave almost a full turn when the player looked up. It gives a small negative number
  now, the same one `sam_set_camera_angle` takes.
- `sam_modify_value` and `sam_modify_monster_damage` return true when they worked. They returned nothing.

## What changes for existing mods

- A mod that worked around the camera's number for looking up will now get the negative one.

## Without mods

With no mods loaded the game plays as it did before. This was checked by reading every change, not by a test.

## Numbers

411 script functions (5 new) and 111 events (1 new).

## What has and has not been tested

**In the real game, nobody at the keyboard:** all 149 tests pass on the release build. 8 of them need no game, 104 play alone,
and 37 are two copies of the game playing with each other on one PC. In 21 of those 37, messages are lost or come late on
purpose, up to one in five.

**The installer:** a real install into an empty test folder, with the real download, and the finished file opened on Windows 11.

**Not tested:**

- **How the glint looks.** The tests check that it is there and moves.
- **Steam's own connection.** The online tests joined by address, not through a Steam invite.
- **Three or four players, two different PCs, and splitscreen.**
- **A game that mixes this version with an older S.A.M.** Everybody should update together.
- **An online save loaded again.**
- **The installer on Windows 10**, and on a real screen set to more than 100%. The bigger sizes were only simulated.

**Known limits:**

- A spore or mycelium bomb from a companion also hurts your own party. That is Barony's own rule for clouds.
- All mods together can add 568 tiles, and every frame of a moving one counts.
- Lava of your own burns and bubbles, but does not get the extra glow the game draws over its own.
