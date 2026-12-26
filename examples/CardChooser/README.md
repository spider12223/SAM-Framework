# Card Chooser

Every level you gain puts three cards on the screen, and you keep one for the rest of the run. Take
a card you already own and it grows: Strength 1 is +2 strength, Strength 2 is +4, and so on. There
are ten, from Thick Skin to Vampire. The level itself still gives what it always gives.

You have to take one. The game nearly stands still while you choose, and nothing can hurt you.

Needs S.A.M 3.18.0.

| what | how |
|---|---|
| knowing when | `player.on_level_up` |
| the cards | `sam_ui_open` with `modal` on, `sam_ui_image` and `sam_ui_label`, and a see-through `sam_ui_button` over each |
| mouse or controller | nothing to do: a modal panel takes both |
| three different cards | `sam_random`, so a run from the same seed deals the same ones |
| cards that change a number | `sam_add_stat_modifier` and `sam_set_attack_speed` |
| cards that do something | `on_monster_died` and `on_damage_multiplier` |
| time to think | `sam_set_game_speed` and `sam_set_damage_immune` |
| keeping them in the save | `sam_world_save` |

**Your own cards.** Add a line to `CARDS` at the top of `main.lua`. One that changes a stat needs
nothing else:

```lua
{ id = "wise", name = "Wise", icon = "inspiration", each = 3, stat = "PER", text = "+%d perception" },
```

**Good to know**

- Online the game cannot wait, so it goes on around you. Each player chooses on their own screen and
  cannot be hurt for the first ten seconds.
- In split screen the cards of every player come up on the one screen, one player after another, and
  whoever has the mouse and keyboard picks.
- The pictures in `art/` were drawn for this example. Use them if you like. The icons are the game's.
