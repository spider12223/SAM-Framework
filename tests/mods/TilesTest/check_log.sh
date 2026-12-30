#!/bin/bash
# The pictures as the graphics card has them, and what the log says about the mistakes in mod.json.
f=0; want() { grep -qF -- "$1" "$2" || { echo "not in the log: $1"; f=1; }; }
want "tilestest:wall C82828" "$1"; want "tilestest:floor 28C828" "$1"; want "tilestest:pool 2828C8" "$1"; want "tilestest:missing FF00FF" "$1"
want "there is no tile called 'nonsense'" "$1"; want "no_such_file.png" "$1"; want "not a tile" "$1"
exit $f
