# Gear on allies (new in 3.14.0)

A mod can already make a monster follow a player (`sam_make_follower`, `sam_party_spawn`). This
adds what it could not do with one: read what an ally carries and wears, ask whether it may wear
something, dress and undress it, and move items between a player's backpack and the ally.

Every function and event is in [function-reference.md](function-reference.md) under **Party** and
**item**. This page is the guide. All of it runs on the host: monsters are the host's.

## What an ally is

A creature that follows a player, whichever mod made it. `sam_get_follower_leader(uid)` gives the
player index (0 to 3) it follows, or nil for a wild monster, a player, or a uid that is nothing.

An ally has *pockets* (a list of items it carries) and *worn slots*: helmet, breastplate, gloves,
shoes, shield, weapon, cloak, amulet, ring, mask. Barony counts the pockets as full at 9 items
(5 for an automaton).

```lua
local inv = sam_monster_get_inventory(uid)
-- inv.pockets = { { uid, type, name, count, beatitude, status, identified, equipped, appearance }, ... }
-- inv.worn    = { helmet = { ...same fields... }, weapon = { ... } }   only the slots that are filled
```

Each row also has the number Barony's own AI compares (new in 3.16.0): `attack` for what goes in the weapon
slot, `ac` for what goes in any other, with blessing and condition in it. The tooltip's numbers differ for
some gear, so compare these. A pocket row also has `keep` (see "Only carrying" below).

An item an ally wears is listed under `worn` only, even when the engine also keeps it in the pocket
list.

## The identity rule

The item you move is the SAME item: equipping, unequipping and handing a whole stack to an ally
keep its uid, so a uid you stored still names it. Two exceptions, both because the engine makes a
new item there:

- a part of a stack (`count` smaller than the stack) makes a new item for the part; the rest stays
  under the old uid;
- an item taken out of the pockets into a backpack is placed by Barony's own pick-up, which may
  join a stack. `item.on_ally_transfer_done` tells you the uid it ended up under (`new_item_uid`).

For a player on another machine the item is made new on the ally's side as well (see below).

## Wearing

```lua
local r = sam_monster_can_equip(uid, itemUidOrNameOrType, "helmet")   -- { ok, reason, text }
local r = sam_monster_equip_item(uid, "helmet", itemUid)            -- the item is in the pockets
local r = sam_monster_unequip_to_inventory(uid, "helmet")
```

`can_equip` moves nothing. It checks, in this order, and answers the reason of the first that
fails: `no_monster`, `no_ally`, `bad_slot`, `unknown_item`, `wrong_slot` (a helmet in the shoe
slot), `race` (the species rules the engine itself uses for what a monster can wear),
`cursed_in_slot` (what is worn there is cursed and cannot come off), then
`item.on_before_monster_equip`. `equip_item` adds `not_in_pockets`. `unequip` can answer
`empty_slot`, `cursed` and `pockets_full`. `text` is a sentence you can show a player.

Whatever was worn in the slot goes to the pockets; nothing is dropped.

### A rule of your own

The framework has no rules of its own about who may wear what beyond the engine's. A mod adds
one by listening:

```lua
function on_event(e)
  if e.name == "item.on_before_monster_equip" and e.item_name == "IRON_HELM" then
    e.message = "Only knights wear that."
    return false        -- the caller gets reason mod_veto and your message
  end
end
```

Every mod receives the event: check `sam_party_get_info(e.uid)` or your own tag before deciding
for an ally that is not yours.

## Moving between a player and an ally

```lua
local r = sam_give_item_to_ally(player, allyUid, itemUid, count)   -- from the player's backpack
local r = sam_take_item_from_ally(player, allyUid, itemUid, count) -- from the ally's pockets
```

`count` left out, or 0, is the whole stack. `r` is `{ ok, reason, text, ticket }`. **ok means
accepted, not done.** The outcome arrives as an event with the same `ticket`, so a mod has one
code path (only a run that ends first takes its waiting transfers with it, with no event):

- `item.on_ally_transfer_done { player, uid, ticket, item_uid, new_item_uid, count }`
- `item.on_ally_transfer_failed { player, uid, ticket, item_uid, reason }`

```lua
local mine = {}
local r = sam_give_item_to_ally(0, ally, itemUid, 0)
if r.ok then mine[r.ticket] = true else sam_log("refused: " .. r.reason) end

function on_event(e)
  if e.name == "item.on_ally_transfer_done" and mine[e.ticket] then
    sam_log("moved " .. e.count .. ", now uid " .. e.new_item_uid)
  end
end
```

Nothing moves until the next game tick, so the call is safe from any event handler. Everything is
checked again then, because the game went on in between.

