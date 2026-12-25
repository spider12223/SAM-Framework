# S.A.M Framework v3.17.0

**Towns, things you can use, items that remember, and classes that play by their own rules.** A mod can now send the
party to a town between floors, let players press Use on anything it made, write on a single item, change how fast a
player attacks or how much armour weighs, and recolour the game's interface. Script errors and missing mods do much less
harm than before. 19 new script functions and 4 new events: 399 functions, 106 events.

As before, S.A.M adds nothing to the game by itself. All of this waits for a mod that uses it.

## Towns, exits and safe places

- `sam_travel_to_map("name")` sends the party to any map by name: a town, an arena, a dungeon of your own, or one of the
  game's own maps. A run saved there continues there.
- `sam_spawn_exit(x, y, { map, floor, label, look })` puts a way off the floor on any tile, with your own words over it.
- `player.on_before_exit` fires before the party leaves by a ladder, a portal or a script's exit. Return false to keep
  them, or send them somewhere else instead.
- `sam_travel_to_level` takes a `seed`, so the party can come back to the same rooms. It also accepts floor 0 and the
  floor the party is already on, online too.
- `sam_set_map_flag` sets a floor's own rules, such as `no_digging` and `no_hunger`. `sam_set_monster_allegiance` makes
  one creature peaceful, recruitable or hostile.
- `examples/TownHub` is a town between the floors in one small mod.

## Things players can use, and maps that call scripts

- `sam_set_usable(uid, "Ask for work")` shows your prompt on a creature, a bench, an altar, a chest or a dropped item.
  Use on it fires `player.on_use_entity` with `target` `"usable"`, in place of what Use did before. It lasts for the
  floor, so set it again in `game.on_level_entered`.
- `world.on_map_script`: put `@script @sam=mymod:ambush,3,goblin` in a Text Source in the level editor, and your script
  hears it when the Text Source gets power, or when the floor starts.

## Items that remember

- `sam_set_item_data` and `sam_get_item_data` write on one item and read it back. It stays with that item when it is
  worn, dropped, traded, sold or put in a chest, on the next floor and in the save.
- `sam_customize_item` gives one item its own name, weight and extra lines of text under "View item details", and can
  stop it wearing out.
- `sam_set_item_action` adds your own entry to the right-click menu of every item of one kind, such as "Consume" on
  rocks. A pick fires `player.on_item_action`.

## Classes that play by their own rules

- `sam_set_attack_speed`: how fast a player swings, draws and reloads.
- `sam_set_worn_weight`: how much of its weight worn gear has. 0 makes the heaviest armour weigh nothing.
- `sam_set_body_scale`: draws a player or a creature larger or smaller. Looks only; the hitbox stays.
- `player.on_before_shot`: a bow, sling or crossbow is about to fire. Return false and nothing leaves it, so a mod can
  make a gun of its own.
- `sam_deal_damage` and `sam_deal_damage_typed` take a player. A living player then gets the kill and its XP. With a
  player, `sam_deal_damage` also breaks doors, chests and furniture.
- Items: `cannot_unequip`, `hides_identity` (shopkeepers do not know the wearer) and `dual_wield` (a second one is held
  in the other hand; what it does there is up to your script).
- Classes: `default_race` picks a race together with the class. The player can still choose another.
- Races: `can_push_boulders`.
- Monsters: `limb_models` gives a monster built on a creature with arms and legs, such as a human or a skeleton, a head,
  body, arms and legs of its own. They move as that creature's do. It is used in place of `model`, not with it.

## The game's interface

- `sam_set_ui_color` recolours any of its pictures, and `sam_set_ui_image` swaps one, while the game runs.
  `examples/NeonHotbar` is one line.
- `sam_hud_font` picks the font of a HUD text.

## Repairs

- **Script errors.** An error now skips the one call it happened in. After three errors in the same event, that event is
  off for that script until the next floor. Before, one error could stop the whole script. A loop that never ends, or
  full memory, still stops it at once.
- **Misspelt names.** When a mod loads, `sam_log.txt` names each `sam_` function that does not exist, and each event name
  that looks like a misspelling, with the file, the line and, when one is close, the real name.
