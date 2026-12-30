"""Draws tiles/*.png and builds maps/arena_canyon.lmp and maps/arena_temple.lmp. Needs Pillow. You do not need this to
play: it is here so you can change the arenas. A map made in Barony's own editor works just as well.

The maps are built from the GAME's tiles (GrayBrick, Dirt, Wood, water1, and sand as the sky). "paint_maps" in mod.json says what each of
them becomes, so both arenas could even share one map."""
import math, os, random, struct
from PIL import Image
os.chdir(os.path.dirname(os.path.abspath(__file__)))
os.makedirs("maps", exist_ok=True); os.makedirs("tiles", exist_ok=True)
S = 32
rgb = lambda h: tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
def picture(name, shade, ramp):
    ramp = [rgb(c) for c in ramp.split()]; im = Image.new("RGB", (S, S))
    for x in range(S):
        for y in range(S): im.putpixel((x, y), ramp[max(0, min(len(ramp) - 1, round(shade(x, y))))])
    im.save("tiles/%s.png" % name)
def noise(seed, cell):      # blocky noise that wraps, so the tiles have no seams
    r = random.Random(seed); n = S // cell; v = [[r.random() for _ in range(n)] for _ in range(n)]
    return lambda x, y: v[x // cell % n][y // cell % n]
a, b, c = noise(1, 2), noise(2, 4), noise(3, 1)

# Canyon: layers of red stone, cracked sand, a wide blue sky.
layer = [2, 3, 3, 4, 1, 3, 2, 4, 4, 3, 1, 2, 3, 4, 2, 1]
picture("canyon_wall", lambda x, y: layer[(y // 2 + (b(x, 0) > .6)) % 16] + (a(x, y) - .5) * 1.6, "3c1712 5e2418 7e3420 a04a2a bc663a d68a52")
picture("canyon_floor", lambda x, y: 0 if (x * 3 + y * 5 + int(b(x, y) * 4)) % 37 == 0 else 2 + a(x, y) * 2 + (c(x, y) > .9), "8a5a34 a87444 bd8a54 cd9c62 dab074 e8c78e")
picture("canyon_path", lambda x, y: 0 if x % 16 == 0 or (y + 8 * (x // 16)) % 16 == 0 else 2 + a(x, y) * 1.8 + (y % 16 == 1), "5e3424 844c30 9c6040 b2744e c68a60")
picture("canyon_sky", lambda x, y: 1 + 1.7 * math.sin(2 * math.pi * (y / 16 + .2 * math.sin(2 * math.pi * x / S))) * math.sin(2 * math.pi * (x + y) / S) + (a(x, y) > .85), "3c78a8 4c88b6 5e9ac4 78aed0 a4cbe0")
# Temple: mossy green blocks with a gold band, worn tiles, a green evening, a still pool.
def temple(x, y):
    if 6 <= y <= 12: return 6 if y in (6, 12) or abs(x % 16 - 8) + abs(y - 9) == 3 else 0
    return 0 if y % 8 == 0 or (x + 8 * (y // 8 % 2)) % 16 == 0 else 5 if b(x, y) > .82 else 1 + a(x, y) * 2.4
picture("temple_wall", temple, "0e2420 173a32 215044 2c6654 387c60 5a9c44 d8b040")
picture("temple_floor", lambda x, y: 0 if x % 16 == 0 or y % 16 == 0 else 4 if b(x, y) > .85 else 1 + a(x, y) * 2, "1c3c34 2c5448 38665a 457a68 68984c")
picture("temple_path", lambda x, y: 0 if x % 16 == 0 or y % 16 == 0 else 5 if max(abs(x % 16 - 8), abs(y % 16 - 8)) == 5 else 2 + a(x, y) * 1.8, "1c3c34 2c5448 38665a 457a68 548c76 d8b040")
picture("temple_sky", lambda x, y: 1 + 1.6 * math.sin(2 * math.pi * (y / 16 + .2 * math.sin(2 * math.pi * x / S))) * math.sin(2 * math.pi * (x - y) / S) + (a(x, y) > .85), "1e4a44 285a52 346c60 46806c 609a80")
for f in range(4): picture("temple_pool_%s" % "abcd"[f], lambda x, y: 1 + 1.3 * math.sin(2 * math.pi * (x + 2 * y + 8 * f) / S) + (a((x + 8 * f) % S, y) > .88) * 2, "0c4c58 126470 1a7e88 2ea0a0 7ad0c4")

i32 = lambda *v: struct.pack("<%di" % len(v), *v)
WALL, FLOOR, PATH, POOL, SKY = 12, 13, 9, 22, 5     # lines of the game's images/tiles.txt, counted from 0
N = 25; MID = N // 2
def arena(name, title, wall, floor, lamp):
    tiles, lamps = [], []
    for x in range(N):
        for y in range(N):
            edge = x in (0, N - 1) or y in (0, N - 1)
            tiles += [floor(x, y), WALL if edge or wall(x, y) else 0, 0]     # floor, wall, and nothing above: open sky
            if x % 6 == 3 and y % 6 == 3: lamps.append((x, y))
    entities = [i32(1, 0, MID * 16, MID * 16)]                               # where the party starts
    entities += [i32(119, 1, 160, 0, 0, 7, 0, 0, lamp, x * 16, y * 16) for x, y in lamps]
    out = b"BARONY LMPV3.2" + title.ljust(32, b"\0") + b"S.A.M Framework".ljust(32, b"\0")
    out += i32(N, N, SKY) + i32(*[0] * 16) + i32(*tiles) + i32(len(entities)) + b"".join(entities)
    open("maps/%s.lmp" % name, "wb").write(out)
away = lambda x, y: math.hypot(x - MID, y - MID)
rocks = [(5, 6, 1.9), (18, 5, 2.3), (6, 18, 2.4), (19, 18, 1.7), (12, 4, 1.1), (4, 12, 1.1)]
arena("arena_canyon", b"Red Canyon", lambda x, y: away(x, y) > 12.6 or any(math.hypot(x - a, y - b) < r for a, b, r in rocks),
      lambda x, y: PATH if 3.4 < away(x, y) < 4.6 or x == MID or y == MID else FLOOR, 0xFFFFFF)
arena("arena_temple", b"Jade Temple", lambda x, y: x % 5 == 2 and y % 5 == 2 and away(x, y) > 4,
      lambda x, y: POOL if 3 <= min(x, N - 1 - x) <= 4 and 9 <= y <= 15 else PATH if abs(x - MID) < 2 or abs(y - MID) < 2 else FLOOR, 0xFFFFFF)
