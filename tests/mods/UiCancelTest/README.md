# Ui Cancel Test

An unattended in-game test of `ui.on_cancel` (new in 3.16.0): Escape pressed while a mod's modal panel is on screen.

```
tools/run_mod_test.sh UiCancelTest --escape 300,400,500,600
```

`--escape` stands in for the Escape key. It holds the key down on each listed game tick, counted as this mod's
`on_tick` calls from game start (the first call is tick 1), so the press goes through Barony's own Escape check.
The mod opens its panels 50 ticks before each press and judges the result 50 ticks after it:

| tick | what is open | press at | expected |
|---|---|---|---|
| 250 | modal `a` and `b` | 300 | two events (`a`, then `b`), each with `player` 0 and this mod; the handler closes `b`; `a` is still open |
| 350 | non-modal `c` | 400 | no event |
| 450 | nothing | 500 | no event |
| 550 | modal `a` | 600 | one event |

Ends with `sam_test_done`. On a game without `ui.on_cancel` it fails (no events).

## Hands-on checklist

The unattended run cannot press a real key or go online. Open a modal panel from any mod that closes itself on
`ui.on_cancel`, then check:

1. Real Escape on the host: the mod's window closes, and the pause menu does not open.
2. Escape again with no window open: the pause menu opens as usual.
3. Escape with the inventory also open: Barony closes the inventory as usual and the mod's window stays.
4. Escape from an online client: the host's mod closes that client's window.
