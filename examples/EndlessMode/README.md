# Endless Mode

The game is as it always was until you win. Then it asks: finish the run, or go deeper? Deeper is
the whole dungeon again, from the mines down, and every floor has monsters with 5% more health and
damage than the one above. Your deepest floor is remembered from run to run.

Needs S.A.M 3.18.0.

| what | how |
|---|---|
| noticing that you won | `player.on_before_exit` with `kind` "victory"; `return false` keeps the party here |
| the question | `sam_ui_open`, `sam_ui_button` and `ui.on_click` |
| floors the game does not have | `sam_travel_to_map("mine", { floor = 36 })` |
| stronger monsters | `sam_set_monster_stat` and `sam_add_monster_stat_modifier` |
| those that come later | `world.on_monster_spawned` |
| your deepest floor | `sam_save_data` |

Change `HARDER` at the top of `main.lua` to make it kinder or crueller.

**Good to know**

- Bosses come round again too, and their floors open the way they always do.
- "Finish the run" is the game's own ending: step into the portal once more.
- Floor numbers stop at 250. The way down from there leads to another floor 250.
- Online, whoever steps into the portal answers for everybody.
