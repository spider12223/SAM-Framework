# Wave Arena

Before a new run starts you pick an arena: the Red Canyon, the Jade Temple, or the dungeon as always.
In an arena you survive 40 waves. Every tenth is a boss, a merchant comes after every fifth, and
whoever is left at the end walks out into the dungeon with what they earned.

Needs S.A.M 3.19.0.

| what | how |
|---|---|
| walls, floors, a pool and a sky of its own | `tiles` and `paint_maps` in `mod.json` |
| the arenas | two small maps, `maps/arena_*.lmp`, and `sam_travel_to_map` |
| choosing one | `sam_ui_open`, `sam_ui_image`, `sam_ui_button` and `ui.on_click` |
| a boss with a name and a health bar | `sam_set_monster_name`, `sam_set_scale` and `sam_hud_bar` |
| its phases | its health, read twice a second: helpers, charges, then more strength |
| the merchant | `sam_spawn_monster("shopkeeper")` and `sam_set_shop_stock` |
| armor sets | `sam_get_equipped_item` and `sam_add_stat_modifier`; `sam_customize_item` puts it in the item's box |

The waves, monsters, bosses, arenas and sets are lists at the top of `main.lua`. Change them, or add a
line. `make_arenas.py` draws the tiles and builds the maps (it needs Python and Pillow, only if you want
to change them); a map made in Barony's editor works just as well.

**Good to know**

- Every monster is told to be hostile. Some kinds like some races, and a friend would never end a wave.
- A saved run continues in the arena and starts its wave again.
- Online everybody fights together, with more monsters and tougher bosses. The host picks the arena.
