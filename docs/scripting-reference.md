# Scripting reference

What your script can be told, what it can decide, and what it can change.

> **Looking for a specific function?** This page is a guide, organised by what you are trying
> to do. For the complete list of every function and event, with arguments and return values,
> see **[function-reference.md](function-reference.md)**. That page is generated from the API
> definition, so it is never out of date, and every function and event there ends with a
> **Multiplayer:** line. For co-op as a whole, see **[multiplayer.md](multiplayer.md)**.

A script is a `.lua`, `.js` or `.ts` file. Put it next to a class or item JSON with the same
name, or call it `main.lua` at your mod's root and it loads on its own.

```lua
function on_event(e)
  if e.name == "player.on_kill" then
    sam_log("killed something")
  end
end
```

---

## The two kinds of hook

**Notifications** tell you something happened. You react; the game carries on regardless.

**Decisions** ask you what should happen. Return `false` and the game **skips what it was
about to do**. Return anything else, or nothing at all, and it proceeds as normal.

```lua
function on_event(e)
  if e.name == "player.on_item_use" and e.item_type == my_bomb then
    do_my_own_thing()
    return false        -- the game does NOT run its own item-use code
  end
end
```

Only a literal `false` cancels. Returning `nil`, `true`, or nothing means "carry on", so a
script written before decisions existed behaves exactly as it always did.

Every handler still runs even after one cancels, so two mods watching the same event both
see it and neither can silently starve the other.

### Hooks you can cancel

| Hook | Returning false means |
|---|---|
| `player.on_item_use` | Don't run the item's normal use behaviour |
| `player.on_before_item_pickup` | Refuse the pickup; the item stays on the floor |
| `player.on_spell_cast` | Stop the cast: no bolt, no fizzle. Nothing is spent in multiplayer, but in single-player most of the mana is already gone (the casting animation spends it first) |
| `world.on_item_deployed` | Don't build the engine's gadget; you built your own |

Everything else is a notification. Returning `false` from one does nothing.

---

## New in 2.8: combat

Twenty-nine functions and two hooks, chosen by reading Barony's damage code rather than by
guessing what a combat API ought to contain. Three of them close gaps that had been quietly
costing mods real capability.

### Healing was unreachable

`sam_deal_damage` forces its amount negative, so both signs damage. There was no relative heal
at all: the only route was `sam_set_stat(player, "HP", n)`, which makes you read, add and clamp
by hand, and does not exist for a monster that is not `actMonster`.

```lua
local restored = sam_heal(uid, 20)   -- returns what LANDED, not what you asked for
```

Health is clamped to the maximum, so a 20-point heal on something three short of full restores
three, and `restored` says so. A lifesteal effect needs the real number.

### Damage that respects what the target is

```lua
local dealt = sam_deal_damage_typed(uid, 10, "magic")
```

Ten magic damage is five against something that halves magic and twenty against something that
doubles it, without your script needing to know which. Both stages the engine applies are
applied here, in its order: the species damage table, then live effects like blood ward and
sanctuary.

**Barony's damage types are weapon classes, not elements.** There is no fire, ice or lightning
axis anywhere in the damage funnel. The seven are `sword`, `mace`, `axe`, `polearm`, `ranged`,
`magic` and `unarmed`. A mod that wants fire damage picks a class and keeps its own label.

### Reading the combat maths

Every one of these takes a uid, and answers `nil` for anything that is not a creature rather
than 0, because a door does not have zero health, it has none.

| Function | Answers |
|---|---|
| `sam_get_hp` / `sam_get_max_hp` | health, for any creature by uid |
| `sam_get_mp` / `sam_get_max_mp` | mana, the same way |
| `sam_get_attack` | the melee attack figure the engine would use |
| `sam_get_ranged_attack` / `sam_get_thrown_attack` | the same for bows and throws |
| `sam_get_bonus_attack_vs` | extra attack against one specific target |
| `sam_get_damage_resist` | the multiplier a creature takes a weapon class at |
| `sam_get_magic_resist` | the raw magic-resistance point count |
| `sam_preview_damage` | what a swing would deal, dealing nothing |
| `sam_get_regen_interval` / `sam_get_healring` | natural regeneration, exposed for the first time |

`sam_get_hp` fills a real gap: `sam_get_stat` takes a player index and `sam_get_monster_stat`
refuses anything that is not a monster, so a uid out of `sam_find_entities` could not reach
another player's or a companion's health at all.

`sam_get_stat` now also works on a **client**, for that client's own player. Its refusal used to
be the whole function, which was stricter than the facts: a client holds a correct
`stats[clientnum]` because the engine's own health and mana packets write into it. Every other
player index stays refused, because a client is not sent those at all and would read zeroes.

### Mana, with the verbs health already had

```lua
sam_mod_mp(uid, -3)        -- relative, returns the new total
sam_consume_mp(uid, 5)     -- spends ONLY if affordable; false and nothing taken otherwise
sam_drain_mp(uid, 5)       -- takes what it can, and the rest out of HEALTH
```

`sam_drain_mp` can kill. That overdraw is the point, it is how a blood-magic cost is expressed,
and it has its own name rather than hiding inside `sam_mod_mp` behind a negative number.

### Blocking, parrying, and aggro

`sam_is_defending` has existed since 1.2 with no way to cause it. `sam_set_defending` is the
other half: **and it lasts one frame**. The engine writes that field from the block input every
single frame, so your value is an override for the current frame, not a latch: set it just
before reading combat maths, or re-apply it from a per-frame handler. `sam_is_parrying` /
`sam_set_parry` expose a field nothing could see, though the engine has always used it to
produce parried damage. They are for players; `sam_monster_parry(uid)` (new in 3.19.0) makes any other
creature with a melee weapon parry, and `world.on_monster_attack_start` tells you when to.
`sam_monster_defend(uid, ticks)` (new in 3.19.0) makes it hold its shield up for a time, and
`sam_set_monster_sneaking(uid, on)` (new in 3.19.0) makes others notice it as late as a sneaking player.
`sam_monster_throw_item(uid, item_uid, at)` (new in 3.19.0) makes it throw a bomb, a decoy or a bot from its pockets.

```lua
sam_set_monster_target_uid(guard_uid, intruder_uid)
```

`sam_set_monster_target` takes a player **index**, so it can only ever aim a monster at a player.
Monster-versus-monster aggro was unreachable even though the engine method accepts any entity.
`sam_get_monster_target_uid` reads it back. The older `sam_get_monster_target` answers a player
**index** and `-1` for everything else, so it is structurally blind to a monster hunting a
monster: the new writer had no reader at all until the test mod could not assert its own round
trip. `sam_clear_monster_target` passes the engine's refusal straight through: `false` means "it would
not let go", not "nothing happened". `sam_alert_allies` wakes the room.

### Consequences

`sam_break_armor` gives `player.on_item_broken` a cause, and with no slot named it uses the
engine's own picker, so the odds and exclusions match a real hit. `sam_gib` throws a chunk off a
creature (the one member of the spawn family `sam_spawn_particle` could not carry: a gib takes a
parent, not a position). `sam_obituary` gives a scripted kill a proper death message and credits
the killer, which `sam_kill_monster` never did.

`sam_revive_player` brings a dead player back at half health. **It works for a player whose body
this machine owns**: singleplayer, and the host's own slot. A remote client is refused and says
so, because reviving in Barony is client-initiated and driving it the other way leaves that
machine still rendering a ghost.

### A whole species' resistance

```lua
sam_set_species_damage_resist("skeleton", "mace", 2.0)   -- maces shatter bone
sam_set_species_damage_resist("slime", "sword", 0.25)    -- swords barely cut
```

Every creature of that species, now and later. `1.0` is normal, `2.0` is double. Cleared when your
mods unload, and undone with `sam_clear_species_damage_resist`.

**It cannot grant immunity.** Your number only seeds the multiplier; the engine runs its own
bonus pool over it and floors the result at `0.1`, so the least any species can be made to take
is a tenth. Pass `0` and you get `0.1`. For real immunity use `sam_set_damage_immune`, or veto
`on_before_damage` or `on_damage_multiplier`.

Host-side and **not synced**: the damage is computed on the host so the game plays correctly for
everyone, but a client's character sheet reads its own copy of the table and will show vanilla
numbers while taking modded damage.

### The two new hooks

**`on_damage_multiplier`** is the one to reach for when you want to change how much damage
something takes as a rule, rather than one hit at a time. It fires at the single point every
damage path goes through, so melee, arrows and every spell all arrive here.

```lua
function on_event(e)
  if e.name == "on_damage_multiplier" then
    if sam_get_monster_type(e.target_uid) == "skeleton" and e.damage_type == 1 then
      sam_add_damage_multiplier(1.0)      -- +100% mace damage to skeletons
    end
  end
end
```

Positives **add** and negatives **multiply**, which is Barony's own rule for its bonus pool: two
mods each contributing `+0.2` give +40%, and two each contributing `-0.5` give a quarter rather
than nothing. `e.multiplier_x1000` carries the current value in thousandths (the event bus holds
whole numbers only) and can be assigned directly for an absolute override; returning `false`
makes the hit do nothing.

**`player.on_before_hit`** fires when a player's melee swing has connected and the damage is
decided but not yet applied. It is the only place in the engine where the attacker, the crit
state and a writable damage figure are all available at once:

```lua
if e.name == "player.on_before_hit" and e.backstab == 1 then
  e.damage = e.damage * 3      -- assassin
end
```

`e.backstab` and `e.flanking` are Barony's nearest thing to a critical hit and die as stack
locals everywhere else, so this is the only way to see one. `e.attacker_uid` is real here, unlike
`on_before_damage` where it is always 0: the engine's damage funnel carries no attacker, which
is why every older damage event reports zero and still does.

**Charged swings.** Holding the attack button winds a swing up. Both `player.on_before_hit` and
`player.on_hit` say how far: `e.charge` runs from 0 to `e.max_charge`, and `e.fully_charged` is 1
when the swing was held all the way. `max_charge` is 30 unless the Ensemble flute shortens it, so
compare against it rather than against 30. A fully charged swing already does double damage in
vanilla (a rapier a little more), and `e.damage` includes that.

```lua
if e.name == "player.on_before_hit" and e.fully_charged == 1 then
  e.damage = e.damage + 5                          -- a heavier blow on top of the doubling
end
if e.name == "player.on_hit" then
  local wound = e.charge / e.max_charge            -- 0.0 to 1.0
end
```

