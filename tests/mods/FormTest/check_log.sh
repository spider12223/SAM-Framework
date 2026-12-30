#!/usr/bin/env bash
# check_log.sh <log>: what the game drew at every step, line by line and in this order
grep "Forms probe:" "$1"
want=(
	"form none, body own, limbs"
	"form troll, body own, limbs, hand own"
	"form rat, body own"
	"form none, body own"
	"form goblin, body own, limbs"
	"form none, body own, limbs"
	"form none, body formtest:paw, no limbs, lowest 7.50, middle 0.00, hand formtest:paw."
	"lowest 4.50, middle 0.00, hand none."
	"body formtest:beast, no limbs, lowest 7.50, middle 0.00, hand none."
	"body formtest:step,"
	"body formtest:bite,"
	"UNSEEN"
	"body formtest:beast, no limbs, unseen"
	"body formtest:beast, no limbs, lowest"
	"form spider, body formtest:beast, no limbs, lowest 7.50"
	"form none, body formtest:beast, no limbs, lowest 7.50"
	"NEW FLOOR"
	"form none, body own, limbs"
)
i=0
while IFS= read -r line; do
	[[ $i -lt ${#want[@]} && "$line" == *"${want[$i]}"* ]] && i=$((i + 1))
done < <(grep "Forms probe:\|UNSEEN\|NEW FLOOR" "$1")
[[ $i -eq ${#want[@]} ]] || { echo "not drawn: ${want[$i]}"; exit 1; }
