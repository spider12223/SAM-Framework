#!/usr/bin/env bash
# check_log.sh <kept log>: what ScriptRulesTest should have said on the screen and in the log
bad=0
has() { if grep -qaF "$2" "$1"; then echo "PASS  $3"; else echo "FAIL  $3"; bad=1; fi; }
has "$1" 'The mod scriptrules had 3 errors in scriptrules:boom. That part of it is off until the next floor' "the player is told which mod and event"
has "$1" 'The mod scriptrulesjs had 3 errors in scriptrules:boom_js.' "the same for a JavaScript mod"
has "$1" 'The mod scriptrulesloop was stopped: it ran too long.' "the player is told a script was stopped"
has "$1" 'there is no class "scriptrules:nobody"' "a class name that does not exist is reported"
exit $bad
