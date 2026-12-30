#!/usr/bin/env bash
# The colours the interface really got, from -samtestprobe=uitheme's line in a kept sam_log.txt.
line=$(grep "Interface probe:" "$1" | tail -1)
[ -n "$line" ] || { echo "no probe line in $1"; exit 1; }
python - "$line" <<'P'
import re, sys
box, sel, other = re.search(r"slot box (\w+), selected slot (\w+), another picture (\w+)", sys.argv[1]).groups()
rgb = lambda h: [int(h[i:i+2], 16) for i in (0, 2, 4)]
r, g, b = rgb(box)
ok = [("the slot box is pink", r > b > g and abs(g - r * 0x33 / 255) <= 3 and abs(b - r * 0xCC / 255) <= 3, box)]
r, g, b = rgb(sel)
ok.append(("the selected slot is the swapped square, in the folder's green", g > 200 and r == 0 and b == 0, sel))
r, g, b = rgb(other)
ok.append(("a picture outside the folder is untouched", not (r > b > g and g < r * 0.3) and not (r == 0 and b == 0 and g > 0), other))
for name, good, saw in ok: print("PASS " if good else "FAIL ", name, saw)
sys.exit(0 if all(g for _, g, _ in ok) else 1)
P
