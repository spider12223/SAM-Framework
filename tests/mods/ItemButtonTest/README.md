# Item Button Test

An unattended in-game test of `sam_ui_item_button` and `sam_ui_item_button_style` (new in 3.16.0).

```
tools/run_mod_test.sh ItemButtonTest
```

It gives player 0 a potion and a quiver of 3, opens a panel and puts item buttons in it: one from the potion's uid,
one from the quiver's `sam_get_inventory` row, one from a uid that names nothing (an empty slot that still answers
true) and one from an empty table. It checks that a `sam_get_inventory` row carries `appearance` (new in 3.16.0),
which Barony's icon depends on for spells, tomes and items with several pictures. It checks the refusals (a panel that is not open, a style on a widget that is not
an item button), that a style can be set and cleared, and that the same id again updates in place. Then the party goes
down a floor: the panel must still be open and the item button still there. `lock.png` is the test's own 8x8 picture.

How the buttons look (the item's icon, the count, the outline, the corner picture) and real clicks are not checked
here: an unattended run cannot see the screen or move the mouse. Check those by hand.
Ends with `sam_test_done`. On a build without `sam_ui_item_button` it stops at the first call.

## Hands-on checklist

Give yourself a potion you have not identified, an identified item, and a quiver of arrows. Make a panel that shows
them with `sam_ui_item_button`, with and without `sam_ui_item_button_style` (an outline colour, then a corner image).

- [ ] The icons look like the ones in Barony's inventory.
- [ ] An unidentified potion looks unidentified.
- [ ] Arrows show their count at the bottom right, and at the bottom left when a corner image is set.
- [ ] The count is readable over the icon (the digits sit above the sprite, not under it).
- [ ] The outline colour shows.
- [ ] Left click and right click, each with and without Shift, call `ui.on_click` and `ui.on_right_click`.
- [ ] In a modal panel, the mouse over an item shows Barony's item box beside it, whole, also at the right and bottom
      edge of the screen. The unidentified potion says so. An empty slot shows none.
- [ ] After taking the stairs the panel is drawn again.
- [ ] Online, from a client: all of the above, plus a companion's item on the client's own panel.
