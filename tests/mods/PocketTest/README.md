# Pocket Test

An unattended in-game test of what an ally carries (new in 3.16.0).

```
tools/run_mod_test.sh PocketTest --timeout 300
```

- `attack`, `ac` and `keep` in the rows of `sam_monster_get_inventory`, and `sam_monster_keep_item` with every refusal.
- Barony's own creatures leave kept items alone: an automaton does not melt two kept swords, and a goatman does not
  throw a kept potion, take a kept mace in hand or use a kept dagger. Each then does it with the same items
  unmarked, so the checks can fail.
- The four scrolls of `sam_monster_use_item`, with the exact result of each, and every refusal.
- `sam_move_ally_item`: whole stacks, parts, refusals, and 200 random moves between two allies and the player, after
  each of which every loaf must still be there once.
- The mark after a floor change and after a polymorph (`spells/turn.json`, cast by a goblin).

Not here: an ally of another player (`not_owner`) and the mark after a save and load. Both need more than one game.
Nor a kept bow (`getRangedWeaponItemNodeInInventory`) and a kept spellbook (`spellbookNodeInInventory`,
`monsterHasSpellbook`): only a creature at a distance, and only a shadow, look for those.
Ends with `sam_test_done`. A missing function counts as a failed check, so it also ends on an older S.A.M.
