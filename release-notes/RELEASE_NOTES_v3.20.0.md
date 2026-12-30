# S.A.M Framework v3.20.0

**Turn into creatures, throw monsters, fight with real bows and whips, and see Barony from above.**
31 new script functions and 8 new events: 442 functions, 119 events. Items can now do things with no script at all.

As before, S.A.M adds nothing to the game by itself. All of this waits for a mod that uses it.

**Playing with friends? Everybody should update.** A game that mixes this version with an older S.A.M was not tested.

## Become something else

- `sam_transform` turns a player into a creature, for a time or until `sam_end_transform`. As a rat, spider, troll or imp they
  get its speed, strength and hands. They can also become one of the 14 playable races, and then they keep their equipment.
- `sam_set_player_body` gives a player a whole new body made by your mod: a wolf, a slime, a walking chest. It can have
  its own hands in first person.
- [How to](https://github.com/spider12223/SAM-Framework/blob/main/docs/custom-models.md#on-a-player-while-the-game-runs-new-in-3200)

## Pick creatures up and throw them

- `sam_carry_creature`, `sam_throw_creature` and `sam_put_down_creature`. A troll can throw goblins too.
- `world.on_creature_landed` says what the creature hit and how fast, so your mod decides what that does.
- [How to, with a script you can copy](https://github.com/spider12223/SAM-Framework/blob/main/docs/scripting-reference.md#picking-creatures-up-and-throwing-them-new-in-3200)

## Weapons and items, without a script

- **`attack_like`:** a mod's weapon can move like one of the game's own: a bow that is pulled back, a crossbow, a rapier, a
  claymore, a spear, a flail or a whip. It works for players, allies and monsters.
- **`while_worn`:** an item can give stats, walking speed, effects and immunities for as long as it is on.
- Both have their own controls in the Mod Builder.
- A monster can wear and hold a mod's own items.

## More room

- `sam_set_backpack_rows` adds rows to a player's backpack.
- `sam_set_extra_rings` lets a player wear more than one ring.
- A stash chest can have a name. All chests with that name share their contents, and they are saved with the run.
- `sam_spawn_chest` puts a chest anywhere, and `sam_equip_item` puts an item on or takes it off.

## Your mod is asked first

A script can now say no before a player uses something in the world, picks up gold, drops an item, buys, sells, or learns a spell from a book, and
before an arrow, spear, magic or boulder trap goes off. It can also change how much gold it is, how hard arrows and spears hit, and
which spell a magic trap casts.
`sam_set_shop_prices` and `sam_set_hunger_rate` change prices and hunger for one player.

## Barony from above

- `sam_set_camera_flat` draws the game without perspective: straight from above, tilted like a 2D adventure, or isometric.
- `sam_set_controls` gives the player a pointer to aim with, and `sam_block_input` lets your script take over one
  of the game's controls, such as Attack.
- `sam_world_image` puts pictures and shapes in the world: a warning on the floor, a circle to stand in, a sign over a door.
- Also new: big square pixels, zoom, a least light, hiding parts of the game's HUD, and finding the room somebody stands in.
- `examples/TopDown` is the whole thing in about 50 lines. [The guide](https://github.com/spider12223/SAM-Framework/blob/main/docs/2d-games.md)

## For people who write scripts

- Lua mods have `coroutine`, so a scene that waits can be written from top to bottom.
- JavaScript and Lua now use the very same functions underneath, so a repair for one is a repair for both.
- The test mods and the program that runs them are in the repository, in `tests/`. The front page is new too.

## Repairs

- **An empty shop online.** On a bad connection, a joining player could open a shop and see nothing in it. This is an old bug of
  Barony's own. It is repaired while mods are loaded.
- **A missing font no longer closes the game.** A panel whose font file did not exist took the whole game down.
- A player whose model a mod changed is really hidden now when they turn invisible.
- The box of a mod's weapon names the skill it really uses.
- In the WaveArena example, the merchant or a boss could stand there asleep.

## What changes for existing mods

- **JavaScript:** a wrong argument, such as a word where a number belongs, could become 0 without a word. Now `sam_log.txt` names it.
  If the function needs that argument, the call is refused, and what comes back is `undefined`, `false` or an empty list, not 0.
- **JavaScript:** the fields of an object S.A.M gives you can come in another order than before. Do not count on it.
- Returning `false` from `world.on_trap_triggered` or `world.on_boulder_triggered` did nothing before. Now it stops the trap.

## Without mods

With no mods loaded the game plays as it did before. This was checked by reading every change, not by a test.

## What has and has not been tested

**In the real game, nobody at the keyboard:** all 180 tests pass with the release build. 8 of them need no game, 119 play
alone, and 53 are two copies of the game playing with each other on one PC. In 30 of those 53, messages are lost or come late on
purpose, up to one in five.

**Not tested:**

- **How it looks.** No person has looked at carrying, throwing, transforming or the new weapon moves in the game yet. The tests check that they
  happen, not that they look good. Please tell us if something looks wrong.
- **Splitscreen and controllers** with the new functions.
- **Steam's own connection.** The online tests joined by address, not through a Steam invite.
- **Three or four players, and two different PCs.**
- **A game that mixes this version with an older S.A.M.**

**Known limits:**

- There are extra ring slots, but no extra amulet slots.
- Players cannot be carried or thrown.
- Nobody takes a carried creature along to the next floor.
- Other players see a whip and a flail change shape in the middle of an attack, but not a bow or a crossbow. That is how the game's own weapons are.
- The chain and ball of a flail in first person are always the game's own.