- **Damage inside damage.** Damage a script dealt while another hit was being handled could use the other hit's number.
  It is now the number the script asked for.
- **Class checks.** The new `sam_is_class(player, class)` takes a class's id, its display name or a vanilla name. The Mod
  Builder's "is playing a class" block uses it; before, the block never matched a custom class.
- **Saves.** Classes, spells and effects are now found again by name, as items and races already were. What a missing mod
  added is kept in the save and comes back when that mod is on again; before, saving without the mod lost it. For
  classes, spells and effects this works once the game has been saved with 3.17.0.
- **HUD bars.** `sam_hud_bar` answered true but never drew anything. It draws now.
- **On screen.** The main menu's S.A.M badge says when something in a mod did not load. When part of a script is
  switched off during a run, a message in the game names the mod. Loading a save that needs a missing mod asks first.
- **Online.** A value a mod put back to normal could stay wrong on a joiner's screen after a bad connection. Fixed for
  colours, nametags, use prompts, labels and everything new here.
- **Blocked spawns.** `sam_spawn_monster` with a mod's own monster now says when the tile was blocked. Before, it said
  the monster did not exist.

## Mod Builder and installer

- Importing a mod keeps every file in it, also scripts and files the builder cannot edit.
- A new ability in a class or race script starts with "is playing this class" or "is playing this race".
- The Monster Editor has boxes for a creature's own body parts, and the Class, Item and Race Editors have the new options.
- The installer keeps a copy of every original version of the game it replaces, not only the first.

## What changes for existing mods

- A script that used to stop at its first error now goes on, so code after that point may run for the first time.
- A script that compares `sam_get_class` with its own class's display name, and never uses the class's id, now gets the
  display name back, so its check works.
- A HUD bar an older mod asked for now shows up on screen.

## Without mods

Nothing here changes a game with no mods loaded. Each place S.A.M touches stops at its first check, or gives back the
game's own value. The one thing you can meet is a save made with mods: S.A.M then says which mods are missing and keeps
what they added. This was checked by reading every change, not by a test.

## Numbers

399 script functions (19 new) and 106 events (4 new). A player on a stock game is sent no new kind of message.

## What has and has not been tested

**Single-player, in the real game, nobody at the keyboard:** all 65 runs of the regression script pass on the release
build, with their log checks. New in this release: TownTest 46 and its JavaScript twin 14, TownHubTest 14 as a human and
14 as a goblin, UsableTest 15, MapScriptTest 9, ItemDataTest 30 and 4 after continuing the save, KitTest 49, 13 as an
archer and 3 after continuing, ScriptRulesTest 18 for each of two classes, RemapTest 8, 11 and 11 (a save loaded with
and without a mod), HudThemeTest, and ProblemsTest.

**Online, two copies of the game on one PC, nobody at the keyboard:** all seven tests pass, each also with one message in
ten thrown away on purpose: OnlineTest 59, OnlineCarryTest 10, MPTest 67, TownOnlineTest 23, UsableOnlineTest 9,
ItemDataOnlineTest 19 and KitOnlineTest 14.

**A real mod:** the seven classes of a published S.A.M mod each played through six floors by themselves, on the build just
before this one.

**Not tested:**

- **Steam's own connection.** The online tests joined by address, not through a Steam invite.
- **Three or four players, two different PCs, and splitscreen.**
- **A game that mixes this version with an older S.A.M.** Everybody should update together.
- **An online save loaded again.**
- **How it looks.** The tests check that things are there, not that they look right. That goes for HUD bars and fonts,
  prompts, tooltip lines, the item menu entry, larger players and a monster's own body parts.
- **A controller.**

**Known limits:**

- A joiner's own game takes the arrow from the quiver before the host is asked, so a shot refused by
  `player.on_before_shot` still costs a joiner that arrow.
- Attack speed, worn weight and the menu entry are not saved. Set them in `game.on_game_start`, which also fires when a
  save is continued. Body size also goes at every floor change, so set it in `game.on_level_entered` too.
- On a very bad connection, S.A.M's own messages can pause for 5 to 10 seconds while it starts them over. What a mod
  changed then arrives late. 3.16.0 does the same.
- Item data does not work on tomes, readable books, mail scrolls, robots, a scepter, a feather, a loot bag or spells.
