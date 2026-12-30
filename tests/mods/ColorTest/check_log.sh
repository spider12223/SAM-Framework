#!/usr/bin/env bash
# check_color.sh <the ColorTest log>: what sam_set_entity_color reaches, as the game itself saw it (--probe colors)
grep -o "Colour probe:.*" "$1"
grep -q "Colour probe: limb yes, bolt no, dropped item no, blood no, summoned creature no; sprites: flame yes, ember yes, bolt no; a prop's part yes; an ember with no colour set names nothing\." "$1"