Refused at the call: `no_ally`, `not_owner` (the ally follows someone else, or the player is not
here), `unknown_item`, `equipped` (take it off first), `cursed`, `busy` (that item is already
being moved), `pockets_full`, `backpack_full`, `bad_count`, `stock_peer`.
Failed after being accepted: `ally_gone`, `player_gone`, `item_gone`, `equipped`, `cursed`, `bad_count`,
`pockets_full`, `backpack_full`, `stock_peer`, and for a player on another machine `link_reset` and
`no_answer`.

`backpack_full` is Barony's own test (the backpack has no free slot); it refuses even an item that
would have joined a stack. It is only asked for a player on the host's machine: the host cannot see
the free slots of a backpack on another machine (they depend on that player's own screen layout), so
a take to that player is handed over the way the game hands that player any item.

### A player on another machine

The item is in that player's own game, so the host asks it: it takes the item off itself (the
whole stack or the part) and answers with every field, and the ally's copy is made when the answer
arrives, a few ticks later. `new_item_uid` is then the new pocket item. A take to such a player is
delivered through the game's own pick-up packet, the player's game gives it its own uid, so
`new_item_uid` is 0.

Both need the player's game to run S.A.M (a mod item would arrive as a rock in a stock game), so a
player who has not said hello answers `stock_peer`, and nothing is sent.

The player's game takes the item off at once, as it answers, so it cannot be dropped or put on
while the ally's copy is made. The answer has to
name the item that was asked for, the same type and count; anything else (only a broken or altered
game sends it) makes nothing, on either side.

If the player's connection is repaired while the question is out, the transfer fails with
`link_reset` and the log says the item **may** already have left the player. If their game has not
answered in 5 seconds (an older S.A.M does not know the question, and a game still loading a floor
can be that late), it fails with `no_answer`. Either way an answer that still comes puts the item back in their hands. A player who
leaves gives `player_gone`, and a new run drops the question with no event; those are the cases
where "nothing is lost" does not hold.

## Between two allies (new in 3.16.0)

```lua
local r = sam_move_ally_item(uid, to_uid, item_uid, count)   -- { ok, reason, text, item_uid }
```

From one ally's pockets to another's, when both follow the same player. It is done when the call returns:
there is no ticket and no event. The whole stack (`count` left out or 0) keeps its uid and its `keep` mark;
a part is a new item, and `item_uid` names it. Refused with nothing changed, in this order: `no_ally`,
`same_ally`, `not_owner` (they follow different players), `equipped`, `not_in_pockets`, `busy` (a give or take
is out on it), `bad_count`, `pockets_full`.

## Keeping gear on (new in 3.16.0)

Barony's ally AI picks up gear it rates higher than what it wears and throws the old item on the floor. A mod that
dressed an ally can stop that for one slot (a player's own pickup order, given through Barony's follower menu, still
overrides a lock, and creatures that change weapons in a fight, such as goatmen and insectoids, still do):

```lua
sam_monster_lock_slot(uid, "helmet", true)    -- the ally keeps what it wears there
sam_monster_lock_slot(uid, "helmet", false)   -- back to Barony's own choices
```

A lock belongs to the slot, not the item. It stays when the ally follows its player to another floor (run in game). It
is meant to survive a save and load too: that is read in the code, not run here. An item equipped into a locked slot with `sam_monster_equip_item` is kept just the same, and an item
that leaves the slot comes out unlocked. Emptying the slot (`sam_monster_unequip_to_inventory`, or the item going away)
drops the lock at the end of that frame, and an empty slot cannot be locked (`empty_slot`). A worn item's `locked` in `sam_monster_get_inventory`
says whether its slot is locked.

Underneath it is Barony's own rule for an item a player handed over (the same rule it applies to cursed gear): the
framework sets that flag on the item in every locked slot each tick. The locks are kept in the ally's attribute `samlk`,
which is reserved; a mod must not write it.

## Only carrying (new in 3.16.0)

```lua
sam_monster_keep_item(uid, item_uid, true)    -- carry this, do not use it
sam_monster_keep_item(uid, item_uid, false)
```

A kept item is loot the ally carries for its player. Its pocket row says `keep`, so a mod can leave it alone.
The mark belongs to the item: it goes along when the whole stack moves to another ally, crosses floors, and
is saved. Putting the item on, or taking it back to a backpack, clears it. A part of a stack that is moved is
a new item without the mark. Reasons: `no_monster`, `no_ally`, `not_in_pockets`.

