<div align="center">

# S.A.M Framework
### Support All Mods — a JSON modding framework for [Barony](https://store.steampowered.com/app/371970/Barony/)

**[🎮 Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3763844472)** · **[⬇ Download Installer](https://github.com/spider12223/SAM-Framework/releases/latest)** · **[🛠 Mod Builder](https://spider12223.github.io/SAM-Framework/)** · **[📜 Schema Reference](https://spider12223.github.io/SAM-Framework/docs/schema-reference.html)**

</div>

---

## Quick Install

**Playing a S.A.M mod?** Get the framework in four steps:

1. **[Subscribe on Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3763844472)** — so Steam pulls S.A.M in for mods that require it.
2. **[Download the installer](https://github.com/spider12223/SAM-Framework/releases/latest)** from GitHub Releases (`SAM_Framework_Installer.exe`).
3. **Run it once** — it auto-detects your Barony install, backs up your original `barony.exe`, and installs S.A.M (`barony.exe` + `typescript.js`, the compiler for TypeScript mod scripts). Nothing is deleted.
4. **Launch Barony** — enable mods in the **Mods** menu. A `sam_log.txt` in your Barony folder confirms S.A.M is running.

> Direct download: **[SAM_Framework_Installer.exe](https://github.com/spider12223/SAM-Framework/releases/latest/download/SAM_Framework_Installer.exe)** &nbsp;·&nbsp; To revert to vanilla, delete `barony.exe` and rename `barony_vanilla.exe` to `barony.exe`.

---

## What is S.A.M?

**S.A.M (Support All Mods)** is a patched Barony executable that turns Barony into a data-driven modding platform. Instead of writing and compiling C++, modders describe custom **classes**, **items**, **monsters**, **playable races**, **spells**, **status effects**, **sounds** and **models** in plain JSON files. S.A.M reads those files at launch — from any mod folder Barony already mounts — and registers the content into the running game: custom classes appear on the character-select screen with their own portraits, stats, skills, starting gear and spells; custom items slot into the game's item table; a custom race appears in the race picker wearing a body you chose, limb by limb. A built-in multiplayer sync check warns players when a lobby's mods don't match. No C++ knowledge required.

> S.A.M is a **framework**, not a standalone game. You need to own **[Barony on Steam](https://store.steampowered.com/app/371970/Barony/)** to use it.

---

## Install

S.A.M is a **patched Barony executable**, so you need to own **Barony on Steam**.

- **With the installer** — see [Quick Install](#quick-install). Subscribing on the Workshop alone does not install S.A.M: Barony mounts a Workshop item as a mod folder and never replaces its own exe.
- **Build it yourself** — follow [Build from source](#build-from-source-contributors) to produce a patched `barony.exe` against your own copy of Barony, back up your existing one, and drop the S.A.M build into:
  ```
  …/steamapps/common/Barony/barony.exe
  ```

Launch Barony as usual — S.A.M initializes automatically and writes `sam_log.txt` to the Barony folder. To go back to vanilla, verify the game files through Steam (or restore your backup).

> **This repository ships S.A.M's source, schemas, GUI and docs — not a prebuilt game binary.** Barony and any patched build of it belong to [Turning Wheel LLC](https://github.com/TurningWheel/Barony) and aren't ours to redistribute; S.A.M is built against a copy of Barony you already own.

---

## Use the Mod Builder (GUI)

The easiest way to make a mod is the web-based builder — no install, runs entirely in your browser:

### → **https://spider12223.github.io/SAM-Framework/**

- **Class Editor** — attributes, all 16 skills, starting items (searchable over every vanilla item), spells, stat growth, gold, and a custom portrait.
- **Item Editor** — category, equip slot, weight, value, attributes.
- **Mod Builder** — set your namespace + manifest, then export a ready-to-use `.zip`.
- **Validator** — check any JSON against the schemas with precise error paths.

Every dropdown in the tool is generated from the [schemas](schemas/) at runtime, so it always matches what the framework accepts.

---

## Scripting — Lua, JavaScript & TypeScript

**JSON defines what your content *is*. A script defines how it *behaves*.**

S.A.M embeds three sandboxed scripting runtimes and picks by file extension — write in whichever you know. Drop a `.lua`, `.js`, or `.ts` file next to any class JSON and S.A.M loads it automatically; no C++, no compiler, no build step. **All matching scripts load, and all receive every event** — one class can even mix languages. Beginners can ignore scripting entirely and everything still works.

| Language | Runtime | Since |
|---|---|---|
| **Lua 5.4** | vendored Lua | v0.3.0 |
| **JavaScript** | quickjs-ng | v0.4.0 |
| **TypeScript** | quickjs-ng + `typescript` | v0.4.0 — transpiled to JS once at load, cached by content hash |

```
mods/my_mod/
  classes/assassin.json     ← stats, skills, starting gear   (WHAT it is)
  classes/assassin.ts       ← behavior in TypeScript   ┐
  classes/assassin.js       ← behavior in JavaScript   ├ any / all of these
  classes/assassin.lua      ← behavior in Lua          ┘
```

### Writing a behavior script

Define an `on_event(event)` function. S.A.M calls it with a copied, primitive-only event (never engine pointers). Same shape in every language:

```ts
// TypeScript
function on_event(event: { name: string; player: number; amount: number }): void {
  if (event.name === "player.on_level_up") {
    sam_log("Leveled up to " + event.amount);
    sam_grant_item(event.player, "IRON_DAGGER");
  }
}
```
```lua
-- Lua
function on_event(event)
  if event.name == "player.on_level_up" then
    sam_log("Leveled up to " .. tostring(event.amount))
    sam_grant_item(event.player, "IRON_DAGGER")
  end
end
```

### Hooks & API

**Every script function and event is listed in [docs/function-reference.md](docs/function-reference.md)**, which is generated from the API definition and starts with the current totals — no count is written by hand here, because a number typed into prose is wrong the next time a function lands (this line said "168 functions and 65 events" long after both were true). Every one of them works in Lua, JavaScript and TypeScript alike, and each entry ends with a **Multiplayer:** line saying which machine it runs on. The same reference drives the [Mod Builder](https://spider12223.github.io/SAM-Framework/). What follows is the historical tour, kept because it explains the ideas rather than just listing names.

**41 gameplay hooks and 26 host API functions** — every hook fires in Lua, JavaScript and TypeScript alike, host-authoritative (server/singleplayer only). The tables below are the v0.3–v0.5 core; **[New in v0.6.0](#new-in-v060)** adds 30 hooks and 14 host APIs (timers, persistent data, custom cross-runtime hooks, player queries).

| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `player.on_level_up` | a player gains a level | `player`, `level`, `amount`, `stats` |
| `player.on_hit` | a player's melee weapon hits an entity | `player`, `target_uid`, `target_type`, `damage`, `weapon_type`, `lethal` |
| `player.on_kill` | a player's melee blow kills an entity | `player`, `target_uid`, `target_type`, `was_lethal` |
| `player.on_damage_taken` | a player takes damage (any source) | `player`, `damage`, `hp`, `maxhp`, `lethal`, `source_uid`, `source_type` |
| `player.on_death` | a player dies | `player`, `killer_type`, `killer_uid`, `killer_monster`, `obituary` |
| `player.on_equip` | a player equips an item | `player`, `item_type`, `slot` |
| `player.on_unequip` | a player unequips an item | `player`, `item_type`, `item_count`, `slot` |
| `player.on_item_use` | a player uses a consumable (potion / scroll / food) | `player`, `item_type`, `item_count`, `category` |
| `player.on_spell_cast` | a player casts a spell | `player`, `spell_id`, `spell_name`, `target_uid` |
| `player.on_gold_collected` | a player picks up gold | `player`, `amount`, `total_gold` |
| `player.on_floor_change` | a player descends to a new floor | `player`, `old_floor`, `new_floor` |

| API function | What it does |
|--------------|--------------|
| `sam_log(msg)` | write a line to `sam_log.txt` |
| `sam_message(player, text)` | show a message in the player's in-game log |
| `sam_grant_item(player, "ITEM_NAME")` | give a vanilla item to a player |
| `sam_grant_gold(player, amount)` | give gold to a player |
| `sam_spawn_item(x, y, "ITEM_NAME" [, status] [, beatitude] [, count])` | spawn a ground item at a map tile; returns its uid |
| `sam_get_stat(player, "STAT")` → number | read `STR`/`DEX`/`CON`/`INT`/`PER`/`CHR`/`HP`/`MAXHP`/`MP`/`MAXMP`/`GOLD`/`LEVEL`/`EXP` |
| `sam_set_stat(player, "STAT", value)` | set a stat (bounded — never exceeds max, etc.) |
| `sam_apply_effect(player, "EFFECT", ticks)` | apply a status effect (`LEVITATING`, `INVISIBLE`, `POISONED`, …) for N ticks (50/sec) |
| `sam_remove_effect(player, "EFFECT")` | clear a status effect |
| `sam_get_floor()` → number | current dungeon floor (0-based) |
| `sam_play_sound(soundId [, vol])` | play a sound effect for all players (a file in `sounds/` is ready to play; see [Sounds and music](docs/sounds-and-music.md)) |
| `sam_play_music(track)` / `sam_stop_music()` | take over the music for everyone, then hand it back |
| `sam_get_nearby_entities(player, radius)` → array | UIDs of creatures within `radius` tiles (max 32) |

<a id="new-in-v060"></a>

### New in v0.6.0 — 30 hooks + 14 APIs

**30 new gameplay hooks**, grouped by area (all fire in Lua/JS/TS, host-authoritative):

**Combat**
| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `player.on_attack_start` | a player starts an attack swing (any weapon) | `player`, `weapon_type`, `target_uid` |
| `player.on_block` | a player fully blocks a hit with a shield | `player`, `attacker_uid`, `attacker_type`, `damage_blocked` |
| `player.on_miss` | a player's melee swing connects with nothing | `player`, `target_uid`, `weapon_type` |
| `player.on_bleed_tick` | bleeding ticks damage on a player | `player`, `damage`, `stacks_remaining` |
| `player.on_poison_tick` | poison ticks damage on a player | `player`, `damage`, `stacks_remaining` |

**Items & inventory**
| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `player.on_item_identified` | a player identifies an item | `player`, `item_type`, `item_name` |
| `player.on_item_dropped` | a player drops an item | `player`, `item_type`, `floor_x`, `floor_y` |
| `player.on_item_broken` | a player's equipped item breaks | `player`, `item_type`, `slot` |
| `player.on_chest_opened` | a player opens a chest | `player`, `chest_uid`, `floor_x`, `floor_y` |
| `player.on_shop_entered` | a player opens trade with a shopkeeper | `player`, `shopkeeper_uid` |
| `player.on_item_bought` | a player buys from a shop | `player`, `item_type`, `gold_spent` |
| `player.on_item_sold` | a player sells to a shop | `player`, `item_type`, `gold_received` |

**Magic & effects**
| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `player.on_spell_learned` | a player learns a spell | `player`, `spell_id`, `spell_name` |
| `player.on_spell_failed` | a cast fizzles / is blocked | `player`, `spell_id`, `spell_name`, `reason` |
| `player.on_effect_applied` | a status effect is newly applied | `player`, `effect_name`, `duration_ticks` |
| `player.on_effect_removed` | a status effect ends (cleared or expired) | `player`, `effect_name` *(+`effect` id on expiry)* |

**World & exploration**
| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `world.on_trap_triggered` | an arrow/spike/magic trap fires | `trap_type`, `player`, `floor_x`, `floor_y`, `damage`\|`spell` |
| `world.on_monster_spawned` | a monster is summoned at runtime | `monster_uid`, `monster_type`, `monster_name`, `floor_x`, `floor_y`, `floor` |
| `world.on_chest_found` | a player first comes near a chest | `player`, `chest_uid`, `floor_x`, `floor_y` |
| `world.on_boulder_triggered` | a boulder trap launches | `floor_x`, `floor_y` |

**Player state**
| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `player.on_hunger_change` | hunger crosses a tier edge | `player`, `hunger`, `hunger_level`, `old_hunger_level` |
| `player.on_xp_gained` | a player gains XP from a kill | `player`, `amount`, `source_type`, `monster_type` (modifiable with `sam_modify_value`) |
| `player.on_proficiency_increased` | a skill rank goes up | `player`, `proficiency`, `proficiency_name`, `old_rank`, `new_rank` |
| `player.on_status_effect_tick` | active effect ticks *(throttled to 1/sec)* | `player`, `effect`, `effect_name`, `ticks_remaining` |

**Multiplayer & lifecycle**
| Hook | Fires when | Event fields |
|------|-----------|--------------|
| `player.on_player_joined` | a client joins the lobby | `player_index`, `player_name`, `class_id`, `race` |
| `player.on_player_left` | a client disconnects / times out | `player_index`, `player_name` |
| `player.on_player_revived` | a downed player is revived on a new floor | `player`, `revived_by`, `floor`, `revive_type` |
| `game.on_level_entered` | a floor finishes loading | `player`, `floor`, `level_name` |
| `game.on_game_start` | a new game begins | `player`, `class_id`, `class_name`, `race`, `race_name` |
| `game.on_game_end` | the game is won or the party wipes | `player`, `won`, `floor_reached`, `kills`, `time_played` |

**14 new host API functions:**

*Persistent mod data* — a per-mod key/value store on disk (`savegames/sam_mod_data/<namespace>/`), survives restarts:
| API function | What it does |
|--------------|--------------|
| `sam_save_data(key, value)` | persist a value (number, string, or table/object) for your mod |
| `sam_load_data(key)` → value | read it back (`nil`/`null` if unset) |
| `sam_delete_data(key)` | remove a key |

*Timers* — schedule callbacks by game tick (50/sec), host-only:
| API function | What it does |
|--------------|--------------|
| `sam_set_timer(id, delay_ticks, fn)` | run `fn` once after `delay_ticks` |
| `sam_set_repeating_timer(id, interval_ticks, fn)` | run `fn` every `interval_ticks` until cancelled |
| `sam_cancel_timer(id)` | cancel a pending timer by id |

*Custom hooks* — define your own events, delivered **cross-runtime** (Lua↔JS↔TS) to every loaded mod, so mods can talk to each other:
| API function | What it does |
|--------------|--------------|
| `sam_register_hook("namespace:name")` | declare a namespaced custom hook |
| `sam_fire_hook("namespace:name", event)` → count | fire it; returns how many scripts received it |

*Player queries*:
| API function | What it does |
|--------------|--------------|
| `sam_get_class(player)` → string | class id: `"namespace:class"`, or a vanilla class's name |
| `sam_is_class(player, class)` → bool | is the player that class? Takes the id, the display name or a vanilla name |
| `sam_get_kills(player)` → number | kills this session |
| `sam_get_time_played()` → number | ticks since the run started (50/sec) |
| `sam_get_equipped_item(player, slot)` → string | item in `weapon`/`shield`/`helmet`/`armor`/`gloves`/`boots`/`ring`/`amulet`/`cloak`/`mask` (`nil` if empty) |
| `sam_get_inventory_count(player, "ITEM")` → number | how many of an item the player holds |
| `sam_has_effect(player, "EFFECT")` → bool | whether a status effect is active |

```lua
-- v1.11.0 in action: persist a counter, run a timer, react to a new hook
function on_event(event)
  if event.name == "player.on_kill" then
    local kills = (sam_load_data("kills") or 0) + 1
    sam_save_data("kills", kills)                      -- survives restarts
    if kills == 10 then
      sam_register_hook("mymod:rampage")
      sam_fire_hook("mymod:rampage", { player = event.player })   -- any mod can listen
      sam_set_timer("cooldown", 250, function()        -- fire once in 5s
        sam_message(event.player, "Rampage over.")
      end)
    end
  end
end
```

All state-changing APIs are host-authoritative and validate their inputs; a bad call is a logged no-op, never a crash.

### Safety sandbox (all three runtimes)

Every script runs locked-down so a broken or malicious mod can't take down the game:

- **10 MB** memory cap per VM; a per-callback instruction/time budget with a watchdog — an infinite loop is killed in milliseconds (on JS the kill is even uncatchable by the script).
- No filesystem / network / OS: Lua has `os`/`io`/`dofile`/`loadfile`/`require` stripped; the JS/TS engine never links quickjs-libc, so there is no `fs`/`require`/`fetch`/`process`.
- A script error disables **only that script** — it never crashes the host.
- Scripts only ever receive **copied primitives** (ints, strings, UIDs), never a raw `Entity`/`Item` pointer — so a freed game object can't cause a use-after-free.
- Gameplay hooks run **host-authoritative** (server/singleplayer), so multiplayer stays in sync. Every function declares how it behaves in co-op and the game enforces it, carrying a call to the player's own machine when that is where the thing lives — see [Multiplayer](docs/multiplayer.md).

Working examples: [`examples/lua/assassin.lua`](examples/lua/assassin.lua) · [`examples/js/assassin.js`](examples/js/assassin.js) · [`examples/typescript/assassin.ts`](examples/typescript/assassin.ts).

---

## Make & publish a mod

A S.A.M mod is just a folder of JSON (plus optional portrait/model images):

```
my_mod/
  mod.json                 ← manifest: namespace, name, version, what it ships
  classes/
    my_class.json          ← conforms to class.schema.json
  items/
    my_item.json           ← conforms to item.schema.json
  portraits/
    my_class.png           ← optional 54×54 class-select icon
```

1. Build it in the [Mod Builder](https://spider12223.github.io/SAM-Framework/) (or by hand against the [schemas](schemas/)) and export the `.zip`.
2. **Reserve your namespace** by submitting a PR to [`registry/namespaces.json`](registry/namespaces.json) so two mods never collide on the same prefix.
3. **Test locally**: unzip into `…/steamapps/common/Barony/mods/<your_mod>/` and enable it from Barony's Mods menu.
4. **Publish to the Steam Workshop** as a Barony mod, and **list S.A.M as a required dependency** in your Workshop description so subscribers know they need the S.A.M build. Since S.A.M mods are JSON-only, they carry no compiled code — S.A.M does all the work at runtime.

Multiplayer: S.A.M sends a mod fingerprint from host to client on join and **warns** (never hard-blocks) when the two don't match, so mismatches are obvious before a run. The fingerprint carries each mod's version and a digest of its declared files, so "same version, different files" is reported as its own kind of mismatch instead of surfacing as a desync mid-run.

Saves: every save records what each custom item id meant (`ns:item`). When a save is read, custom items are re-matched by name, so adding, removing or renaming mods no longer turns a saved item into a different mod's item. An item whose mod is not loaded is dropped with a line in the log, and it stays in the file until you save again.

New to this? Follow **[Getting Started →](docs/getting-started.md)** to build a class + item in ~5 minutes.

### Autocomplete as you type

S.A.M publishes its schemas so **VS Code validates and autocompletes your JSON** — every field's valid options in a dropdown, red squiggles on typos before you ever launch. No extension needed. Either add a `$schema` line to each file:

```json
{ "$schema": "https://spider12223.github.io/SAM-Framework/schemas/class.schema.json", "id": "mymod:myclass", ... }
```

…or copy this repo's [`.vscode/settings.json`](.vscode/settings.json) into your mod folder to map every file automatically. The [Mod Builder](https://spider12223.github.io/SAM-Framework/) stamps `$schema` into everything it exports, so exported mods get this for free.

---

## Scripting reference

Every event your script can receive, which ones you can **cancel** or **change the number
of**, the item and monster **traits**, and the console commands for testing without playing:

**[docs/scripting-reference.md](docs/scripting-reference.md)**

If you are about to hardcode an item or effect id, read the "Never hardcode an id" section
first — the enum values are not what you would guess and a wrong one fails silently.

## Multiplayer

Your script's runtime code runs on the **host**; you name players by index, and S.A.M carries
each call to the machine it has to run on. Every function carries one of seven kinds (`host`,
`owner`, `screen`, `read`, `all`, `local`, `any`) that the game enforces, and every event says
which machine it fires on. How the model works, what a player without S.A.M can and cannot
receive, and how to test a co-op game alone on one computer:

**[docs/multiplayer.md](docs/multiplayer.md)**

## Keys and sliders in the game's menus, the loot pool, and game speed

A mod can register a rebindable action that appears in Settings > Controls > Bindings and a
slider, toggle, dropdown or text box in a MOD SETTINGS section of Settings > General, both
persisted; shape the loot pool with six tables and nine generation events instead of replacing
`items.json`; and run the world faster or slower in singleplayer. `examples/GameSpeedControl` and
`examples/ItemRandomizer` are two community mods rebuilt on those.

**[docs/mod-settings.md](docs/mod-settings.md)** · **[docs/loot-and-shops.md](docs/loot-and-shops.md)** · **[docs/game-speed.md](docs/game-speed.md)**

## Towns, exits, and your own colours on the game's interface

A mod can send the party to any map by name, put a labelled way there on any tile, refuse or
redirect any way off a floor, and bring the party back to the same rooms; a run saved in town
continues in town. `examples/TownHub` is a town between the floors in about 70 lines. And one line
recolours the pictures of the game's interface: `examples/NeonHotbar` is that line.

**[docs/worlds-and-assets.md](docs/worlds-and-assets.md)**

## Your own things inside the game's windows

A mod can put its own picture buttons inside the inventory, the shop or any other window of the game,
ask a player to choose an item, take an item dropped on a button, and give an item its own border,
picture rows, label and right-click entries. `examples/RuneForge` does all of it in about 40 lines.

**[docs/scripting-reference.md](docs/scripting-reference.md#your-own-things-inside-the-games-windows-new-in-3180)**

## Two whole mods to start from

`examples/CardChooser` deals three cards at every level up and you keep one, with the mouse or a
controller; `examples/EndlessMode` lets you go on below the last floor. Both work online.

## Places that look like yours

Add your own walls, floors, ceilings, pools and skies next to the game's, and say on which maps they
appear. `examples/WaveArena` is a whole wave survival mode built on it: two arenas, 40 waves, four
bosses with a health bar, a merchant, and armor sets that get stronger the more of them you wear.

**[docs/worlds-and-assets.md](docs/worlds-and-assets.md#your-own-walls-floors-and-skies-new-in-3190)**

## Use anything, items that remember, maps that run scripts

A mod can let players press Use on anything it made (a quest giver, a bench, an altar), write on one
item so it counts its kills or carries an enchantment through trades, floors and saves, and answer a
script a map maker put in the level editor.

**[docs/scripting-reference.md](docs/scripting-reference.md)**

## Classes that play by their own rules

Attack speed, armour that weighs nothing, a second blade in the other hand, a hero drawn larger, a class
that starts as one race, an entry of your own in an item's menu, a bow that fires what you want, damage
that counts as the player's, and monsters with their own head, arms and legs.

**[docs/scripting-reference.md](docs/scripting-reference.md)**

## Party members, lobby cards, and a party that carries the run

A mod can put a creature in the party the way a player is (a class's kit and growth, waited for at
exits, back next floor if it falls), add links and cards of its own to empty player slots in the
lobby, and, while a party member it set to `carry_on` still stands, keep the run going after every
player is down.
`examples/PartyTest` runs party members in a real game and `examples/PartyCarryTest` a party that carries the run.
Companion mods are the obvious use. (New in 3.14.0; a card's character and note in 3.16.0.)

**[docs/party-and-lobby.md](docs/party-and-lobby.md)**

**[docs/ally-items.md](docs/ally-items.md)** (new in 3.14.0): read what an ally carries and wears, dress it, and move items between a player and it. `examples/ItemMoveTest` runs it in a real game, on the host's own player. From 3.16.0 a mod can also lock a gear slot, move items between allies, and make one drink or read (`examples/GearLockTest`, `examples/PocketTest`).

## Testing a mod without playing it

`barony.exe -samtest=YourMod` loads the mod, starts a game, lets it run its own checks and exits
with a code: 0 everything passed, 1 something failed, 2 it never finished, 3 the mod could not be
loaded (a folder that would not mount, or a script that failed to parse or errored at load). One
command, no menus, nobody at the keyboard. `examples/HelloTest` is the smallest mod it can run and
the one to copy:

```bash
tools/run_mod_test.sh HelloTest
```

**[docs/testing-mods.md](docs/testing-mods.md)**

## Schema reference

All content is validated against JSON Schemas (draft-07), which are the single source of truth for the framework, the GUI, and editor autocomplete:

| Schema | Describes |
|---|---|
| [`mod.schema.json`](schemas/mod.schema.json) | The `mod.json` manifest |
| [`class.schema.json`](schemas/class.schema.json) | A custom class |
| [`item.schema.json`](schemas/item.schema.json) | A custom item / weapon |
| [`monster.schema.json`](schemas/monster.schema.json) | A monster variant, with its own stats, gear and spawns |
| [`race.schema.json`](schemas/race.schema.json) | A playable race: host body, its own limb models, allegiances, sight in the dark |
| [`spell.schema.json`](schemas/spell.schema.json) | A castable custom spell |
| [`effect.schema.json`](schemas/effect.schema.json) | A custom status effect |
| [`sound.schema.json`](schemas/sound.schema.json) | A sound your mod adds or replaces (usually not needed: see [Sounds and music](docs/sounds-and-music.md)) |
| [`recipe.schema.json`](schemas/recipe.schema.json) | What the tinkering kit can build |
| [`patch.schema.json`](schemas/patch.schema.json) | A layered patch to an existing data file |

A human-readable field reference is generated from these by [`tools/gen_schema_docs.mjs`](tools/gen_schema_docs.mjs), and the ship gate refuses a release where it has fallen behind, so it cannot describe a field the schemas do not have: **[Schema Reference →](https://spider12223.github.io/SAM-Framework/docs/schema-reference.html)** (or open [`docs/schema-reference.html`](docs/schema-reference.html) locally).

---

## Build from source (contributors)

S.A.M is a set of C++ files compiled **into** a patched Barony, plus a standalone React GUI.

**The GUI** (pure frontend, no backend):
```bash
cd gui
npm install
npm run dev      # http://localhost:5173
npm run build    # static site in dist/
```

**The framework** (`framework/*.cpp`) is compiled into a patched Barony. The patched source is the separate public repository [Barony-SAM](https://github.com/spider12223/Barony-SAM): Barony's own source with S.A.M's engine hooks added, still under Barony's BSD 2-Clause licence. Put it next to this repository (this folder must be named `SAM-Framework`) and build it from there. Barony's source is not included in this repository, and you still need your own copy of Barony to play.

To work on S.A.M itself (the module map, how to add a function, an event or a field, and the checks a
change has to pass), read **[CONTRIBUTING.md](CONTRIBUTING.md)**.

> Barony's own source is **not** included in this repository and is not ours to redistribute — it belongs to [Turning Wheel LLC](https://github.com/TurningWheel/Barony). S.A.M only ships its own framework code, schemas, GUI, and docs.

---

## Repository layout

```
framework/       C++ compiled into the patched Barony (loader, content registries, Lua and JS runtimes, multiplayer)
gui/             React + Vite Mod Builder web app (deployed to GitHub Pages)
schemas/         JSON Schema definitions — the source of truth
docs/            Guides, the scripting and function references, the generated schema reference
examples/        Complete example mods, and HelloTest (the smallest self-testing mod)
assets/          Art and models built into the framework (the Hunter's Workbench)
tools/           Doc generators, the unattended test runner, the version check, a .vox helper
installer/       Source of SAM_Framework_Installer.exe
workshop_upload/ What the Steam Workshop item ships (description, README, sam.d.ts, function reference)
registry/        Public namespace registry (submit a PR to reserve yours)
release-notes/   One file per release
```

## Contributors

- **[RumpleIVSkin](https://github.com/RumpleIVSkin)**: party members, lobby cards and gear on allies
  (`sam_party_*`, `sam_lobby_*` and the ally item functions; 3.14.0), and the companion tools: gear locks,
  potions and scrolls, tactics, nametags, colours, speech bubbles and item buttons (3.16.0). Then companion moves: parrying, raised
  shields, sneaking, thrown gadgets, aimed spells and the glint of a nametag (3.19.0).

Want your name here? [CONTRIBUTING.md](CONTRIBUTING.md) is the map of where things live and how a
feature reaches a mod.

## License

S.A.M's own code, schemas, GUI, and docs are released under the [MIT License](LICENSE). Barony is © Turning Wheel LLC; you must own it to use S.A.M.

## License & Attribution

S.A.M Framework is built on Barony's open source release.
Barony is licensed under the BSD 2-Clause License.
Copyright (c) 2013-2020, Turning Wheel LLC

S.A.M Framework code is original work by spider12223, with the contributions listed under [Contributors](#contributors), written with AI assistance. The framework source is available at:
https://github.com/spider12223/SAM-Framework

When S.A.M is distributed as a patched binary, the BSD 2-Clause copyright notice above is reproduced (as that license requires). Full third-party license texts for Barony and its bundled libraries (Dear ImGui, SDL, RapidJSON) are reproduced in [NOTICE.txt](NOTICE.txt).