The order for one melee swing is `on_damage_multiplier`, then `player.on_before_hit`, then
`on_before_monster_damage`, then `player.on_hit`.

---

## New in 2.5: models at runtime, and richer bodies

### Changing a model while the game runs

Nothing could change a model after spawn before this, which ruled out transformations, boss
phases, damage states and armour that visibly upgrades.

`sam_set_model(uid, "ns:model")` gives any entity a model by id. `sam_clear_model(uid)` puts it
back to whatever it would otherwise draw. `sam_get_model(uid)` returns the id a script set, or
nil. What crosses the wire is the **id**, never a model index, so machines with different mod
orders agree; every player sees the change.

`sam_set_scale(uid, s)` scales an entity. In multiplayer it is clamped to 1.99 with a warning,
because Barony quantises scale on the wire in steps of 1/128 with a cap just under 2: anything
larger would look right to you and be wrong for everyone else.

`sam_set_visible(uid, shown)` hides a model without touching the entity, so it still collides
and still acts. It **refuses** on players, monsters and ground items, whose visibility the game
rewrites every frame: use `sam_apply_effect(uid, "INVISIBLE", ticks)` for a creature. On props,
spawned entities and companions it works, custom model or not. (It used to refuse anything with
a custom body; it no longer does, so there is no reason to `sam_clear_model` first.)

### Custom monster bodies now reach every player

A custom body used to be visible only to the host, because a client holds no stats for an
ordinary monster and so could not tell what it was. The host now announces the body by **name**
and each machine resolves it against its own registry. A client that does not have the mod
falls back to the base creature, which is the correct outcome rather than a desync.

`/sam_bodies` reports what this machine resolved, announced and received: run it on the host
and on a client to tell "the host never sent it" apart from "the client could not resolve it".

### New JSON

| Where | Field | What it does |
|---|---|---|
| race | `first_person` | `{ arm, hand_left }`: what YOU see of your own body. Local only. |
| race | `extra_limbs` | Up to 13 extra limbs: a tail, wings, horns. Seen by every player. |
| race | `limb_models.<slot>` | May now be an object: `{ model, scale, offset, pitch, roll }`. |
| monster | `body.cast` | Shown while casting. Seen by every player. |
| monster | `body.death` | Shown on the corpse poof. Host-side only for now. |
| item | `model_states` | `broken` / `cursed` / `blessed` / `unidentified` world models. |
| item | `model_fp_states` | The same for the first-person view. |

Item states are checked most specific first: **broken, then unidentified, then cursed, then
blessed**. Unidentified deliberately outranks the two beatitude states, because a player who has
not identified an item is not supposed to learn from its model whether it is blessed or cursed.


## New in 2.4: the creature toolkit

### Monsters

`sam_spawn_monster(x, y, "ns:monster")`: the third argument now takes **your mod's own
monster id** as well as a vanilla species name. It summons the variant's base creature and
then runs the same routine the dungeon generator uses, so the stats, equipment, traits,
body model and followers you declared all arrive with it. Returns the uid, or nil if that
id was never declared.

`sam_set_monster_name(uid, "Grimt the Proof")`: renames a living creature. **Host-side
only**: clients hold no Stat for an ordinary monster, which is also why
`sam_get_monster_name` already returns nil on a client. For an enemy that is enough: the
host's own enemy HP bar and combat messages carry the new name to every player. A
**follower** is the exception, because its name is drawn on its owner's own machine from a
copy the engine sends once when it is recruited: S.A.M now carries the rename there too, so
a renamed pet shows correctly in its owner's ally panel and nametag if that owner runs
S.A.M. Vanilla has no rename packet, so an owner without S.A.M keeps the old name.
Also note Barony treats a name containing `lesser`, `young`, `enslaved`,
`damaged`, `corrupted`, `cultist` or `encased` as generic and falls back to the species
name: vanilla behaviour, but surprising if your epithet table contains those words.

`sam_monster_equip(uid, slot, item [, beatitude [, status [, count]]])`: puts a real item
into one of the ten slots: `helmet breastplate gloves shoes shield weapon cloak amulet ring
mask`. It is worn, used in combat, and dropped when the creature dies. Anything already in
the slot is dropped on the floor rather than lost. Takes a vanilla name or a custom
`ns:item`. `sam_monster_unequip(uid, slot)` drops what is there.

`sam_attach_behavior(uid, "name")` / `sam_detach_behavior(uid)`: runs a registered
behaviour every tick for one **living** monster, **after** its own AI rather than in place
of it. This is the difference from `sam_register_behavior`, which replaces `behavior`
outright: correct for an entity you created, fatal for a monster, because it would delete
its AI, its death handling and its drops. Register the function with
`sam_register_behavior` first.

### Reading the run

`sam_get_seed()`: the run seed. Stable for the whole run, identical on host and clients,
0 on the main menu.

`sam_random(stream, lo, hi)`: an integer in `[lo, hi]` from a stream seeded by the run
seed, your namespace and the stream name. Two machines draw the same number without
sending anything, so a roll is safe to act on in co-op. It never touches the engine's own
dice: drawing from those would shift every later engine roll and change the dungeon.
`math.random` gives a different answer per machine and must not decide anything the world
can see.

`sam_get_flag(name)`: a lobby setting: `cheats friendlyfire minotaurs hunger traps
hardcore classic keep_inventory lifesaving assist_items`. Returns a boolean, or nil for an
unknown name. Valid on clients.

`sam_is_ghost(player)` / `sam_is_spirit_ghost(player)`, whether a player is a ghost that
can act, and whether that ghost is Project Spirit (the player is still alive) rather than
death. Use the second to avoid paying out a death reward to a living caster.

`sam_list_data_keys()`: the key names this mod has written with `sam_save_data`.

### Events

| Event | Cancellable | Fields |
|---|---|---|
| `player.on_became_ghost` | no | player, uid, x, y, spirit |
| `player.on_callout` | **yes** | player, cmd, type, target_uid, x, y, help_flags |
| `player.on_before_revive` | **yes** | player, floor, keep_gear |
| `world.on_before_chest_open` | **yes** | player, chest, x, y |
| `player.on_game_over` | no | player, tutorial, survived, placement, made_top |

`player.on_callout` carries the callout type Barony already computes for every ping (33 of
them, from TRAP and CHEST through SECRET_EXIT and NPC_ENEMY). Refusing it stops the ping
before it is sent.

`player.on_before_revive` fires at the one place Barony's co-op death rule actually
happens: the block that frees all ten equipment slots, purges the inventory and stands the
player up on the next floor. Refuse it and that rebuild is skipped.


## Hooks you can change the number of

Some hooks hand you a value the engine is about to use. Rewrite it and the game uses yours.

| Hook | Rewrite with |
|---|---|
| `on_before_damage` (player takes damage) | `sam_modify_damage(player, n)` |
| `on_before_monster_damage` | `sam_modify_monster_damage(n)` |
| `player.on_xp_gained` | `sam_modify_value(n)` |

```lua
if e.name == "on_before_monster_damage" and is_undead(e.monster_type) then
  sam_modify_monster_damage(e.damage * 2)   -- smite
end
```

Setting damage to `0` negates the hit entirely. Values are clamped at zero: you can't heal
something by passing a negative.

> `sam_modify_value` is the general form used by newer hooks. The two damage functions are
> older and specific. Calling the wrong one is a no-op and logs a warning telling you which
> hook you're actually inside.

---

## Moving a player from a script (new in 3.8.0)

`sam_set_position`, `sam_move_entity` and `sam_apply_force` place or shove a player: the body changes place
without walking, and none of them can turn the player or press Use. These four go through the game's own
controls instead, so walking with the walk animation, turning, and picking something up with Use work as for
a real key press (tried in the game). Footsteps and Attack go through the same code too, but were only read
in it.

| function | what it does |
|---|---|
| `sam_hold_input(player, action [, strength])` | holds a game action down until released |
| `sam_press_input(player, action [, ticks])` | taps it: held for `ticks` game ticks (default 3), then let go |
| `sam_release_input(player [, action])` | lets go of one action, or of all of them |
| `sam_set_facing(player, yaw)` | turns the player to face an angle, the number `sam_get_facing` gives |

The actions are the game's Controls names: `Move Forward`, `Move Backward`, `Move Left`, `Move Right`,
`Turn Left`, `Turn Right`, `Look Up`, `Look Down`, `Quick Turn`, `Use`, `Attack`, `Cast Spell`, `Defend` and
`Sneak`. `strength` (0 to 1) sets how fast `Turn Left` and `Turn Right` turn. The player's own keys keep
working alongside a held action.

A button that walks the player who pressed it two seconds forward, turns them around and presses Use:

```lua
local steps, who = nil, nil
function on_event(e)
  if e.name == "on_action_pressed" and e.action == "mymod:auto_walk" then
    who = e.player
    steps = { { "walk", 100 }, { "turn" }, { "use" } }
    sam_hold_input(who, "Move Forward")
  end
end

function on_tick(e)
  if not steps then return end
  local s = steps[1]
  if s[1] == "walk" then
    s[2] = s[2] - 1
    if s[2] > 0 then return end
    sam_release_input(who, "Move Forward")
  elseif s[1] == "turn" then
    local f = sam_get_facing(who)   -- nil if the player has no body right now
    if f then sam_set_facing(who, (f + math.pi) % (2 * math.pi)) end
  elseif s[1] == "use" then
    sam_press_input(who, "Use")
  end
  table.remove(steps, 1)
  if #steps == 0 then steps = nil end
end
```

(`mymod:auto_walk` is an action registered with `sam_register_action`. `on_tick` runs once per game tick,
50 to a second.)

* A hold lasts until you release it or a new run starts. Release it, or the player keeps walking into a
  wall.
* A held `Use`, `Attack`, `Cast Spell`, `Defend`, `Sneak` or `Quick Turn` also counts as held for
  `sam_is_action_held`, and fires `on_action_pressed` when it goes down and `on_action_released` when it
  ends, like the real key. A handler that presses `Use` when `Use` is pressed is not called again by its own
  press (the action is already down; the hold just lasts longer), but one that presses `Use` when `Use` is
  released calls itself again and again.
