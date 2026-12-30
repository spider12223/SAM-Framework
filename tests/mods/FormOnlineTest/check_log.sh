#!/usr/bin/env bash
# check_log.sh <log>: what the joiner's own machine drew of the joiner, line by line and in this order
grep "Forms probe:" "$1"
want=(
	"player 1: form none, body own, limbs"
	"player 1: form troll, body own, limbs, hand own"
	"player 1: form goblin, body formonlinetest:beast, no limbs, lowest 7.50, middle 0.00, hand formonlinetest:paw."
	"player 1: form none, body formonlinetest:beast, no limbs, lowest 7.50, middle 0.00, hand formonlinetest:paw."
	"player 1: form none, body own, limbs"
)
i=0
while IFS= read -r line; do
	[[ $i -lt ${#want[@]} && "$line" == *"${want[$i]}"* ]] && i=$((i + 1))
done < <(grep "Forms probe:\|UNSEEN\|NEW FLOOR" "$1")
[[ $i -eq ${#want[@]} ]] || { echo "not drawn: ${want[$i]}"; exit 1; }
