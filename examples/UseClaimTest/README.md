# Use Claim Test

An unattended in-game test of `sam_claim_use` and `player.on_use_entity` (unreleased).

```
tools/run_mod_test.sh UseClaimTest --modifiers shift,none,shift
```

The mod claims Shift + use on the player's own follower at load, and checks that claiming twice is fine and that an
unknown target or modifier is refused. Then a human follows player 0 one tile ahead: player 0 faces it and presses Use.
`--modifiers` stands in for the held keys, one entry per claimed-use decision on the follower: with Shift the event
must fire with the right fields, and with nothing held it must not. Last, a wild goblin one tile ahead gets a Use with
Shift, which must fire nothing.
Ends with `sam_test_done`. On a build without `sam_claim_use` it stops at load.