* A player on a game controller moves, turns and looks with the stick, so a held Move, Turn or Look action
  does nothing for them. `Use`, `Attack`, `Cast Spell`, `Defend`, `Sneak` and `Quick Turn` work for them too.
* Otherwise the game treats a held action as it treats the real key, so where the real key does nothing (the
  game paused, for example) a held one does nothing either. No key needs to be bound to the action.
* `sam_set_facing` turns only left and right. To pick up something on the floor, hold `Look Down` for a
  moment before pressing `Use`.
* In multiplayer each of these runs on the machine the player plays on, where their buttons are read; the
  host's call about a joiner is carried there. A call made by a script on a joiner's own machine is refused.

### Stopping a player dead (new in 3.13.0)

`sam_stop_momentum(player [, ticks])` clears a player's momentum: their walking, forward and sideways alike,
the push a heavy crossbow's recoil gives, and any knockback. `sam_set_move_speed` only scales new steps, so a
player who lets go of the keys slides on until the game's drag wears the momentum off (about a fifth of a tile
in the 12 ticks after letting go, in the test). With `ticks` (50 to a second) the player is kept stopped for that
long, so held movement keys move them nowhere. A new call replaces the hold, and a call without `ticks` ends
one early. The ticks are the game's own (a pause uses none of them), and a hold ends early if the player dies
or takes the stairs. Scripts can still move a stopped player: `sam_move_entity` keeps its collision checks and
`sam_set_position` still places them. Everything that PUSHES the player is cancelled with the walking, though:
during a hold `sam_apply_force`, a knockback and the game's own dash move them nowhere, and a shove made just
before the stop in the same tick is wiped too. So a leap during a hold moves the player with `sam_move_entity`,
as below. The player can still turn, attack, cast and use things.

A leap that carries the player two tiles forward over half a second, with no leftover walking to push them
off its path:

```lua
local leap
function on_event(e)
  if e.name == "on_action_pressed" and e.action == "mymod:leap" then
    local f = sam_get_facing(e.player)   -- nil if the player has no body right now
    if not f then return end
    sam_stop_momentum(e.player, 25)      -- held still for 25 ticks, half a second
    leap = { who = e.player, dx = math.cos(f) * 2 / 25, dy = math.sin(f) * 2 / 25, left = 25 }
  end
end

function on_tick(e)
  if not leap then return end
  sam_move_entity(sam_get_player_uid(leap.who), leap.dx, leap.dy)   -- slides along walls, never through
  leap.left = leap.left - 1
  if leap.left == 0 then leap = nil end
end
```

Like the functions above, it runs on the machine the player plays on, where their movement is worked out: the
host's call about a joiner is carried there. Seen in the game in singleplayer (`tests/mods/MomentumTest`, with a
JavaScript twin): the stop after walking forward, the hold and when it ends, `sam_move_entity` during a hold, and
shoves with `sam_apply_force`. Walking sideways, the recoil of a heavy crossbow, a knockback from a hit, the game's
own dash and `sam_set_position` during a hold, a new call with ticks replacing a hold, a death or a floor change
during a hold, a pause, and multiplayer were read in the code, not tried.

## Every event

Fields vary per event; `sam_log(e.name)` inside your handler and read the log if unsure.

### Player

`player.on_attack_start` `player.on_hit` `player.on_miss` `player.on_kill`
`player.on_block` `player.on_damage_taken` `player.on_death` `player.on_level_up`
`player.on_xp_gained` `player.on_gold_collected` `player.on_hunger_change`
`player.on_floor_change` `player.on_player_joined` `player.on_player_left`
`player.on_player_revived` `player.on_proficiency_increased`
`player.on_use_entity` (from 3.16.0: only for a use a mod claimed with `sam_claim_use`, or on something
it opened with `sam_set_usable`)

### Items

`player.on_item_use` `player.on_before_item_pickup` `player.on_item_pickup`
`player.on_item_dropped` `player.on_item_broken` `player.on_item_identified`
`player.on_equip` `player.on_unequip` `player.on_item_bought` `player.on_item_sold`
`player.on_shop_entered` `player.on_item_action` `player.on_item_picked` (new in 3.18.0)

> `on_before_item_pickup` fires **before** the item enters your inventory and can refuse it.
> `on_item_pickup` fires **after** a successful world pickup and is a notification. They are
> different moments: don't assume one is an alias of the other.

### Magic and effects

`player.on_before_spell_cast` `player.on_spell_cast` `player.on_spell_failed` `player.on_spell_learned`
`player.on_effect_applied` `player.on_effect_removed` `player.on_effect_expired`
`player.on_status_effect_tick` `player.on_poison_tick` `player.on_bleed_tick`

#### A custom spell that does something new

A spell's JSON picks one of the 21 built-in payloads, so a bolt, a spread or a status is as far as
JSON goes. For anything else (summoning, a teleport, a heal), give the spell any payload and
`"projectile_type": "none"`, so the cast sends nothing (from 3.14.1), and let a script do the work
from `player.on_spell_cast`. The cast goes on as any other and spends its mana:

```lua
local SPELL = "mymod:summon_rats"        -- the id in the spell's JSON

function on_event(e)
  if e.name == "player.on_spell_cast" and e.spell_name == SPELL then
    local x, y = sam_get_position(sam_get_player_uid(e.player))
    for i = 1, 2 do
      local rat = sam_spawn_monster(x, y, "rat")      -- returns the uid; a wild rat for now
      if rat and not sam_make_follower(e.player, rat) then
        sam_remove_entity(rat)            -- refused (over the follower cap): do not leave a wild rat behind
      end
    end
  end
end
```

* `e.spell_name` is the id the spell's JSON declared, `"mymod:summon_rats"` (before 3.5.0 it was
  an internal name like `spell_sam_mymod_summon_rats`). A vanilla spell answers with the
  engine's name, such as `"spell_forcebolt"`.
* The player has to know the spell: put its id in a class's or race's `starting_spells`, or call
  `sam_grant_spell`. Otherwise the event never fires.
* Returning `false` from `player.on_spell_cast` stops the cast, but it does not give the mana back in
  single-player, where the casting animation has already spent most of it. To refuse a cast so that it
  costs nothing, return `false` from `player.on_before_spell_cast` (below).
* (new in 3.15.0) `"damage_max": 0` means the bolt does no damage. Before, 0 was read as left out and the
  bolt did its payload's own damage. Leave `damage_max` out to keep the payload's damage. A bolt that hits
  still counts as an attack, so a monster it hits turns on the caster, as with any attack spell.
* **Spawned monsters are wild until you recruit them.** `sam_spawn_monster` and `sam_spawn_monsters`
  make ordinary monsters that hunt the player. `sam_make_follower(player, uid)` turns one into a
  real follower, the way the Scroll of Summon does: on the player's side, in the follower list, on
  the ally panel. Spawn with `sam_spawn_monster`, which returns the uid (`sam_spawn_monsters` returns
  only a count). It returns `false` for a boss, a shopkeeper, a monster that already has a leader,
  and when the player already leads as many followers as their Leadership allows (4 below
  Leadership 60, 6 from 60, 8 from 80). The Scroll of Summon ignores that cap and this does not, so
  the recipe above removes a rat that was refused. A monster variant with
  `"force_player_recruitable": true` is the other route: it does not attack, and the player
  recruits it by pressing Use. (`sam_make_follower` is new in 3.5.0.)
* A custom spell can apply a status of your own: put the effect's exact id (for example
  `"mymod:plague"`, lowercase, with the namespace) in the spell's `on_hit_effect`. A misspelled id
  applies nothing and leaves one warning line in `sam_log.txt`.
* (new in 3.15.0) `"on_hit_effect": "EFF_POLYMORPH"` really polymorphs, the way the game's polymorph potion
  does: a monster it hits turns into a random other monster, for good, and a player takes a random
  monster's form for `on_hit_duration` ticks (5 seconds if left out). Bosses, shopkeepers and the other
  monsters the game never polymorphs are left as they are, and the caster reads "had no effect". On a monster these
  are the game's own polymorph rules: species immunities and `on_before_effect_applied` are not asked. It
  happens on the host a moment after the hit (the game deletes the monster it replaces). Before, a monster
  only got the status icon and stayed what it was.

#### Refusing a cast before it starts (new in 3.15.0)

`player.on_before_spell_cast` fires when a player starts a cast, after the game's own refusals (not enough
mana or gold, paralysed or asleep) and before anything else: no gold or mana is taken, the casting animation has not
started, and nothing has been sent. Return `false` and the cast never begins, in single-player and online
alike, and `player.on_spell_cast` does not fire. A spell that needs conditions checks them here and does its
work in `player.on_spell_cast`. A leap that needs light armour, a gap in front and floor beyond it:

```lua
local LEAP = "mymod:leap"
local HEAVY = { STEEL_BREASTPIECE = true, IRON_BREASTPIECE = true, CRYSTAL_BREASTPIECE = true }

-- The tile `steps` tiles in front of a player, from where they stand and the way they face.
local function ahead(player, steps)
  local x, y = sam_get_position_precise(sam_get_player_uid(player))
  local yaw = sam_get_facing(player)
  return math.floor((x + math.cos(yaw) * 16 * steps) / 16), math.floor((y + math.sin(yaw) * 16 * steps) / 16)
end

function on_event(e)
  if e.name == "player.on_before_spell_cast" and e.spell_name == LEAP then
    local gap, land = sam_get_tile(ahead(e.player, 1)), sam_get_tile(ahead(e.player, 2))
    local why
    if HEAVY[sam_get_equipped_item(e.player, "ARMOR") or ""] then why = "Too heavy to leap."
    elseif not gap or gap.solid or gap.floor ~= 0 then why = "There is no gap to leap."
    elseif not land or not land.walkable then why = "There is nowhere to land."
    end
    if why then
      sam_hud_text("leap_refused", 20, 120, why, nil, e.player)
      return false                       -- the cast never starts: no mana, no animation
    end
    sam_hud_clear("leap_refused", e.player)   -- this one goes ahead: take an old refusal off the screen
  end
end
```

