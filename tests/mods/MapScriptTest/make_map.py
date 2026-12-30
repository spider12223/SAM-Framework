"""Writes maps/samscripts.lmp: one 14x14 room with Text Sources that call @sam=. Run it again after changing SCRIPTS."""
import os, struct
SCRIPTS = [  # tile x, tile y, text
    (3, 3, "@script @triggerif=always @sam=mapscript:hello,3,goblin,a:b"),
    (4, 3, "@script @triggerif=always @sam=mapscript:plain"),
    (6, 6, "@script @attachto=items @attachrange=5-7,5-7 @triggerif=always @attached.sam=mapscript:item @sam=mapscript:after"),
    (9, 3, "@script @sam=mapscript:power"),   # nothing powers it: must stay silent
    (10, 3, "@sam=mapscript:notascript"),     # no @script: an ordinary message
]
W = H = 14
i32 = lambda *v: struct.pack("<%di" % len(v), *v)
def text(s):
    b = s.encode().ljust(55 * 4, b"\0")
    assert len(b) == 220, s
    v = list(struct.unpack("<55i", b))
    return i32(*(v[:24] + [0] + v[24:]))      # skills 4..59, and 28 is the wiring
ents = [i32(1, 0, 2 * 16, 2 * 16)]            # where the player starts
ents += [i32(132, 0xFFFFFF, 0, 1, 0) + text(s) + i32(x * 16, y * 16) for x, y, s in SCRIPTS]
ents += [i32(8, 7, 5, 0, 1, 1, 0, x * 16, 6 * 16) for x in (5, 7)]   # two bronze swords for @attachto=items
tiles = []
for x in range(W):                            # tiles[layer + y * 3 + x * 3 * height]
    for y in range(H):
        wall = x in (0, W - 1) or y in (0, H - 1)
        tiles += [(33, 33, 33) if wall else (33, 0, 33)]
flat = [t for cell in tiles for t in cell]
out = b"BARONY LMPV3.2" + b"Sam Scripts".ljust(32, b"\0") + b"SAMBOSA".ljust(32, b"\0")
out += i32(W, H, 0) + i32(*[0] * 16) + i32(*flat) + i32(len(ents)) + b"".join(ents)
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "maps", "samscripts.lmp")
open(p, "wb").write(out)
print(p, len(out))
