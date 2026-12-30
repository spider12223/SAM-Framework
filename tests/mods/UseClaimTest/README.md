# Use Claim Test

An unattended in-game test of `sam_claim_use` and `player.on_use_entity` (new in 3.16.0).

```
tools/run_mod_test.sh UseClaimTest --modifiers shift,none,shift
```

The mod claims Shift + use on the player's own follower at load, and checks that claiming twice is fine and that an
unknown target or modifier is refused. Then a human follows player 0: player 0 faces it and presses Use. `--modifiers` stands in for the held keys, one entry
per claimed-use decision on the follower: with Shift the event must fire with the right fields, once, and with nothing
held it must not. Last, with that companion gone (its menu is closed with it), a shopkeeper that is not your follower
gets a Use with Shift, which must fire nothing.
Ends with `sam_test_done`. On a build without `sam_claim_use` it stops at load.

## Hands-on checklist

The unattended run cannot press a real key. With the test mod loaded (it claims Shift + use on your companion), check
these yourself:

1. Shift + Use on your companion: no menu opens, and `sam_log.txt` shows the event once.
2. Plain Use on your companion: the menu opens as normal, no event.
3. Shift + Use on a door: the door opens as normal, no event.
4. Shift + C (Show NPC Commands) on your companion: no event, and Barony behaves as without the mod.

Then repeat 1 to 3 online, from a client.
