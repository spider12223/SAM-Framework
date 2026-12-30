#!/usr/bin/env bash
# check_log.sh <log>: what the bag and chest windows showed at every step, in this order
grep "Carry probe:" "$1"
want=(
	"start: 6 rows, "
	"rings: 6 rows, bag 102 high [0+102], used to row 5, rings ring_protection ring_strength ring_strength,"
	"three rows more: 9 rows, "
	"with the cloak too: 11 rows, bag 222 high [0+48] [48+40] [88+40] [128+40] [168+40] [208+14], used to row 11,"
	"one row more: 7 rows, bag 62 high [0+48] [48+14], used to row 7,"
	"page one: 7 rows,"
	"page two: 7 rows,"
	"page one again: 7 rows,"
	"next floor: 7 rows,"
)
shown=("" "" "" "" "" "chest iron_sword*1 food_apple*3." "chest iron_axe*1." "chest iron_sword*1 food_apple*3 iron_helm*1." "rings ring_protection ring_strength ring_strength,")
i=0
while IFS= read -r line; do
	[[ $i -lt ${#want[@]} && "$line" == *"${want[$i]}"*"${shown[$i]}"* ]] && i=$((i + 1))
done < <(grep "Carry probe:" "$1")
[[ $i -eq ${#want[@]} ]] || { echo "not shown: ${want[$i]} ... ${shown[$i]}"; exit 1; }
