# S.A.M Framework v3.16.0

**Tools for companion mods, contributed by RumpleIVSkin.** A mod can now lock an ally's gear, move items between
allies, make one drink a potion or read a scroll, tell a creature how far away to fight, and give it a nametag, a colour
or a line of speech. Panels get item buttons, right-click and Escape, and a lobby card can show a character and a note.
15 new script functions and 5 new events: 380 functions, 102 events. It was reviewed, fixed and tested here before
shipping, this time with two copies of the game playing each other online.

As before, S.A.M adds nothing to the game by itself. All of this waits for a mod that uses it.

## An ally's gear and pockets

- `sam_monster_lock_slot(uid, slot, locked)`: the ally keeps what it wears in that slot instead of swapping it for
  something it finds and rates higher. The lock follows the ally to the next floor and ends when the slot is emptied. A
  player's own pickup order still overrides it, and creatures that change weapons in a fight, such as goatmen, still do.
- `sam_monster_keep_item(uid, item_uid, keep)`: the ally carries the item and does not use it by itself.
- `sam_move_ally_item(uid, to_uid, item_uid[, count])`: from one ally's pockets to another's, when both follow the same
  player. It is done when the call returns.
- `sam_monster_use_item(uid, item_uid[, slot])`: a monster drinks a potion from its pockets (not polymorph or the storm
  potions), or reads a scroll of repair, remove curse, enchant armor or enchant weapon on something it wears, with the
  same result a player gets. A cursed scroll is refused.
