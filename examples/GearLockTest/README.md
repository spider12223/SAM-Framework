# Gear Lock Test

An unattended in-game test of `sam_monster_lock_slot` (unreleased).

```
tools/run_mod_test.sh GearLockTest
```

It makes two humans follow player 0 and dresses each in a leather helm. Ally B's helmet slot is locked, ally C's is
not, and an iron helm is dropped next to each. After ten seconds C must have swapped (Barony's own AI, so the check can
fail) and B must still wear the same leather helm. It also checks every refusal, unlocking, that unequipping or being
replaced in the slot leaves an item unlocked, and that the gear of freshly spawned monsters never reads as locked.
Ends with `sam_test_done`. On a build without `sam_monster_lock_slot` it stops at the first call.