* It runs on the caster's own machine: the host's game for the host and splitscreen players, a joiner's own
  game for a joiner. There, `sam_message` and `sam_play_sound` are host functions and are refused, so say why
  with `sam_hud_text`, which shows on that player's screen on either machine. Decide from what that machine
  can see: the caster's own equipped items, facing and position, and the map's tiles, are all readable there.
  `sam_get_player_data` is not (it returns nil in a joiner's game, so a check built on it lets every joiner
  through). Timers run on the host only, which is why the example takes its line down on the next cast that
  goes ahead rather than after a few seconds.
* A refusal is silent: nothing is printed and no sound plays unless your handler says so.
* It covers casts from the spell list, the hotbar and a spellbook. Magic staffs, scrolls and `sam_cast_spell`
  are not asked.
* The player can still turn and move while the casting animation plays. If the answer can change by the time
  the cast is let go, check again in `player.on_spell_cast` and return `false` there: online that costs
  nothing, but in single-player the animation has already spent most of the mana.
* `sam_get_equipped_item` names vanilla items only. For your own armour compare `sam_get_equipped_item_id`
  with `sam_item_id("mymod:plate")`, or decide by weight with `sam_get_item_info`.
* **Innate spells on the hotbar (new in 3.6.0).** A race or class lists spells in `starting_spells`; when
  a character is created they are also put on the first free hotbar slots, after the class's own
  layout (which the game builds from a file that can name only vanilla classes and spells, so
  before this a custom race's spells were in the spell list and never on the bar). Read the bar with
  `sam_get_hotbar(player)`: an array of `{ slot, kind, name, type, uid }`, slots 0 to 9, for a player
  who plays on this machine. Only a new game gets the placement: a loaded saved game keeps the bar it was
  saved with. It happens even if the player has turned off the Add Items to Hotbar setting. The call is
  read only: no script call sets a hotbar slot, though a spell or item a script grants can land on a free
  slot through the game's own add-to-hotbar option. The player can still move or clear anything on the
  bar. While a character is shapeshifted the game swaps the form's own bar in, and the call returns that.

### Monsters

`on_monster_damaged` `on_monster_died` `on_before_monster_damage`
`world.on_monster_spawned` `world.on_monster_spell_cast` (new in 3.16.0)
`world.on_monster_healed` (new in 3.16.0) `world.on_monster_attack_start` (new in 3.19.0)

### World

`world.on_door_opened` `world.on_chest_found` `player.on_chest_opened`
`world.on_trap_triggered` `world.on_boulder_triggered` `world.on_switch_toggled`
`world.on_fountain_used` `world.on_sink_used` `world.on_orb_placed`
`world.on_projectile_hit` `world.on_teleport` `world.on_item_deployed`
`world.on_creature_landed` (new in 3.20.0)

### Asked first (new in 3.20.0)

These fire before the thing happens. Return `false` and it does not; the ones that carry a number let you change it.

| Event | Refused | You can change |
|---|---|---|
| `player.on_before_use` | nothing is used: doors, chests, fountains, items on the floor, creatures | |
| `player.on_before_gold_collected` | the gold stays where it lies | `amount` |
| `player.on_before_item_drop` | the item stays in the backpack | |
| `player.on_before_item_buy`, `player.on_before_item_sell` | nothing changes hands | prices: `sam_set_shop_prices` |
| `player.on_before_spell_learned` | the spell is not learned, the book is not used up | |
| `world.on_trap_triggered` | the trap does not go off | `damage`, `spell_name` |
| `world.on_boulder_triggered` | no boulder falls | |

```lua
-- Traps know their friends: a rogue walks past, everyone else is hit twice as hard.
function on_event(e)
  if e.name == "world.on_trap_triggered" and e.trap_type == "arrow" then
    if e.player >= 0 and sam_is_class(e.player, "rogue") then return false end
    e.damage = e.damage * 2
  elseif e.name == "player.on_before_spell_learned" and sam_get_stat(e.player, "LEVEL") < 5 then
    sam_hud_text("later", 40, 60, "You are not ready for this book.", 0xFFFFFFFF, e.player)
    return false
  end
end
```

Dropping, trading and learning are asked on the player's own machine, so in a joiner's game only what works
there may be called ([multiplayer.md](multiplayer.md)). The rest is asked on the host.

### Game

`game.on_game_start` `game.on_game_end` `game.on_level_entered`

Plus `on_tick` (every frame), input events, and `sam_fire_hook` for script-to-script calls.

---

## Never hardcode an id

This is the single most common way to lose an evening. The enum values are not what you'd
guess: `TOOL_TORCH` is 148, `RAT` is 2, and the status effect is `FAST`, not `EFF_FAST`.
A wrong number doesn't error, it just silently never matches.

```lua
local torch = sam_item_id("TOOL_TORCH")      -- do this
local torch = 8                              -- not this (it's 148)
```

`sam_item_id()` takes a vanilla name **or** your own `"namespace:item"`, so the same call
works for both. If you must compare a monster type, log `e.monster_type` once and read it
out of the log rather than guessing.

### Player index is not a uid

The other silent-failure trap, and the more common one. A **player index** is 0-3. A **uid**
identifies any entity in the world. They are both integers, nothing type-checks them, and
passing the wrong one gives you `nil` or somebody else's data rather than an error.

```lua
sam_get_position(e.player)                       -- wrong, silently
sam_get_position(sam_get_player_uid(e.player))   -- right
```

Which one a function wants:

| Wants a **player index** | Wants a **uid** |
|---|---|
| `sam_get_stat` `sam_set_stat` `sam_message` | `sam_get_position` `sam_set_position` |
| `sam_grant_item` `sam_get_inventory` | `sam_get_monster_stat` `sam_kill_monster` |
| `sam_apply_effect` `sam_has_effect` | `sam_monster_has_trait` `sam_monster_has_effect` |
| `sam_get_equipped_item_id` `sam_get_class` | `sam_spawn_monsters` (spawns *near* a uid) |

Two more that catch people:

- `sam_spawn_monster(x, y, "RAT")` takes **tile coordinates**. `sam_spawn_monsters` (plural)
  takes a **uid** to spawn near. Same prefix, different first argument.
- `sam_play_sound(76)` takes the **sound first**. There is no player argument.

Events differ too: `player.on_kill` gives you both `e.player` and `e.target_uid`, but
`on_before_monster_damage` gives you `e.monster_uid` and **no player at all**: the engine
doesn't record who swung. If your rule needs to know, capture it in `player.on_hit` and
stash it.

---

## Picking creatures up and throwing them (new in 3.20.0)

```lua
-- Sneak and press Attack beside a creature: up it goes. Attack again: it flies.
function on_event(e)
  if e.name == "on_action_pressed" and e.action == "Attack" then
    local me = sam_get_player_uid(e.player)
    local held = sam_get_carried_creature(me)
    if held then
      sam_throw_creature(held, sam_get_facing(e.player), 10)
    elseif sam_is_action_held(e.player, "Sneak") then
      for _, uid in ipairs(sam_get_nearby_entities(e.player, 2)) do
        if sam_get_entity_type(uid) == "monster" then sam_carry_creature(me, uid) break end
      end
    end
  elseif e.name == "world.on_creature_landed" then
    if e.hit_uid ~= 0 then sam_deal_damage(e.hit_uid, 15) end
    if e.hit_wall == 1 then sam_deal_damage(e.uid, 10) end
  end
end
```

* The carrier can be a player or a creature: a troll may throw goblins.
* A carried creature cannot move, attack or be hit. `sam_put_down_creature` lets it go.
* `sam_throw_creature` throws any creature, carried or not. The throw hurts nobody by itself; `world.on_creature_landed`
  says what it hit, how fast and where.
* A ceiling keeps the throw low and short. At 8 tiles a second a creature lands about three tiles away in a corridor,
  about six where there is no ceiling.
* Players cannot be carried or thrown this way. `sam_apply_force` pushes one.

## Things players can press Use on (new in 3.17.0)

`sam_set_usable(uid, prompt)` opens anything to the Use key: a townsperson, a bench or an altar made
with `sam_spawn_entity`, a chest. Players in reach see your prompt, and pressing Use fires
`player.on_use_entity` with `target` `"usable"`:

```lua
local smith
function on_event(e)
    if e.name == "game.on_level_entered" and e.player == 0 then   -- once per floor, for the host
        smith = sam_spawn_monster(12, 9, "human")
        sam_set_monster_allegiance(smith, "peaceful")
        sam_set_usable(smith, "Ask for work")
    elseif e.name == "player.on_use_entity" and e.uid == smith then
        sam_message(e.player, "Bring me three iron ores.")
    end
end
```

It lasts until the party leaves the floor, or until you take it back with `sam_set_usable(uid, nil)`.

---

## Items that remember things (new in 3.17.0)

`sam_set_item_data(uid, key, value)` writes on **one** item, and `sam_get_item_data(uid, key)` reads it
back. It stays with that item when it is worn, dropped, traded, put in a chest or taken to the next
floor, and it is in the save:

```lua
function on_event(e)
    if e.name ~= "player.on_kill" then return end
    local weapon = sam_get_equipped_item_id(e.player, "WEAPON")
    for _, it in ipairs(sam_get_inventory(e.player)) do
        if it.equipped and it.type == weapon then
            sam_set_item_data(it.uid, "kills", (sam_get_item_data(it.uid, "kills") or 0) + 1)
        end
    end
end
```

A value is a number, a string, true or false, or a table, 2048 bytes per item in all. The key is
your mod's own; `"othermod:kills"` reads another mod's. Two piles with different things written on
them do not merge. Tomes, readable books, mail scrolls, robots, a scepter, a feather, a loot bag and spells are refused, because
the game keeps something of its own in the same place.

---

To change what the player sees, use `sam_customize_item`. It names one sword, and can make it lighter or
unbreakable. Since 3.18.0 it also draws the sword's whole box:

```lua
sam_customize_item(uid, {
    name = "Dawnbringer", name_color = 0xFFD24AFF,
    rows = {                                    -- always in view, under the game's own rows
        { icon = "art/drop.png", text = "+1 Dexterity" },
        { icon = "art/drop.png", text = "Applies [Purity]" },
    },
    tooltip = { "Blessed at the altar" },       -- after View item details
    label = "Sanctified", label_color = 0xFFD24AFF,   -- in the corner, instead of Uncursed
    frame = 0xFFD24AFF,                         -- or a picture of your own: "art/frame.png"
    icon = "art/dawnbringer.png",               -- in the backpack, the hotbar and everywhere else
    badge = "art/badge.png",                    -- the small one in the corner of its slot
    actions = { "Pray" },                       -- in this one sword's right-click menu
    weight = 0.5,
})
```

A name in place of the uid does it to every item of that kind: `sam_customize_item("IRON_SWORD", { ... })`.
That is not saved, so say it in `game.on_game_start`. The box only shows words. Make them true with a
script, or with `sam_set_item_beatitude`.

---

## Your own things inside the game's windows (new in 3.18.0)

A panel of yours can live inside the inventory, the shop, a chest or any other window of the game. It
shows while that window is open and moves with it.

```lua
function on_event(e)
    if e.name == "game.on_game_start" then
        sam_ui_open("tools", 0, 0, 26, 26, "", false, -1)          -- -1: every player's screen
        sam_ui_button("tools", "bless", 0, 0, 26, 26, "", -1)
        sam_ui_button_style("tools", "bless", { image = "art/button.png", hover = "art/hover.png", tip = "Bless an item" }, -1)
        sam_ui_attach("tools", "character", "bottomleft", 0, -16, -1)   -- across from the sort button
    elseif e.name == "ui.on_click" and e.mod == "mymod" then
        sam_pick_item("bless", { text = "Bless which weapon?", items = "WEAPON" }, e.player)
    elseif e.name == "player.on_item_picked" and e.mod == "mymod" and e.item_uid ~= 0 then
        sam_set_item_beatitude(e.item_uid, 1)
    end
end
```

| You want | Use |
|---|---|
| Your panel in a window of the game | `sam_ui_attach(panel, window, corner, x, y, player)` |
| A button with your own pictures, greyed out when it has to be | `sam_ui_button_style(panel, id, { image, hover, pressed, disabled, tip })` |
| "Choose an item" | `sam_pick_item(id, { text, items, with_data, without_data }, player)`, answered by `player.on_item_picked` |
| An item dropped on your button | `ui.on_item_drop` |
| An entry in the right-click menu of a kind of item | `sam_set_item_action("WEAPON", { "Sharpen", "Engrave" }, player)`, answered by `player.on_item_action` |
| An entry on one single item | `actions` in `sam_customize_item` |
| To know what a player has open | `ui.on_window_open`, `ui.on_window_close`, `sam_is_window_open(window, player)` |
| To open or close it for them | `sam_open_window("inventory", player)`, `sam_open_window(nil, player)` |

- The windows are `inventory`, `character`, `backpack`, `spells`, `chest`, `shop`, `tinker`, `alchemy`,
  `feather`, `scroll`, `mail`, `assist`, `sheet`, `skills`, `book`, `sign`, `map` and `log`. A panel can also
  ride on what is always there: `hotbar`, `health`, `mana`, `xp`, `minimap` and `screen`.
- Attached buttons need a mouse (a panel of your own with `modal` on takes a controller too). Offer the same thing in the right-click menu, which works with a controller.
- Look at the item again before you change it: the player may have dropped it while your question was open.

[`examples/RuneForge`](../examples/RuneForge) is all of this in one small mod.

---

## A class that plays by its own rules (new in 3.17.0)

| You want | Use |
|---|---|
| A faster or slower swing, draw or reload | `sam_set_attack_speed(player, 1.3)` |
| Heavy armour that does not slow its wearer | `sam_set_worn_weight(player, 0)` |
| A hero who grows | `sam_set_body_scale(sam_get_player_uid(player), 1.5)`: looks only, the hitbox stays |
| A blade in each hand | the item trait `dual_wield` |
| A coat that never comes off, a hood no shopkeeper knows | the traits `cannot_unequip` and `hides_identity` |
| A class that starts as one race | `"default_race": "AUTOMATON"` in the class JSON. The player can still pick another. |
| A race that pushes boulders | `"can_push_boulders": true` in the race JSON |
| A druid | `sam_transform(player, "spider")`, `sam_end_transform(player)` (new in 3.20.0) |
| A hero who is a wolf, a slime or a walking chest | `sam_set_player_body(player, "mymod:wolf")` ([custom models](custom-models.md)) (new in 3.20.0) |
| A pack mule | `sam_set_backpack_rows(player, 3)`: 15 more slots (new in 3.20.0) |
| A ring on every finger | `sam_set_extra_rings(player, 4)` (new in 3.20.0) |
| A class that changes weapons by itself | `sam_equip_item(item_uid)` (new in 3.20.0) |
| "Consume" in the menu of a rock | `sam_set_item_action("GEM_ROCK", "Consume", player)`, then `player.on_item_action` |
| A gun | a bow or crossbow of your own, and `player.on_before_shot` |
| Servants with arms and legs of their own | `limb_models` in the monster's `body` ([custom models](custom-models.md)) |
| Damage that counts as the player's | the last argument of `sam_deal_damage(uid, amount, player)`: they get the kill, the XP and the enemy bar, and it breaks doors and chests |

A gun that fires three pellets in place of its arrow:

```lua
function on_event(e)
    if e.name ~= "player.on_before_shot" or e.weapon_type ~= sam_item_id("mymod:shotgun") then return end
    local x, y = sam_get_position(sam_get_player_uid(e.player))
    for i = -1, 1 do
        local a = sam_get_facing(e.player) + i * 0.15
        sam_spawn_projectile(x, y, a, 8, 6, 50, "mymod:pellet", e.player)
    end
    return false   -- no arrow, no sound, and none taken from the quiver
end
```

Speed, weight, size and the menu entry are not in the save. Set them in `game.on_game_start`, which also
fires when a save is continued. The size also goes at every floor change, so set it again in
`game.on_level_entered`. A form and a body of your own are not in the save either. The backpack rows, the
extra rings and the rings worn in them are.

---

## When a script goes wrong (new in 3.17.0)

An error skips the one call it happened in, and the script goes on. After three errors in the same
event, that event is switched off for that script until the next floor. A loop that never ends, or
full memory, still stops the whole script. A message in the game names the
mod when that happens, and the main menu's S.A.M badge says when a mod did not load fully;
`sam_log.txt` has the file and the line. A misspelt `sam_` function or event name is warned about when
the mod loads, with the real one when it is close.

---

## Item traits

Barony decides what an item *is* from hardcoded lists of vanilla items. A custom item is
never on those lists, so it can't be a bow, hold arrows, or be thrown as a gadget: however
you configure it. Traits put it on the list.

```json
"traits": ["ranged"]
```

| Trait | Makes the item |
|---|---|
| `ranged` | Fire like a bow, train Ranged |
| `quiver` | Hold ammo |
| `foci` | A spell focus |
| `instrument` | Playable |
| `thrown_ball` | A throwable ball |
| `shield_slot` | Go in the shield hand |
| `potion_bad` | Recognised as a harmful potion |
| `automaton_food` | Edible by an automaton |
| `tinker_throwable` | Throwable/deployable, like a bomb or trap |
| `usable` | Offer a **Use** option in the inventory |
| `unbreakable` (new in 3.6.0) | Is not worn down by use, hits, blocks or burning, and is safe from a cursed Scroll of Repair, a cursed Scroll of Charging and a Scroll of Destroy Armor that is not cursed. Weapons, armour, shields, cloaks and spellbooks all count; a magic staff with it never runs out of charges. It only stops FUTURE wear, so an item that is already broken stays broken. A script can still set its condition with `sam_set_item_status`, and an Automaton monster that recycles items from its pack can still wear it down. A player running an older S.A.M ignores the trait |
| `cannot_unequip` (new in 3.17.0) | Stays on once worn or held, as a cursed item does but without the curse: it cannot be taken off, swapped, dropped or put in a chest, and `sam_can_unequip` answers false. |
| `hides_identity` (new in 3.17.0) | Shopkeepers do not know the wearer, as with a bandit's mask: they refuse to trade, and what the wearer does is not held against their own face. Works from any slot. |
| `dual_wield` (new in 3.17.0) | For a weapon: with one in the weapon hand, equipping a second of the same item puts it in the shield hand. It is only held there; what the second blade does is up to your script. |
| `beatitude_ac` | Blessing or cursing it raises or lowers its AC. This is what a custom **mask** needs to gain armour from being blessed, and it also makes the mask breakable like a real one |

A trait puts the item on one of the game's lists, and the game then treats it the way it treats the vanilla items on that list: a `ranged` item fires like a bow, a `quiver` holds ammo, an `unbreakable` item is not worn down, and none of that needs a script. Some traits only open the door and leave the work to your script: pair
`tinker_throwable` with `world.on_item_deployed` to build a real trap.

### A weapon that puts an effect on what it hits (new in 3.6.0)

```json
"category": "WEAPON",
"slot": "EQUIPPABLE_IN_SLOT_WEAPON",
"on_hit_effect": "mymod:plague",
"on_hit_chance": 0.25,
"on_hit_duration": 250
```

* `on_hit_effect` is one of your own effects by its exact id (lowercase, with the namespace) or a
  vanilla name such as `EFF_SLOW`. A name that matches nothing is ignored and `sam_log.txt` says so.
* `on_hit_chance` is a fraction, 0.0 to 1.0. Leave it out for every hit; an explicit 0 means never.
  A spell's `on_hit_chance` is a whole percent, 0 to 100, and 0 means every hit there, so do not copy the
  number from one to the other. A chance that is negative or not a number is read as left out, with no warning.
* `on_hit_duration` is in ticks, 50 to a second. Leave it out for the effect's own `duration_ticks`,
  otherwise 250 (5 seconds).
* It works for melee hits by a player or by a monster wielding the weapon, as long as the hit does damage
  (a blow that is fully blocked or absorbed down to 0 applies nothing) and the target survives it. It does
  not work yet for thrown weapons or arrows. It does not apply to a monster's natural attacks (a bite, a
  claw), to a bugbear's shield bash, or while the wielder is a shapeshifted player.
