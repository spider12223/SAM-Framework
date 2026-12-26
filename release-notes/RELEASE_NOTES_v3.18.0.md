# S.A.M Framework v3.18.0

**Mods inside the game's own windows, shots that bounce and chase, and online games that hold up on a bad connection.**
A mod can now put its own button in the inventory, ask a player to choose an item, draw an item's whole box, and fire
shots that bounce, go through enemies or circle you. Two whole mods come along as examples: a card chooser and an endless
mode. 7 new script functions and 4 new events: 406 functions, 110 events.

As before, S.A.M adds nothing to the game by itself. All of this waits for a mod that uses it.

**Playing with friends? Everybody should update.** What mods send each other travels in a new way. Mixed with 3.17.0 or
older, parts of a mod quietly stop working, and nothing warns you.

## Your own things inside the game's windows

- `sam_ui_attach` puts your panel inside the inventory, the shop, a chest or any other window of the game. It shows while
  that window is open and moves with it.
- `sam_ui_button_style` gives a button your own pictures (normal, under the mouse, pressed), a greyed-out look and a tip.
- `sam_pick_item` asks a player to choose one of their items. The answer comes as `player.on_item_picked`.
- `ui.on_item_drop`: a player dragged an item onto your button.
- `sam_is_window_open`, `ui.on_window_open` and `ui.on_window_close` tell you what a player has open. `sam_open_window` opens
  the inventory, spells, character sheet, skills, map or log for them, or closes everything.
- `examples/RuneForge` shows the button, the choosing and the dropping in one small mod.

## An item's whole box

- `sam_customize_item` also takes `rows` (lines with your own icons, always in view), `name_color`, `label`, `frame`, `icon`,
  `badge` and `actions` (entries in that one item's right-click menu).
- A name in place of the item's number does it to every item of that kind: `sam_customize_item("IRON_SWORD", { ... })`. Spells
  are left out, and so is an item you have customised by itself.
- `sam_set_item_action` takes a category such as `"WEAPON"`, or `"*"` for everything, and a list of entries. An item's menu
  shows four from all mods together.
- One item can hold 2048 bytes of data. It was 1024.

## Shots and light

- `sam_spawn_projectile` takes a table of options: bounce off walls, go through creatures, chase the nearest enemy, come back,
  circle their owner, fall in an arc, fly through walls, and a creature as the shooter.
- `sam_set_projectile` changes a shot in the air: turn it, stop it, speed it up, let it start chasing.
- `sam_set_glow` gives anything one of the game's lights and a trail of sparks.
- `on_projectile_hit` says with `flies_on` whether the shot goes on.
- `sam_apply_monster_effect` takes a strength, and `"POLYMORPH"` really turns the monster into another one.
- `sam_apply_force` can pull a creature towards you. Before, one that was awake and coming your way hardly moved.

## Two whole mods to start from

- `examples/CardChooser`: three cards at every level up, and you keep one. Works with a mouse or a controller.
- `examples/EndlessMode`: when you win, the game asks whether you want to go deeper.
- For these, a controller now works in a mod's own panels (`modal = true`): the D-pad or stick moves, A presses, and B fires
  `ui.on_cancel`.
- `sam_travel_to_map` and `sam_travel_to_level` go down to floor 250. It was 100.
- The portals behind the bosses and the last one of the game are found by `sam_find_entities` and `sam_get_exit_position`, and
  `player.on_before_exit` says `"victory"` for the last one.

## Repairs

- **Slow motion.** With the game slowed to less than about a third, the camera swung about wildly. It glides now.
- **Custom events.** `sam_fire_hook` dropped the decimals of every number: 1.57 arrived as 1. They arrive whole now. True and
  false still arrive as 1 and 0.
- **A crash in cleared rooms.** `sam_find_entities` could return the player's own first-person hand. A mod that removed
  everything in a room removed that too, and the game could crash.
- **A crash as the game closes.** It happened after everything was saved.
- **Unset controller buttons.** `sam_get_action_binding` gave a made-up name for one. It says there is none now.

**Online, on a bad connection.** All of these could happen in 3.17.0 too:

- A window, HUD line or camera a mod opened could get lost, and stay lost. Now the lost message is asked for again, usually
  within a few seconds.
- `sam_send_packet` could lose a message, though the guide promised it would not. A lost one is now sent again, and they
  arrive in the order you sent them.
- What a mod gave a joining player at the very start of a run could get lost, and so could the first things that player's mods
  said.
- A joining player could load the wrong map when a mod sent the party to a named one.
- A joining player could not command a new companion: its menu closed again at once, or never opened. They could also lose
  sight of its health bar.
- When the news of the next floor came a little late, followers and things made by mods could be invisible to the joining
  player for that whole floor, or missing from their list of companions, and colours, nametags and sizes went missing.
- A summoned creature could stand there a second time on the joining player's screen, frozen.
- A monster that a script spawned and made a follower at once showed the joining player a wrong level and health.

## What changes for existing mods

- Handlers of a custom event that counted on whole numbers now see the decimals the other script sent.
- `sam_find_entities` with `"portal"` now also returns the bosses' portals, which are hidden until they open. Ask
  `sam_is_visible`.
- B on a controller fires `ui.on_cancel` in a modal panel, as Escape does.
- `player.on_before_exit` says `"victory"` for the last portal of the game. For the one in the Sanctum it said `"other"`.
- Two mods can each add an entry to the same item's menu. Before, the second replaced the first.

## Without mods

With no mods loaded the game plays as it did before. One thing you can notice: slow motion you switch on yourself with
`/sam_gamespeed` is smooth now. This was checked by reading every change, not by a test.

## Numbers

406 script functions (7 new) and 110 events (4 new). A player on a stock game is sent no new kind of message. The installer is
the same file as in 3.17.0.

## What has and has not been tested

**In the real game, nobody at the keyboard:** all 125 tests pass in one go on the release build. 7 of them need no game, 85
play alone, and 33 are two copies of the game playing with each other on one PC. In 21 of those 33, messages are lost or
come late on purpose, up to one in five.

**Older tests, run again:** seven test mods from earlier versions had to be started by hand. They now run by themselves and
pass on this build: about 620 more checks of combat, items, the world, stat rules and charged swings, most of them in Lua
and JavaScript side by side.

**A whole mod:** a computer player went through all 24 floors with Runeweaver, a mod made for this version.

**Steam:** the release build was started once with the real Steam.

**Not tested:**

- **Steam's own connection.** The online tests joined by address, not through a Steam invite.
- **Three or four players, two different PCs, and splitscreen.**
- **A game that mixes this version with an older S.A.M.** Everybody should update together.
- **An online save loaded again.**
- **A real controller.** The tests press its buttons through the game's own input.
- **How it looks**, apart from slow motion and one mod's screens. The tests check that things are there, not that they look
  right.

**Known limits:**

- Buttons inside the game's windows need a mouse. For the backpack, offer the same thing in the right-click menu, which works
  with a controller. That menu has no entries from mods while a shop, a chest or a crafting window is open.
- In splitscreen those buttons show only for the player with the mouse and keyboard.
- What you do to a whole kind of item is not saved. Say it in `game.on_game_start`, which also fires when a save is continued.
- A mod's panel does not stop the game. A mod can slow the game while you read, but not online.
