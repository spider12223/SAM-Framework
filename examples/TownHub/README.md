# Town Hub

A town to come back to. Every dungeon floor has a trap door to town where you arrive. In town the
shops are open, nobody is an enemy, nobody gets hungry and every chest is your stash. Two ways
lead back: to the deepest floor you reached, with the rooms it had, and to the first floor.

Made after the idea of *Town Hub* on the Workshop, whose own maps and art are not used here. The town is Barony's own
`hamlet` map, so this folder holds no map. To use yours, put `maps/yourtown.lmp` in the mod and
change `TOWN` at the top of `main.lua`.

| what | how |
|---|---|
| a way to town on each floor | `sam_spawn_exit(x, y, { map = TOWN, label = "Go to town" })` |
| the same floor again | keep `sam_get_map_seed()`, pass it back as `seed` |
| remembered in the savegame | `sam_world_save` / `sam_world_load` |
| a peaceful town | `sam_set_monster_allegiance(uid, "peaceful")`, `sam_set_map_flag("no_hunger")` |
| the stash | `sam_set_chest_stash(chest)` |
| the town's own way out leads back | `player.on_before_exit`, refused, then `sam_travel_to_level` |

**Good to know**

- A floor you come back to has the same rooms, but its creatures and loot are new. That makes the
  game easier. To avoid it, keep a list of visited floors and remove what is there.
- Shops have new stock on each visit.
- Online, everybody travels together and everybody needs S.A.M. A run saved in town continues in town.
- Barony counts no Steam achievements while mods are on.
