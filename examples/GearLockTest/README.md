# Gear Lock Test

An unattended in-game test of `sam_monster_lock_slot` (new in 3.16.0).

```
tools/run_mod_test.sh GearLockTest --timeout 300
```

It makes two humans follow player 0 and dresses each in a leather helm. Ally B's helmet slot is locked, ally C's is
not, and an iron helm is dropped next to each. After ten seconds C must have swapped (Barony's own AI, so the check can
fail) and B must still wear the same leather helm. It also checks every refusal, unlocking, that unequipping drops
the lock, and that an item equipped into a locked slot is kept locked. Then the party goes down a floor: B's slot must
still be locked and C's must not, and emptying B's slot must drop its lock. Last, no gear on six freshly spawned
monsters may read as locked.
Ends with `sam_test_done`. On a build without `sam_monster_lock_slot` it stops at the first call.