* The usual effect rules apply: species immunities and the `on_before_effect_applied` event. It
  never shortens an effect the target already has, and leaves a permanent one alone.
* (new in 3.15.0) `EFF_POLYMORPH` is the real polymorph, as on a spell (see "A custom spell that does something
  new"): a monster turns into a random other one, a player takes a random form for the duration. On a monster the
  game's own polymorph rules apply in place of the rules above: species immunities and `on_before_effect_applied` are
  not asked, and the bosses and others the game never polymorphs are left alone.
* A player who lands a fully charged, damaging swing at skill 100 with a weapon whose `weapon_skill` is
  sword, axe, mace or polearm can also trigger the game's own proc for that skill, on top of this. A
  monster wielding the weapon never does.
* (new in 3.7.0) The weapon's tooltip lists the effect by itself, once the item is identified, under the
  stock effect line on a sword, axe, mace or polearm style tooltip (after the attributes heading, or last, on
  others): `25% chance on hit: [Slowed] for 5s`, or `On hit: [Chill] for 3.5s` when it lands
  every time. A weapon whose `on_hit_chance` is 0 gets no line. The line states what the item declares, so
  it does not know about a target's immunities or a longer timer the target already has, and only a melee hit
  applies the effect, so on a bow or a thrown weapon the line names an effect that never lands. Do not also
  write the effect into `description` or it shows twice. `sam_log.txt` prints the line built for each item
  whose effect is known.
* Careful with item `attributes`: the keys S.A.M documents are `ATK`, `AC`, the two `TINKER_SALVAGE_` keys and
  the four spell keys. The game reads a few more on its own items (for example `UNSELLABLE`, `UNVOIDABLE`,
  `UNVANDALISABLE`, `UNBURNABLE`, `no_stack`), which S.A.M has not tested on a mod item, and a key the game
  never reads does nothing. A stat key such as `"CHR": 2` on armor or a ring is printed in the tooltip as a
  stat line but gives no bonus. To make an item give a stat, use `while_worn` below.

### A weapon that fights like one of the game's own (new in 3.20.0)

```json
"category": "WEAPON",
"slot": "EQUIPPABLE_IN_SLOT_WEAPON",
"attack_like": "LONGBOW",
"model": "models/mymod/bow.vox",
"model_states": { "attack": "models/mymod/bow_drawn.vox" }
```

A mod's weapon swings like a plain sword. `attack_like` gives it another weapon's moves, for players, allies and
monsters who hold it, with no script:

| `attack_like` | What it does |
|---|---|
| `SLING`, `SHORTBOW`, `LONGBOW`, `COMPOUND_BOW` | Pulled back, then shot. Quivers work. |
| `CROSSBOW`, `HEAVY_CROSSBOW` | Shot at once, then loaded. Quivers work. |
| `IRON_SPEAR`, `STEEL_HALBERD` | A stab. |
| `RAPIER` | A thrust, and a riposte with Defend. |
| `CLAYMORE_SWORD` | A heavy swing that reaches everyone in front, and a parry with Defend. |
| `STEEL_FLAIL` | Spun, then swung, a bit further than a sword. |
| `TOOL_WHIP` | Cracks two tiles away, and can disarm. |

* It brings its skill with it: a bow or a whip trains Ranged. `weapon_skill` changes that for the melee ones.
* The item's box lists what the move does, as on the game's own weapon. The damage is your own `ATK`.
* A bow, a crossbow and a whip look different in the middle of an attack: pulled back, just shot, cracking. `"attack"` in
  `model_states` is that look, and in `model_fp_states` the first-person one. Without it your weapon keeps its ordinary
  model. As with the game's own, other players see the whip change, but not a bow or a crossbow. With no `model` at all, use `"model_from_item"`
  with the same weapon, and the game's own models are used for all of it.
* The flail's chain and ball in first person stay the game's.
* The game knows a held weapon by its model, so two weapons that share one `.vox` file are held the same way. Give each its own.

### An item that does something while it is worn (new in 3.20.0)

```json
"category": "RING",
"slot": "EQUIPPABLE_IN_SLOT_RING",
"while_worn": {
  "stats": { "STR": 2, "MAXHP": 10, "SPEED": 1.1 },
  "effects": ["LEVITATING", "mymod:glow"],
  "immune": ["POISONED"]
}
```

No script needed. It works in every slot, a weapon in the hand included, and for monsters and allies who wear the
item as well as for players.

* `stats`: `STR`, `DEX`, `CON`, `INT`, `PER`, `CHR`, `AC`, `ATTACK`, `VISION`, `SNEAK_VISION`, `MAXHP` and `MAXMP` are
  added. `SPEED` multiplies walking speed, 0.1 to 3, so 1.1 is 10% faster. Two of the same item count twice.
* `effects`: what the wearer has for as long as it is on. A vanilla name or one of your own effects by its exact id. An
  effect the wearer already has for longer, from a potion for example, is left alone and outlives the item. Species that are
  immune to an effect stay immune, and `on_before_effect_applied` is asked.
* `immune`: effects that cannot take hold. One the wearer already has when the item goes on runs its course.
* The item's box in the game lists all of it, so there is no need to write it into `description`.
* A blessing or a curse does not change it. It stops while a player is turned into a creature, as the game's own gear does.
* A wrong name or number is left out with a warning in `sam_log.txt`, and the rest still works.

A script can do more with the same item: `player.on_equip` and `player.on_unequip` say when it goes on and off, and
`sam_add_stat_modifier` gives a bonus that comes and goes.

---

### Spells: school, level, requirements, icon and spellbook (new in 3.7.0)

```json
{
  "id": "mymod:summon_rat",
  "name": "Summon Rat",
  "payload": "force",
  "school": "mysticism",
  "difficulty": 40,
  "learn_requirements": { "stats": { "CHR": 10 }, "skills": { "PRO_LEADERSHIP": 20 } },
  "icon": "spells/summon_rat.png"
}
```

* `school` is `sorcery` (the default, and what every custom spell was before this field), `mysticism` or
  `thaumaturgy`. It decides which skill a learner needs and which skill a cast trains, which stats add to
  the spell's power (Sorcery INT, Mysticism INT and CHR, Thaumaturgy INT and CON), which robes help it and
  the school icon in the tooltip. A spell with `difficulty` 0 checks no skill when learned. An unknown word is
  reported and the spell stays Sorcery.
* `difficulty` is what your skill in the spell's school plus your INT must reach to learn it from a book.
  It also sets the spell's level, shown as tier I to VI: difficulty divided by 20 (0 to 19 is I, 20 to 39
  is II, up to 100 and more for VI). 0 means anyone can learn it. At skill 100 the game counts your skill
  plus INT as exactly 100, so keep `difficulty` at 100 or below.
