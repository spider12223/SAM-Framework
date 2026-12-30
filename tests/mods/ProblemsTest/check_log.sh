#!/bin/bash
# bash check_log.sh <sam_log.txt>   what the log must and must not say after ProblemsTest
log="$1"; bad=0
want()  { grep -qF "$1" "$log" && echo "PASS  says: $1" || { echo "FAIL  missing: $1"; bad=1; }; }
never() { grep -E "no function called|no event called" "$log" | grep -qF "$1" && { echo "FAIL  should not name $1"; bad=1; } || echo "PASS  silent about $1"; }
want "main.lua:9: this S.A.M has no function called sam_grant_itm. Did you mean sam_grant_item?"
want "main.lua:10: this S.A.M has no function called sam_completely_made_up_thing_nobody_has."
want "main.lua:11: this S.A.M has no function called sam_get_leader. Did you mean sam_get_follower_leader?"
want "main.lua:16: there is no event called 'player.on_spel_cast'. Did you mean 'player.on_spell_cast'?"
want "Class file not found"
for n in sam_in_a_comment sam_in_a_block_comment sam_in_a_string sam_my_own sam_from_the_future party.on_member_spawned; do never "$n"; done
[ "$(grep -cE "no function called|no event called" "$log")" = 4 ] && echo "PASS  four lines, no more" || { echo "FAIL  not four lines"; bad=1; }
exit $bad
