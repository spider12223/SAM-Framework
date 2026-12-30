"""Writes maps/tiletest.lmp, maps/tiletestodd.lmp and the pictures. Run it again after changing them."""
import os, struct
from PIL import Image
os.chdir(os.path.dirname(os.path.abspath(__file__)))
i32 = lambda *v: struct.pack("<%di" % len(v), *v)
W = H = 14; BRICK, DIRT, WOOD = 12, 13, 9      # lines of images/tiles.txt, from 0: GrayBrick, Dirt, Wood
tiles = []
for x in range(W):
    for y in range(H):
        wall = x in (0, W - 1) or y in (0, H - 1)
        floor = 25 if x in (3, 4) and y == 3 else WOOD if (x, y) == (6, 3) else DIRT   # 25 = water4: a frame, not the first
        tiles += [floor, BRICK if wall else 0, BRICK]
out = b"BARONY LMPV3.2" + b"Tile Test".ljust(32, b"\0") + b"SAMBOSA".ljust(32, b"\0")
out += i32(W, H, BRICK) + i32(DIRT, *[0] * 15) + i32(*tiles) + i32(1) + i32(1, 0, 7 * 16, 7 * 16)
for name in ("tiletest", "tiletestodd"): open("maps/%s.lmp" % name, "wb").write(out)
Image.new("RGB", (32, 32), (200, 40, 40)).save("tiles/wall.png")
Image.new("RGBA", (128, 64), (40, 200, 40, 255)).save("tiles/big_floor.png")   # another size: must be scaled, not left out
Image.new("P", (32, 32), 0).save("tiles/not_lava.png")                          # a palette picture: 8 bits a pixel
for n, c in enumerate(((40, 40, 200), (40, 80, 200), (40, 120, 200))): Image.new("RGB", (32, 32), c).save("tiles/pool_%s.png" % "abc"[n])