* `learn_requirements` asks for more: the least `STR`, `DEX`, `CON`, `INT`, `PER` or `CHR` (gear and effects
  count) and the least level in a skill by its `PRO_` name. A character who lacks one is told the first thing
  they lack, and the book is not read. It is only checked when a spellbook or tome of the spell is read: a spell a class,
  a race or `sam_grant_spell` hands over is always learned. A stat or skill name the game does not know is
  reported and ignored.
* A **spellbook** of the spell is an item with `"category": "SPELLBOOK"`, `"model_from_item"` set to a
  vanilla spellbook for its look, `"attributes": { "spellbook_spell": "mymod:summon_rat" }`, and a
  `level` of 0 or more so it can turn up in chests, in the general store and in the packs of monsters whose
  map slot is a random spellbook, once the floor is deep enough for that level (the bookstore does not stock
  it; leave `level` at -1 to keep it out of the dungeon). The Spell Editor has an "Also make a spellbook" tick box that writes this item.
* `icon` is a PNG path written from the folder that holds `mod.json`, for example `spells/summon_rat.png`
  (no leading slash, no `..`, and no `mods/yourfolder/` in front; that prefix is found only for a mod
  installed by hand, with a warning, and not on a Steam Workshop install). It is drawn on the hotbar, in the
  spell list, in the tooltip and in the new-spell popup. A path the game cannot find, or one that climbs out of
  the mod folder, shows the generic spell orb and `sam_log.txt` names the path it looked for. The game reads
  the picture when it starts, so restart it after changing the file.

### Races: recruiting (new in 3.7.0)

A race's `recruits` list names monster types the player can recruit as followers by pressing Use on them:

```json
{ "id": "mymod:ratkin", "name": "Ratkin", "host_body": "human", "recruits": ["rat", "spider"] }
```

The game normally decides who a player may recruit from the player's body (a spider body recruits spiders,
scarabs and scorpions, and so on). `recruits` adds types on top of that for any body, and it keeps working
at Legendary Leadership, where the body table alone decides. A listed type is also the race's ally, so it
does not attack the player (the game counts it as a friend, and effects such as confusion can still override
that); a type that is also under `enemies` or `neutral` is dropped from `recruits` with a warning. Bosses,
shopkeepers, mimics, bats, the tinkering bots and holograms are types that can never be made followers and
are dropped with a warning. The player's Leadership still caps how many followers they can have. For
any other recruiting rule, handle `player.on_callout` or an action press yourself and call `sam_make_follower`.

### Races: starting items (new in 3.15.0)

A race can give every character of it some items of its own, whatever class they pick:

```json
{ "id": "mymod:ratkin", "name": "Ratkin", "host_body": "human",
  "starting_items": [ { "type": "FOOD_CHEESE", "count": 3 }, { "type": "mymod:rat_cloak", "equip": true } ] }
```

* The entries are the same as a class's `starting_items` (`type`, `count`, `status`, `beatitude`,
  `appearance`, `identified`, `equip`, `hotbar_slot`). They are given after the class's own kit, to a vanilla
  class as well as a custom one. An item with `"equip": true` is put on even when the class's kit already
  filled that slot, and the class's item goes to the backpack.
* Only for a character who plays the race with its abilities. One who picked it for its look alone gets
  none, as with `starting_spells`.
* Only a new character gets them: a loaded saved game keeps what it was saved with.
* The Race Editor has the Class Editor's loadout board for them, without the gold.
* For anything else only your race should get, gate it in a race script with
  `sam_get_race(player) == "mymod:ratkin"`. In the block builder that is the condition
  "is playing a race" (from 3.15.0); put more conditions on the same rule and it fires only when all of them hold.

### Races: the name on the character sheet (new in 3.8.1)

A custom race's `name` is shown in the character-select picker, on its info card and on the main-menu
leaderboards, and since 3.8.1 also on the race line of the in-game character sheet. That line used to print the host body's
species and, on a human body, a skin tone (a race on the human body read "Human Landguard"). Now, while the
player is in the race's own body, it prints the race's `name` (seen in game), and, unless the player has
ticked "disable monster abilities", hovering it shows the race's `description` in place of the host body
species' stock text (read in the code, not hovered in game). With that box ticked it reads "Guised" and then
the name, as it does for a vanilla race, but the tooltip keeps the host species' stock text. A polymorphed
player, or a shapeshifted one without the box ticked, still sees what they are now (read in the code, not
tried). The hover texts of the Resistance and Regeneration rows still name the host body's species,
because the numbers in them come from that body. Vanilla races are not changed.

