#!/usr/bin/env bash
# check_log.sh <log>: the probe line of a KitTest run as kittest:shadow
grep "Kit probe:" "$1"
grep -q "Kit probe: off hand yes then no, coat stays yes, stranger no then yes then no, menu Consume of [0-9]*, drawn x1.50 with all limbs, feet at 7.50, worn weight 0 of [1-9][0-9]*, draw time x0.50, pushes boulders yes, 4 creature parts of a mod's own\." "$1" \
	&& grep -q "sam_spawn_monster: spawn failed (blocked tile?)" "$1" && ! grep -q "no monster declared as 'kittest:servant'" "$1"
