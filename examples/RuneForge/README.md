# Rune Forge

Your inventory gets a round button beside your character. Click it, choose a weapon, and for 100
gold it carries a rune: 3 more damage on every hit, a blue border and a line of its own in its box.
Dragging a weapon onto the button does the same, and so does "Carve a rune" in the weapon's
right-click menu.

Needs S.A.M 3.18.0.

| what | how |
|---|---|
| a button inside the game's own window | `sam_ui_open`, `sam_ui_button`, then `sam_ui_attach("forge", "character", "bottomleft", 0, -16)` |
| that looks like one of the game's | `sam_ui_button_style` with three pictures and a tip |
| "which weapon?" | `sam_pick_item`, answered by `player.on_item_picked` |
| dropping a weapon on the button | `ui.on_item_drop` |
| an entry on every weapon | `sam_set_item_action("WEAPON", ...)`, answered by `player.on_item_action` |
| the weapon's own box | `sam_customize_item` with `rows`, `frame`, `label` and `badge` |
| the 3 damage | `player.on_before_hit` |

**Good to know**

- A box only shows words. The damage comes from the last lines of `main.lua`.
- The button needs a mouse. Players with a controller use the right-click entry.
- Bows and spells do not go through `player.on_before_hit`, so a rune on a bow only helps when you
  hit somebody with it.
- The pictures in `art/` were drawn for this example. Use them if you like.