### Races: what the game calls the player (new in 3.12.2)

When a human or a shopkeeper turns on a player, it says so in a speech bubble that also goes to the message
log: "Foul human! En Guarde!", "Thou art mine, vile goblin!", "Begone from my shop, filthy goblin!". The last
word was the host body's species, so a race on the human body was called a human. Now a player of a custom race
is called by the race's `name`, as it is written ("Foul Catfolk! En Guarde!"), while the player is in the race's
own body. A few more lines name the race the same way: what a human or shopkeeper says when the player talks to
it after it has turned on them, the Wanted status tooltip ("an enemy of the Merchant's Guild for your human
crimes"), examining another player in a co-op game ("You see a human named Bob."), and the rare line a follower
says about a player it attacks. In multiplayer the host
writes the speech bubbles and sends them as written; the tooltip and the examine line are written on the
player's own machine, from its own copy of the mod.

Nothing changes while the player has ticked "disable monster abilities" or is polymorphed or shapeshifted: the
game's own word is used, as it is for a vanilla race (with the box ticked, a taunt calls a vanilla race a human
too). Vanilla races are not changed.

Seen in the game's log with a test race on the human body, for a human and a shopkeeper turning on the player
(`tests/mods/TauntTest`). The box, polymorph and shapeshift cases were checked by asking the naming function directly with
them set on the player, not by playing them. Talking to one that has already turned, the Wanted tooltip, the examine
line, a follower's line, a race on any other body, and multiplayer were read in the code, not tried.

### Races: a noise of their own (new in 3.13.0)

When a player presses Use on nothing, the game plays a noise picked by the body: a salamander growls, a dryad
creaks, a goblin grunts, and the human body says nothing. A race can say its own with `"emote_sounds"`, a list
of sound ids, a bare name being one of your own (`"purr"` is `"<namespace>:purr"`):

```json
{ "id": "mymod:catfolk", "name": "Catfolk", "host_body": "human", "emote_sounds": ["purr", "hiss"] }
```

The sounds are declared like any other, for example in mod.json:
`"sounds": [{ "id": "purr", "file": ["sounds/purr1.ogg", "sounds/purr2.ogg"] }, { "id": "hiss", "file": "sounds/hiss.ogg" }]`.
One of the listed sounds plays at random, and one of its files at random, at most once every five seconds
(on every body: the skeleton's own noise can repeat every second, a race's sound cannot). The other players
hear one too, picked on their own machine, so two players may hear different ones; the game's setting that
mutes other players' monster noises treats it exactly as it treats the game's own (read in the code). Only in
the race's own body: with "disable monster abilities" ticked, or while polymorphed or shapeshifted, the game's
own noise stays. A race that lists sounds never makes its body's noise: a sound id no loaded mod registers is
silent, with one line in `sam_log.txt`.

Seen in the game (`tests/mods/EmoteTest`, three races): on the human body a Use on nothing played one of its two
sounds, a second Use at once played nothing, and one after the wait played again; on the skeleton body the
race's sound did not repeat after a second and a half; and on the goblin body a race whose only sound no mod
registers was silent (the engine's answer, logged; the goblin's own noise cannot be heard by a test). The
abilities-off, polymorph and shapeshift cases were checked by asking the engine directly with them set, not
played. Multiplayer was read in the code, not tried.

### Races: a picture for saved games and the HUD (new in 3.9.0)

A race can name a small picture of its own with `"icon"`, a PNG of about 32 by 32 pixels written from the
folder that holds `mod.json`, for example `"icon": "races/frostborn.png"`. The game keeps one table of small
head pictures for every species, keyed by the model's head, so a custom race used to get the picture of its
host body (a race on the human body showed a human head). With an `icon`, the saved-game cards on the
Continue screen use your picture for a character of that race (seen on the Continue screen in the game), and so
do the status bars the game draws for the other players in a networked co-op game (read in the code, not tried). A path
the game cannot find, or one that climbs out of the mod folder, is reported in `sam_log.txt` and the body's
picture is kept. The game looks for the file when the mods load and keeps the picture once it has drawn it, so
restart the game after changing the picture.

A saved game stores a race as a number. S.A.M hands the numbers out by sorting the loaded mods by namespace (a
mod's dependencies first): 200 for the first race, 201 for the next, and so on, so adding or removing a race mod
can move them. In 3.9.0 a save made as one race could then come back as another, on its Continue card and in the
game (seen: a save made as a race on the human body showed a skeleton head when another mod's race on the
skeleton body held its number). From 3.9.1 a save made with race mods loaded also records which race each number meant, and when the save
is read, for its Continue card and when it is loaded, the number is pointed back at the race with that id. A race
whose mod is not loaded comes back as a human, with a line in `sam_log.txt`, and stays a human if the game is
saved again without that mod. This only happens while a set of mods is loaded: with no mods loaded the save is
left as it is. A save written by 3.9.0 or earlier has no such record and is still read by number, so load the same
set of mods you saved with.

The picture does not appear anywhere a race has no small picture to replace: the lobby cards, the main-menu
leaderboards and the character sheet are not changed, and a recruited follower is a monster, not a race, so it keeps its
species' picture. The Race Editor has an Icon path box and an Upload PNG button.


### Races: a tail that swings side to side (new in 3.9.1)

An extra limb's `"sway"` makes it swing as the player moves. `true` (or `"tilt"`) is the motion of the
salamander's tail in the base game: it tilts the limb up and down with a slight twist, which reads as a swish
only on a model built like that tail; on a tail modelled any other way it swings on an odd plane. `"side"`
swings its far end to the player's left and right instead, about the point the limb turns about. Either way it
swings faster while the player moves and slowly while they stand still.

A limb turns about the point it is placed at: its attach point, moved by its `offset`. Unless you say otherwise
the model's own middle sits on that point, so a limb placed with only an `offset` turns about its middle, and a
tail on `"side"` spins in place. Give it a `root` (next section) so it turns about the end that joins the body.

```json
"extra_limbs": [
  { "model": "models/catfolk/tail.vox", "attach": "torso", "offset": { "forward": -1 }, "root": "top", "sway": "side" }
]
```

A script can read an extra limb with `sam_get_limb(uid, "extra_1")`, up to `extra_13`, in the order the race
lists them. It answers nil on a creature, for a slot the race does not fill, and while the player is not in
the race's own body.

### Races: a limb that turns about its root (new in 3.10.0)

`"root"` names the end of the model that joins the body: `"top"`, `"bottom"`, `"front"`, `"back"`, `"left"` or
`"right"`. S.A.M takes the voxels on that side's outermost layer (empty space left around the model in the .vox does
not count), finds their average position, and puts that point where the limb is placed. So a tail whose top layer is
only the bit that meets the body turns about that bit, not about the middle of its width. (From 3.10.1; in
3.10.0 root used the middle of the whole side.) The limb then turns about that end, for its `pitch`,
`roll` and `yaw_offset` and for its sway.

`"attach": "torso"` puts that point at the chest limb's own position and follows the chest as it moves; move it
with `offset`. In an extra limb's `offset`, `"up"` moves the limb DOWN: a positive number lowers it.

- A tail that hangs from the torso: `"top"`. With `"sway": "side"` it swings like a pendulum, the tip moving
  left and right.
- A tail that stands up behind the back: `"bottom"`. The same swing, upside down.
- A tail that sticks out behind: `"front"`. `"side"` swings it left and right; with no `pitch` it stays level, and a
  pitched tail swings in a plane tilted by that pitch.
- A limb that points straight out to the player's side has no left and right to swing in: `"side"` turns it about
  the upright line.

Top and bottom are as you see the model in game. Front, back, left and right are the model's own, so if
`yaw_offset` turns the model they turn with it.

`"side"` works out which way to swing from where the model's middle lies from the point it turns about, so it
also changed in 3.10.0 for a limb given a `focal` by hand: in 3.9.1 a limb hanging below that point turned about the
upright line and swivelled; now it swings like a pendulum.

`focal` still works, and with a root it is added on top, as a nudge. It moves the model away from the point it
turns about, in the limb's own directions: x forward, y right, z down, in world units (a voxel is half a unit).
The schema used to call it "the point the limb rotates around", which had it backwards.

A misspelled root is reported in `sam_log.txt` and not applied. S.A.M older than 3.10.0 ignores `root`,
and the limb turns about its middle.

### Races: a page in the compendium (new in 3.11.0)

Every custom race gets a page in the Dungeon Compendium's Denizens list. With the list in its own order the pages
come last, under a CUSTOM RACES heading; sorted A to Z, each one sits in its place among the game's names. Nothing
new goes in the race file: the page is made from what is already there, each time the compendium opens, from the
races loaded at that moment.

- The title is the race's `name` in capitals. The left page shows its `description`, a line for each line break
  (`\n`), with a line too long for the box wrapped. The box was made for the game's own texts, which are about six
  short lines. From 3.12.0 a race with `"lore"` shows that instead, so the picker can keep a list of what the race
  does while the compendium tells its story:

  ```json
  "lore": "Territorial and aloof by nature, catfolk live in small clans that do not welcome outsiders."
  ```
- The model is the host body as the compendium already shows it, in the pose with the least armour on its body,
  with its weapons, shields, hats, cloaks and quivers taken off. Then the race's own `limb_models` (with their
  `scale`, `offset`, `pitch` and `roll`) and its `extra_limbs` are put on where the game puts them on a player. It
  stands still: `sway` does not move it. A limb the race does not replace keeps the pose's own, which can be a
  booted leg or a gloved arm. With the race's abilities on ("disable monster abilities" unticked), the game draws
  a player on a rat or spider body as one model, with no limbs and no extra limbs, so on those two bodies the page
  shows the game's own picture of the body (for a spider, its crab when the arachnophobia filter is on) and adds
  nothing to it, not even the race's `head`. `sam_log.txt` now also warns about `extra_limbs` on those two bodies,
  as it already did about body limbs.
