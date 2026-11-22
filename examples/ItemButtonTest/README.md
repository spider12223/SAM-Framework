# Item Button Test

An unattended in-game test of `sam_ui_item_button` and `sam_ui_item_button_style` (unreleased).

```
tools/run_mod_test.sh ItemButtonTest
```

It gives player 0 a potion and a quiver of 3, opens a panel and puts item buttons in it: one from the potion's uid,
one from the quiver's `sam_get_inventory` row, one from a uid that names nothing (an empty slot that still answers
true) and one from an empty table. It checks that a `sam_get_inventory` row carries `appearance` (unreleased),
which Barony's icon depends on for spells, tomes and items with several pictures. It checks the refusals (a panel that is not open, a style on a widget that is not
an item button), that a style can be set and cleared, and that the same id again updates in place. Then the party goes
down a floor: the panel must still be open and the item button still there. `lock.png` is the test's own 8x8 picture.

How the buttons look (the item's icon, the count, the outline, the corner picture) and real clicks are not checked
here: an unattended run cannot see the screen or move the mouse. Check those by hand.
Ends with `sam_test_done`. On a build without `sam_ui_item_button` it stops at the first call.