- `sam_monster_get_inventory` rows also say `attack` or `ac` (the number the game's own AI compares), `locked` and
  `keep`, and `sam_get_inventory` rows carry `appearance`.

## How a creature fights

- `sam_set_monster_tactics(uid, { keep_distance, approach_to, retreat_below })`: how close it lets a target come, how
  far away it may stay, and at what part of its health it backs off. It works on a follower or an enemy.
- `sam_set_monster_target_uid` has a fourth argument, `attack_now`, to start the fight at once.
- `world.on_monster_spell_cast` fires when a monster casts a spell, and `world.on_monster_healed` when a healing spell
  or a thrown healing potion gives a creature health.

## How it looks and what it says

- `sam_set_monster_nametag(uid, { color, font, glow, range, height, everyone, ... })`: a nametag of its own, for every
  player whose game runs S.A.M, or only its leader. `sam_clear_monster_nametag` puts Barony's own back.
- `sam_set_entity_color(uid, 0xRRGGBBAA[, { model, fire, mode }])`: colours a creature with its limbs and gear, or a
  thing, and the flames it gives off, for every player whose game runs S.A.M. `sam_clear_entity_color` and
  `sam_get_entity_color` go with it.
- `sam_show_speech_bubble(player, uid, text)`: a line in Barony's own speech bubble, for one player.
- `sam_hud_follower_image`: a picture that rides on one follower's bar in the ally list.
- A HUD or panel picture's name can start with `game:` to use one of Barony's own pictures, so a mod never ships a copy.

## Windows and buttons

- `sam_ui_item_button` puts an item in a panel with Barony's own icon and its count, and in a modal panel Barony's own
  item box shows beside it under the mouse. `sam_ui_item_button_style` adds an outline and a small corner picture.
- `ui.on_right_click` is new, for modal panels, and `ui.on_click` says whether Shift was held.
- `ui.on_cancel` fires when a player presses Escape over a modal panel, so a mod can close its window. S.A.M does not
  close it for you. While the inventory, a chest or a shop is open, Escape stays with the game.
- `sam_claim_use("own_follower", "shift")`: Shift (or Ctrl, or Alt) and Use on your own follower goes to your mod as
  `player.on_use_entity`. Use alone still opens Barony's companion menu.

## Lobby cards

- A card takes a `preview`, a character drawn above it in its class's starting gear, and a `note`, up to three short
  lines under it.

## What changes for mods that already use party members

- Party members are drawn in their own colours. Barony's colour swap for recruited monsters now skips them.
- With `carry_on`, while every player is down: a member that goes 10 seconds without landing a hit leaves that fight for
  the exit, and one with no exit it can reach is moved to the nearest one after 20 seconds (`move_to_exit = false`
  turns that off).
- A member that died and is waiting to come back is now kept in a save. Before, a reload lost it.
- `sam_give_item_to_ally` and `sam_take_item_from_ally` refuse a count between 0 and 1. Before, it moved the whole stack.
- Escape over a modal panel goes only to the mod. Before, it closed a map or log window behind the panel.

## Without mods

One thing runs with no mod loaded. A new item now starts with its "a player ordered this" mark off, and its position at
zero. The game left both unset, and the first could make a creature refuse to swap gear for no reason. Everything else
here leaves at once when no mod uses it.

## Numbers

380 script functions (15 new) and 102 events (5 new). Two new framework modules (nametags and colours). S.A.M's own
multiplayer channel has three new messages (a nametag, a colour, a claimed use), sent only between games that run S.A.M.
A player on a stock game is sent no new kind of message; a speech bubble is Barony's own, so they see it too.

## What has and has not been tested

**Online, two copies of the game on one PC, nobody at the keyboard.** New for this release: one copy hosts from the menu
and the other joins by address, and the host's test is told what the joiner's screen shows. `tools/run_mod_test.sh`
has `--host` and `--join` for it.

- `tests/OnlineTest`, 59 checks, with two companions that follow the joiner. On the joiner's screen: the lobby card
  with its preview and note, a nametag through a rename and a floor change, a speech bubble, a follower picture and item
  buttons. The joiner's game also reports the colour set on a companion. Two potions go from the joiner's own backpack to
  one ally, which passes one to a second ally that drinks it, and the joiner takes the other back. A locked slot is still
  locked on the next floor. Left click, right click, Escape and Shift + Use from the joiner each reach the host once, and
  Use alone opens Barony's own menu. (The test holds Shift for the joiner.)
- `tests/OnlineCarryTest`, 10 checks: both players die, the joiner's companion takes the run down a floor, and both
  stand up there, still in the same game.
- `tests/MPTest`, 67 checks of the older multiplayer functions. Two of its checks need a person and were skipped.
- All three also pass with one message in ten thrown away on purpose, apart from the first known limit below, which the
  test names and skips.

**Single-player, in the real game, nobody at the keyboard:** ColorTest 31, GearLockTest 36, HealEventTest 19,
ItemButtonTest 19 and its JavaScript twin 14, MonsterCastTest 17, MonsterTacticsTest 39 and 33, NametagTest 55, PartyCarryTest
21, PocketTest 83 and 17, SpeechBubbleTest 11 and 12, UiCancelTest 14, UseClaimTest 10, PartyTest 54 and ItemMoveTest
56, all in `examples/`.

The rest of the regression script was run on the release build, with no reruns: Hello 11, Speed 41, Settings 88, Loot 90,
Audio 31, Vision 17, Neutral 11 and 3, HelmTwin 55, SpellEffect 15, Follower 60, Addons 27, `QuickWinsTest` 10 as a
Ratkin and 10 as a Skelkin, `MoveTest` 28, `SwayTest` 13, `RootSwayTest` 21, `CompendiumTest` 2, `TauntTest` 4,
`EmoteTest` 3, 3 and 1 for its three races, `MomentumTest` 26, `PartyFixTest` 13, `NoneSpellTest` 6, `BeforeCastTest` 9,
`RaceItemsTest` 5 and 5, `PolymorphTest` 6, their log checks, and the installer layout check 14, with no failures. Vision's
sneaking checks, the tin in both Neutral runs, HelmTwin's checks where the player wears the items, and all of
`ChargeTest` need a person and were not done.

**Not tested:**

- **Steam's own connection.** The online tests joined by address, not through a Steam invite.
- **Three or four players, two different PCs, and splitscreen.**
- **A game that mixes this version with an older S.A.M or a stock game.** Read in the code: both ignore what they do
  not know, but with an older S.A.M as host, a claimed Shift + Use does nothing.
- **A player who joins late, or a host who leaves,** while nametags or colours are set.
- **A waiting party member through a real save and load**, and an online save loaded again.
- **A controller.** A claimed use and Escape over a panel are for the keyboard; right-click has a controller button that
  nobody has pressed.
- **How it looks.** The tests check that things are there, not that they look right, and a colour is only read back.

**Known limits:**

- On a bad connection joined by address, the message that starts a floor change can get lost and arrive after the news
  about the new floor. A joiner's game then ignores their companion for that whole floor, nametag included. This is
  Barony's own handling, which S.A.M does not change; the companion is still there for the host, and the next floor
  makes a new one.
- When a message from S.A.M is lost for good, the joiner's copy starts over after about five seconds, and nametags set
  since come back with that (seen starting over, the return is read in the code).
- Nametag styles and colours are not saved, and tactics and colours end with the floor. Set them again.
- An item button is given a type number, so it can show the wrong item for a player whose mods differ. S.A.M already
  warns when mods differ.
- A colour cannot make true black flames.

Thanks to RumpleIVSkin for the whole feature.