- (From 3.12.0.) A part the race replaces moves by as much as the game moves that model on a player of that body,
  and the race's own arms hang, holding nothing. In 3.11.0 they kept the pose's numbers, so an arm put where the
  pose holds something bent sat out of place, as on a human body, whose pose holds both arms bent; a torso the
  game treats as not the body's own (on a gremlin or insectoid) or legs that are not a salamander's own feet sat
  where the body's own would. One case is not followed: under a torso that is not a gremlin's own, the game sets
  the gremlin's legs 0.2 higher, and the page does not, because that depends on another part.
- The right page reads PLAYABLE and the body's kind, for example PLAYABLE HUMANOID. The HP, AC and other ranges are
  the game's figures for a monster you fight, so a race page shows a dash. The damage row is the host body's,
  because a player of the race takes damage as that body does (as a human, with "disable monster abilities" ticked).
- ABILITIES lists what the race changes: its body, its stat changes, `vision`, `sneak_vision`, `blood_diet`,
  `can_open_tins`, `can_push_boulders`, `starting_spells`, `recruits`, `allies`, `enemies` and `neutral`. INVENTORY shows a dash. There
  is no RECORDS box: the game counts kills by monster type, so they would be the host body's.
- A race page is always unlocked, costs no lore points, counts for nothing in the completion figures and is never
  written into the game's compendium save, so taking the mod out leaves that save as it was.

`sam_log.txt` has a line for each page as it is made, naming the pose it used and how many parts are the race's own.
S.A.M 3.10.1 and older show no race pages.

---

## Monster traits

Same idea. A custom monster is a variant of a vanilla creature, so it inherits that
creature's type: traits are how you say it's something else.

```json
"traits": ["boss", "never_retreat"]
```

| Trait | Makes the monster |
|---|---|
| `boss` | A boss: health bar, music, boss death handling |
| `trader` | Something you can shop with |
| `untargetable` | Invisible to autoaim, AI and tooltips: scenery and props |
| `immobile_turret` | Rooted in place, attacks from where it stands |
| `never_retreat` | Fight to the death. Also immune to Fear, Pacify and Cowardice |
| `water_walking` | Able to cross water **and lava** unharmed |
| `undead` | Vulnerable to smite and holy damage |
| `ally_recolour` | Take the ally tint even if its base race normally wouldn't |
| `tinker_construct` | A tinkering construct: salvageable, repairable, commandable like a robot |
| `no_digestion` | No gut. It never vomits and can't be made nauseous |
| `pass_through` | Walk straight through it, and it won't block pathing, but it stays targetable and killable |

**Before you tick `tinker_construct`:** a monster marked as a construct is worth **zero
experience** to kill. That's how the engine treats robots, and it applies to your monster
too. Fine for a summon or a turret, wrong for a boss.

---

## Giving a monster its own body

A custom monster is a variant of a vanilla creature, so by default it wears that creature's
model. Point it at one of your own `.vox` files instead:

```json
{
  "id": "mymod:rathalos",
  "base_type": "skeleton",
  "traits": ["boss", "never_retreat"],
  "body": { "model": "mymod:rathalos_body" }
}
```

The model id is one you declared in your mod's top-level `models` list:

```json
"models": [
  { "id": "mymod:rathalos_body", "file": "models/mymod/rathalos.vox" }
]
```

Note this is **not** how item models work. An item's `model` field takes a path, and the path
is its own id. A monster body needs a declared `ns:id`. See [custom-models.md](custom-models.md)
for the whole picture, and run `/sam_models` in game to see what actually registered.

It changes **only how the creature looks**. Its behaviour, AI, hitbox, speed and attacks all
still come from `base_type`, so choose the base whose movement suits you, and set the stats
you want. That is the honest trade: you get any body you can model, on top of an existing
creature's brain.

Three things worth knowing before you build around it:

- **Pick the base for its behaviour, not its looks.** A boss on a `rat` base moves like a rat.
- **In multiplayer, a player who does not have your mod sees the base creature.** The body is
  announced by name and each machine resolves it against its own registry, so every player who
  *does* have the mod sees your model; falling back to the base creature for the others is the
  correct outcome rather than a desync. (See "Custom monster bodies now reach every player"
  above: this used to be host-only.)
- **Limbs stay vanilla on humanoid bases.** On a base creature built from separate body parts,
  your model replaces the main body; the limbs still come from the base. Single-model bases
  (rat, spider, scarab and similar) have no limbs and swap cleanly.

There is no flight, and no way to replace a creature's AI. A monster that hovers (levitation
plus a raised position) and has scripted, telegraphed attacks reads as a flying boss, and that
is buildable today.

`ally_recolour` only does anything for base races that are excluded by default (human,
slime, and the robots). Every other monster already recolours.

A script reads them back with `sam_monster_has_trait(uid, "undead")`. That's how you write
a rule about a *kind* of monster rather than one specific monster: a custom boss is still
a skeleton as far as `monster_type` is concerned, so the type would match every skeleton in
the dungeon. The trait is the real question.

---

## Appearing in the world

An item only shows up in chests, shops and floor loot if it says what depth it belongs to:

```json
"level": 3
```

`-1` (the default) keeps it out of random generation entirely, which is what you want for
quest items and anything a class starts with.

---

## Your own pictures on screen

A mod can put its **own** art on the screen. Two lifetimes, because the two uses want
opposite things.

**An overlay** covers the view for a set time and then removes itself. This is the
jumpscare, the title card, the death splash. There is nothing to clean up.

**A HUD picture** stays where you put it until you clear it. This is the portrait, the
custom gauge, the marker.

Declare the picture once in `mod.json`:

```json
"images": [
  { "id": "mymod:jumpscare", "file": "art/jumpscare.png" }
]
```

Then use it:

```lua
-- full screen on player 0 for 900 milliseconds, then gone
sam_show_image(0, "mymod:jumpscare", 900)

-- placed, and it stays until you clear it
sam_hud_image("portrait", 24, 24, 96, 96, "mymod:jumpscare")
sam_hud_clear("portrait")
```

PNG and JPG both work. PNG keeps transparency. Around 1280x720 is a good size for a
full-screen overlay; pass `"contain"` as the last argument if you would rather letterbox
it than stretch it to the screen shape.

**Name a picture three ways**, tried in this order:

| What you pass | What it means |
|---|---|
| `"mymod:jumpscare"` | an id from any loaded mod's `images` list |
| `"jumpscare"` | the same id, with your own namespace assumed |
| `"art/jumpscare.png"` | a path inside your own mod folder |

The first two are worth preferring. A declared image is checked when the mod loads, so a
typo is one line in `sam_log.txt` at load time. A raw path can only fail at the moment you
try to draw it, which looks like nothing happening for no reason.

`sam_get_image_size(image)` gives you the picture's own pixel size, so you can centre or
scale it instead of hard-coding the numbers you exported at. It also returns nothing when
the picture cannot be loaded, which makes it the cheapest way to check a name resolves.

**In multiplayer** the picture appears on the screen of the player you named, even when
that player is on another machine. Scripts run on the host, so the host sends the image
**name** and the client draws it from its own copy of the mod. A client without the mod
draws nothing rather than desyncing.

---

## Multiplayer

Your script's runtime code (its events, `on_tick` and timers) runs on the **host**. You name
players by index, and S.A.M carries each call to the machine it has to run on: a screen call to
that player's screen, a backpack or spell change to their own game, a rule change to everyone.
Every function carries one of seven kinds the game enforces, and every event says which machine
it fires on and for whom.

**[multiplayer.md](multiplayer.md)** is the whole model, with an example of each kind, what a
player without S.A.M can and cannot receive, what a client-side script may do, and how to test a
co-op game by yourself on one computer (two copies of the game, each with its own log file).

---

## Three other things worth knowing

**A long job can wait in the middle (new in 3.20.0).** Lua mods have the `coroutine` library, so a scene can be
written from top to bottom:

```lua
local scene
local function wait(ticks) for _ = 1, ticks do coroutine.yield() end end

function on_event(e)
	if e.name == "game.on_game_start" then
		scene = coroutine.create(function()
			sam_message(0, "Something wakes up below...")
			wait(150)
			sam_camera_shake(0, 10)
		end)
	end
end

function on_tick()
	if scene and coroutine.status(scene) ~= "dead" then
		local ok, why = coroutine.resume(scene)
		if not ok then sam_log(why) end   -- an error in a coroutine stops only the coroutine
	end
end
```

**Weapons need to say what they are.** A custom weapon with no `weapon_skill` trains no
skill, gets no damage variance, and its tooltip claims Sword. Set `"weapon_skill": "axe"`
(or `sword`, `mace`, `polearm`).

**Spellbooks and foci teach by attribute:**

```json
"attributes": { "spellbook_spell": "mymod:summon_rat" }
```

The value is your own `"namespace:spell"`, a vanilla name such as `SPELL_FIREBALL`, or a numeric spell id.
`foci_spell`, `tome_spell` and `magicstaff_spell` work the same way.

---

## Testing without playing

| Command | Answers |
|---|---|
| `/sam_items` | What's registered, and can it appear as loot? |
| `/sam_loot RING 100` | Does my item actually roll in the loot table? |
| `/sam_traits ns:item` | Which traits did this item really get? |
| `/sam_montraits` | What traits do nearby monsters have? |
| `/sam_spell ns:item` | What spell does this book teach? |
| `/sam_testhooks` | Fire the hooks directly and report what happened |
| `/sam_reload` | Re-read mods from disk (main menu only) |

Everything these print also goes to `sam_log.txt`, and so does `sam_log()` from your script.
The log is one file per session, with older runs archived in `sam_logs/`. A second copy of the
game started from the same folder (how you test co-op alone) writes `sam_log_2.txt` and leaves
the first copy's log alone; see [multiplayer.md](multiplayer.md).

---

## A worked example

`examples/BoneHunter/` is a small complete mod that uses every capability on this page
exactly once, each in its own numbered section: a monster drop, an item that appears in
world loot, a thrown item that becomes a real trap, a rewritten damage number, a refused
equip, monster traits, and crafting at the Hunter's Workbench.

Copy the folder, change `namespace` in `mod.json`, delete the sections you don't want.

`examples/SkeletonScare/` is the smallest useful mod on this page: one skeleton runs you
down the corridor, and when it reaches you the mod's own picture takes the whole screen.
Replace `art/scare.png` with your own picture and it is your mod.
