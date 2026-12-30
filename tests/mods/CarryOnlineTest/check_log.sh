#!/usr/bin/env bash
# check_log.sh <the joiner's log>: what the joiner's own bag and chest windows showed, in this order
grep "Carry probe:" "$1"
want=(
	"worn: 9 rows, |rings ring_strength ring_strength ring_strength,"
	"opened: 9 rows, bag 142 high [0+48] [48+40] [88+40] [128+14],|2 chests 2 lids on the floor, chest food_apple*3."
	"the second page: 9 rows,|chest iron_sword*1."
	"taken: 9 rows,|on the floor, chest."
	"next floor: 9 rows,|rings ring_strength ring_strength ring_strength,"
	"the end: 6 rows,|rings ring_strength, "
)
i=0
while IFS= read -r line; do
	[[ $i -lt ${#want[@]} && "$line" == *"${want[$i]%%|*}"*"${want[$i]#*|}"* ]] && i=$((i + 1))
done < <(grep "Carry probe:" "$1")
[[ $i -eq ${#want[@]} ]] || { echo "not shown: ${want[$i]}"; exit 1; }