Barony's own creature code leaves a kept item alone too: an automaton does not melt it, a goatman does not
throw or drink it, and no creature takes it in hand or casts from it. The mark also survives a polymorph.
An explicit call from a mod (`sam_monster_equip_item`, `sam_monster_use_item`) still works on it, and so does
the player's own order to a gyrobot to drop its equipment.

The mark is kept in the item's `x` and `y`, which a creature's pockets have no other use for.

## Drinking and reading (new in 3.16.0)

`sam_monster_use_item(uid, item_uid)` makes a monster drink one potion from its pockets. It works
on any monster, ally or not, and runs the game's own potion code with the monster as the drinker,
so the effect and the sound are a player's. One is used up; the rest of the stack stays under the
same uid, and the uid is gone once the last one is drunk.

```lua
local inv = sam_monster_get_inventory(uid)
for _, it in ipairs(inv.pockets) do
  if it.type == sam_item_id("POTION_HEALING") then sam_monster_use_item(uid, it.uid) break end
end
```

It answers `{ ok, reason, text }`. Reasons: `no_monster`, `not_in_pockets` (not there, or worn),
`unsupported` (neither a potion nor one of the scrolls below; polymorph, an empty bottle and the storm potions too) and `refused`
(the game would not let it drink, for example while it vomits; nothing is used up). Bad potions
are allowed: what to drink is the mod's choice. Host only.

With a third argument the monster reads one of four scrolls on what it wears in that slot:

```lua
sam_monster_use_item(uid, scroll_uid, "helmet")
```

| scroll | works on | result, the same as a player's |
|---|---|---|
| `SCROLL_REPAIR` | weapons, armour, most tools, a boomerang, not in the best condition | broken becomes decrepit; else 2 steps better, plus the scroll's blessing; artifacts and a boomerang 1 step |
| `SCROLL_REMOVECURSE` | a cursed item | no longer cursed |
| `SCROLL_ENCHANTARMOR` | any slot but weapon, ring and amulet | +1, plus the scroll's blessing |
| `SCROLL_ENCHANTWEAPON` | the weapon slot, knuckles, spiked gauntlets | +1, plus the scroll's blessing |

More reasons: `bad_slot`, `empty_slot`, `cursed_scroll` (a cursed scroll is never read) and `wrong_target` (it
would do nothing for that item). A refusal uses nothing up. Creatures never identify anything, so unlike a
player's menu it does not ask for an identified item.

## Throwing gadgets (new in 3.19.0)

`sam_monster_throw_item(uid, item_uid, [at])` makes a monster throw one tinkering gadget from its pockets: a
bomb, a decoy, a bot, or a mod item with the trait `tinker_throwable`.

```lua
sam_monster_throw_item(uid, sentry_uid, { x = 12, y = 7 })   -- on a tile
sam_monster_throw_item(uid, bomb_uid, { uid = enemy })       -- at a creature
```

It throws just hard enough to land there, and no further than a player can: about 2 tiles, and a
little more for a bomb. Without the third argument it throws straight ahead. A bot joins the
player the ally follows and counts against the number of bots that player can control. A bomb stays the
monster's own, so its friends do not set it off.

It answers `{ ok, reason, text }`, and a refusal uses nothing up. Reasons: `no_monster`, `not_in_pockets`,
`unsupported`, `broken`, `bad_target`, `too_far`, and for a bot `no_leader` and `bot_limit`. Host only.

## Turning it off

Nothing here changes a game that never calls it, and nothing is sent to a client unless a mod calls
`sam_give_item_to_ally` or `sam_take_item_from_ally` for that player. A stock player can join a
game that uses it.

## What was and was not run

Run: the engine-level checks (real framework code against the real game code, a check for each
feature) for the reasons, the identity rule, curses, species rules, the veto, both directions of
a transfer on the host's own player, and every ticket outcome including the remote-player
protocol against a faked channel. On a Windows build, `tests/mods/ItemMoveTest` passes in a running
game (56 checks), and fails on the shipped 3.12.1 exe, which has none of these calls. The player's
half of a remote give (the item off the player at once, whole or in part) is played on player 0 by
a test probe in the framework's own test suite, whose log check fails on the build that queued the
destroy.
The no-answer timeout and the matching answer are read in the code, not run. `tests/mods/GearLockTest` (36
checks) also passes on a Windows build: the lock, a locked slot refusing a swap that an unlocked one allows, and the
lock after a floor change.

With two copies of the game online (3.16.0): a give and a take with a joiner's own backpack, a move between two allies,
an ally drinking, and a lock on a joiner's ally after a floor change.

Not run: the lock after a save and load (read in the code, not watched); what a client sees of a lock (read in the code);
the `no_answer` timeout; whether other players see an ally's new helmet after the ally is relinked or the game
is saved and loaded (read in the code, not watched).
