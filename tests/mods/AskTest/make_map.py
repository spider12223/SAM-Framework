"""Writes the map of AskTest and AskOnlineTest: one 16x16 room with a trap of each kind, gold and a fountain. Nothing is wired: the test gives the power."""
import os, struct
i32 = lambda *v: struct.pack("<%di" % len(v), *v)
W = H = 16
at = lambda x, y: i32(x * 16, y * 16)
ents = [i32(1, 0) + at(x, y) for x, y in ((7, 7), (1, 14), (1, 1), (14, 1))]   # where the four players start
ents += [i32(s) + at(x, y) for s, x, y in (
    (64, 3, 3), (32, 12, 3), (65, 3, 12), (14, 7, 9), (9, 7, 5), (9, 5, 7))]   # spears, arrows, magic, fountain, two piles of gold
ents += [i32(102, 0, 0, 0) + at(12, 12)]                         # one boulder, no delay
tiles = []
for x in range(W):                                               # tiles[layer + y * 3 + x * 3 * height]
    for y in range(H):
        wall = x in (0, W - 1) or y in (0, H - 1) or (x, y) in ((12, 3), (3, 12))   # arrows and magic come out of a wall
        tiles += [33, 33 if wall else 0, 33]
out = b"BARONY LMPV3.2" + b"Sam Ask".ljust(32, b"\0") + b"SAMBOSA".ljust(32, b"\0")
out += i32(W, H, 0) + i32(*[0] * 16) + i32(*tiles) + i32(len(ents)) + b"".join(ents)
folder = os.path.dirname(os.path.abspath(__file__))
for mod, name in (("AskTest", "samask"), ("AskOnlineTest", "samaskonline")):
    os.makedirs(os.path.join(folder, "..", mod, "maps"), exist_ok=True)
    open(os.path.join(folder, "..", mod, "maps", name + ".lmp"), "wb").write(out)
