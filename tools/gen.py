"""Tables, sprites, font and first screen of TRENCH RUN. Everything is computed here; no art files."""
import numpy as np
from PIL import Image, ImageDraw
import boom, fighter
FLY_Y = 37                        # added to the heights in flight()
VROW, VH, VCOLS = 0, 144, 32      # view: first cell row, pixel height, cells across
F, ZU = 100, 5                             # focal length px; world units per z step
# lettering: hairlines above, heavy strokes below, 7 x 7
ART = {l[0]: l[2:].split('/') for l in '''A .#####./.#...#./.#...#./#######/##...##/##...##/##...##
B ######./.#...#./.#...#./#######/##...##/##...##/#######
C #######/#.....#/#....../##...../##...../##....#/#######
D ######./.#....#/.#....#/.##..##/.##..##/.##..##/######.
E #######/#....../#....../#####../##...../##...../#######
F #######/#....../#....../#####../##...../##...../##.....
G #######/#.....#/#....../##.####/##...##/##...##/#######
H #.....#/#.....#/#.....#/#######/##...##/##...##/##...##
I .#####./...#.../...#.../..##.../..##.../..##.../.#####.
J ....###/.....#./.....#./....##./....##./##..##./######.
K #....#./#...#../#..#.../#####../##..##./##...##/##...##
L #....../#....../#....../##...../##...../##...../#######
M #######/#..#..#/#..#..#/##.#.##/##.#.##/##...##/##...##
N ##....#/#.#...#/#..#..#/##..#.#/##...##/##...##/##...##
O #######/#.....#/#.....#/##...##/##...##/##...##/#######
P #######/#.....#/#.....#/#######/##...../##...../##.....
Q #######/#.....#/#.....#/##...##/##.#.##/##..###/#######
R ######./#....#./#....#./######./##.##../##..##./##...##
S #######/#.....#/#....../#######/.....##/#....##/#######
T #######/...#.../...#.../..##.../..##.../..##.../..##...
U #.....#/#.....#/#.....#/##...##/##...##/##...##/#######
V #.....#/#.....#/#.....#/##...##/##...##/.##.##./..###..
W #.....#/#..#..#/#..#..#/##.#.##/##.#.##/##.#.##/#######
X #.....#/.#...#./..#.#../..###../.##.##./##...##/##...##
Y #.....#/#.....#/#.....#/#######/..##.../..##.../..##...
Z #######/.....#./....#../..###../.##..../##...../#######
0 ..####./.##..##/.##..##/.##..##/.##..##/.##..##/..####.
1 ...##../..###../...##../...##../...##../...##../.######
2 ..####./.##..##/.....##/....##./...##../..##.../.######
3 .#####./.....##/.....##/...###./.....##/.....##/.#####.
4 ....##./...###./..####./.##.##./.######/....##./....##.
5 .######/.##..../.##..../.#####./.....##/.....##/.#####.
6 ..####./.##..../.##..../.#####./.##..##/.##..##/..####.
7 .######/.....##/....##./...##../..##.../..##.../..##...
8 ..####./.##..##/.##..##/..####./.##..##/.##..##/..####.
9 ..####./.##..##/.##..##/..#####/.....##/.....##/..####.
/ ......#/.....#./....#../...#.../..#..../.#...../#......'''.split('\n')}


def glyph(c):
    g = np.zeros((8, 8), bool)
    if c in ART: g[1:, :7] = [[p == '#' for p in r] for r in ART[c]]
    return g


def font(first=32): return b''.join(np.packbits(glyph(chr(c)), 1).tobytes() for c in range(first, 91))


# ---------------------------------------------------------------- sprites: draw 'M' (opaque) and 'I' (ink) at 8x, average down
class Art:
    S = 8
    def __init__(s, w, h):
        s.w, s.h = w, h; s.m = Image.new('L', (w * 8, h * 8)); s.i = Image.new('L', (w * 8, h * 8)); s.dm, s.di = ImageDraw.Draw(s.m), ImageDraw.Draw(s.i)
    def p(s, pts, ink=1, out=1.):
        q = [(x * 8, y * 8) for x, y in pts]; s.dm.polygon(q, 255); s.dm.line(q + q[:2], 255, int(out * 16)); s.di.line(q + q[:2], 0, int(out * 16)); s.di.polygon(q, 255 if ink else 0)
    def o(s, x, y, r, ink=1, out=1.):
        for d, rr, c in ((s.dm, r + out, 255), (s.di, r + out, 0), (s.di, r, 255 if ink else 0)): d.ellipse([(x - rr) * 8, (y - rr) * 8, (x + rr) * 8, (y + rr) * 8], c)
    def get(s, w=None, h=None):
        w, h = w or s.w, h or s.h; f = lambda im, t: np.array(im.resize((w, h), Image.BOX)) > t
        return f(s.m, 90), f(s.i, 118)


def pack(m, i, sh):
    """db bytes per row, rows, then (and mask, pixels) pairs; shifted right by sh pixels"""
    h, w = m.shape; W = (w + 7) // 8 * 8 + 8; M = np.zeros((h, W), bool); I = M.copy(); sh += (W - 8 - w) // 2; M[:, sh:sh + w] = m; I[:, sh:sh + w] = i & m
    a, b = ~np.packbits(M, 1), np.packbits(I, 1); return bytes((W // 8, h)) + np.stack([a, b], 2).tobytes()


def runs(m, i, sh):
    """like pack, but every row says which part of it is used: db skip, 6*(8-bytes), then the pairs. For the ship, which is never clipped"""
    p = pack(m, i, sh); w, h = p[:2]; o = bytes((w, h))
    for r in range(h):
        q = p[2 + r * w * 2:2 + (r + 1) * w * 2]; u = [k for k in range(w) if q[k * 2] != 255]; a, b = (u[0], u[-1] + 1) if u else (0, 1); o += bytes((a, (8 + a - b) * 6)) + q[a * 2:b * 2]
    return o


def ship(roll):
    """A cross-wing interceptor from behind, with a dark spine and four separated hot drives."""
    a = Art(56, 26)
    t = np.radians(roll * 10)
    # Keep the span as it banks. Foreshorten the open wings to clear the frame.
    def project(x, y):
        return (28 + x * np.cos(t) - y * np.sin(t),
                13 + x * np.sin(t) + y * (1 - .34 * abs(roll)))

    for part in fighter.PARTS:
        ink = part.albedo > .5
        if len(part.profile) == 3:
            x, y, radius = part.profile
            a.o(*project(x, y), radius * (1 - .19 * abs(roll)), ink, part.outline)
        else:
            a.p([project(x, y) for x, y in part.profile], ink, part.outline)
    return a.get()


def pod(kind):
    """Armored twin-barrel flak turret: wall mounts face in, floor mount faces up."""
    a = Art(40, 34)
    if kind == 2:
        # Low, bolted plinth and a squat rotating housing, with two upward guns.
        a.p([(6, 33), (9, 27), (14, 24), (26, 24), (31, 27), (34, 33)], 1, .9)
        a.p([(11, 25), (13, 17), (20, 14), (27, 17), (29, 25), (24, 28), (16, 28)], 1, .8)
        a.p([(14, 18), (16, 14), (19, 16), (18, 24), (14, 24)], 0, .35)
        a.p([(26, 18), (24, 14), (21, 16), (22, 24), (26, 24)], 0, .35)
        a.p([(15, 16), (17, 3), (20, 3), (20, 18)], 1, .7)
        a.p([(21, 18), (20, 3), (23, 3), (25, 16)], 1, .7)
        a.p([(10, 30), (15, 29), (25, 29), (30, 30), (29, 33), (11, 33)], 0, .4)
    else:
        # Side mount: the rear wedge anchors to the wall; barrels point into the playfield.
        a.p([(0, 4), (8, 7), (12, 12), (12, 23), (8, 28), (0, 31)], 1, .9)
        a.p([(10, 10), (18, 5), (29, 7), (36, 13), (36, 21), (29, 27), (18, 29), (10, 24)], 1, .8)
        a.p([(13, 11), (20, 8), (23, 12), (18, 16), (12, 16)], 0, .35)
        a.p([(13, 23), (20, 26), (23, 22), (18, 18), (12, 18)], 0, .35)
        a.p([(22, 11), (39, 9), (39, 13), (23, 16)], 1, .75)
        a.p([(22, 17), (39, 15), (39, 19), (23, 20)], 1, .75)
        a.p([(28, 12), (34, 11), (34, 14), (28, 15)], 0, .3)
        a.p([(28, 17), (34, 16), (34, 19), (28, 19)], 0, .3)
        if kind == 1:
            a.m, a.i = (q.transpose(Image.FLIP_LEFT_RIGHT) for q in (a.m, a.i))
    return a


POD = [(40, 34), (32, 27), (24, 20), (16, 14), (10, 9), (6, 5)]


BURST = [(24, 18), (16, 12), (12, 9), (8, 8)]                # a blast is about as large as its pod
ORB = [16, 11, 7, 4]


def orb():
    """Incoming plasma dart with a heavy silhouette, hot core, and short exhaust tail."""
    a = Art(16, 16)
    a.p([(1, 8), (5, 6), (11, 2), (15, 1), (14, 5), (10, 11), (8, 15), (7, 10)], 1, .8)
    a.p([(3, 8), (8, 6), (12, 3), (10, 8), (7, 12), (7, 9)], 1, .25)
    a.p([(5, 8), (9, 6), (11, 5), (9, 8), (7, 10)], 0, .15)
    return a


def flight(n):
    """the ship in picture n of the way in: roll 0..2 + height on the screen * 4"""
    import canyon
    k = n - canyon.CRUISE; q = k / canyon.DIVE
    if k < 0: return 1 + 4 * (47 + round(2 * np.sin(n * np.pi / 4)))
    return (2 if .05 <= q < .46 else 0 if .58 <= q < .84 else 1) + 4 * (47 + round(5 * np.sin(np.pi * q)))


def sight():
    """Open brackets with a single aiming pip, ink only, no opaque backing."""
    m = np.zeros((9, 9), bool)
    m[2:7, [1, 7]] = True
    m[[2, 6], 2] = m[[2, 6], 6] = m[4, 4] = True
    return m, m


def sight_code():
    """Compile the four shifts directly to ink operations, as in bx3d tiles."""
    ink = sight()[1][2:7, 1:8]
    code = ['T_SIGHT: dw aim0,aim1,aim2,aim3']
    for k in range(4):
        code.append(f'aim{k}:')
        for y, row in enumerate(np.packbits(np.pad(ink, ((0, 0), (2*k, 9-2*k))), axis=1)):
            for x, mask in enumerate(row):
                if not mask:
                    continue
                if x:
                    code.append('        inc l')
                code.extend(('        ld a,(hl)', f'        or {mask}', '        ld (hl),a'))
                if x:
                    code.append('        dec l')
            code.append('        call aim_next' if y < 4 else '        ret')
    return '\n'.join(code) + '\n'


def vent():
    """Armoured collar of the reactor exhaust, seen obliquely from above."""
    a = Art(32, 20)
    a.p([(1, 13), (6, 3), (26, 3), (31, 13), (29, 19), (3, 19)], 1, .9)
    a.p([(3, 13), (7, 5), (25, 5), (29, 13), (25, 16), (7, 16)], 0, .4)
    for r, ink in ((10, 1), (7, 0)):
        a.p([(16 + r * np.cos(t), 10 + r * .61 * np.sin(t))
             for t in np.arange(12) * np.pi / 6], ink, .15)
    return a


def level_code():
    """Compile the most frequent roll into straight-line Z80, like city tiles.
    Zigzag on the screen to keep the horizontal steps short between rows."""
    m, ink = ship(0)
    out = []
    registers = {0:'b', 255:'c', 170:'d', 85:'e'}
    for shift in range(4):
        out.append(f'level{shift}:')
        data = pack(m, ink, shift * 2)
        rows = np.frombuffer(data[2:], np.uint8).reshape(26, 8, 2)
        col = 0
        for y, row in enumerate(rows):
            if y:
                out.append('        call aim_next')
            cols = np.flatnonzero(row[:, 0] != 255)
            if len(cols) and abs(cols[-1]-col) < abs(cols[0]-col):
                cols = cols[::-1]
            for x in cols:
                out.extend(['        inc l' if x > col else '        dec l'] * abs(x-col))
                col = x
                mask, bits = map(int, row[x])
                if not mask:
                    out.append(f'        ld (hl),{registers.get(bits, bits)}')
                else:
                    out.append('        ld a,(hl)')
                    if mask | bits != 255:
                        out.append(f'        and {registers.get(mask, mask)}')
                    if bits:
                        out.append(f'        or {registers.get(bits, bits)}')
                    out.append('        ld (hl),a')
        out.append('        ret')
    return '\n'.join(out) + '\n'


def sprites():
    """-> {name: bytes}; four versions, 2 px apart, of everything"""
    o = {}; col = []
    for k in range(3):
        m, i = ship(k - 1)
        for s in range(4):
            if k != 1:
                o[f'SHIP{k}_{s}'] = runs(m, i, s * 2)
            for y in range(4):                       # which cells turn white: one byte per row
                M = np.zeros((40, 64), bool)
                M[y * 2:y * 2 + 26, s * 2:s * 2 + 56] = m & i
                c = M.reshape(5, 8, 8, 8).sum((1, 3))
                col.extend(np.packbits(c > 9, axis=1)[:, 0])
    for t in range(3):
        for k, (w, h) in enumerate(POD): m, i = pod(t).get(w, h); o.update({f'POD{t}_{k}_{s}': pack(m, i, s * 2) for s in (0, 2)})
    for b in range(boom.SMALL):
        for k, (w, h) in enumerate(BURST): o[f'BURST{b}_{k}_0'] = pack(*boom.small(b, w, h), 0)
    for k, w in enumerate(ORB): m, i = orb().get(w, w); o.update({f'ORB{k}_{s}': pack(m, i, s * 2) for s in (0, 2)})
    # A centred vent always projects onto a cell boundary.
    for k, (w, h) in enumerate(((32, 18), (24, 15), (16, 10), (10, 7), (6, 5))):
        o[f'VENT{k}'] = pack(*vent().get(w, h), (w + 7) // 8 % 2 * 4)
    o['SHIPCOL'] = bytes(col); return o


def tables():
    """page-aligned tables -> [(name, bytes)]"""
    n = np.arange(512); q = n * n // 4; x = np.arange(256); z = np.maximum(x, 1); y = np.arange(256) + VROW * 8
    scale = np.where(x < 64, F / ZU / z * 64, F / ZU / z * 512).round().clip(0, 255)
    size = [next((i for i, (w, _) in enumerate(POD) if w <= 34 * F / ZU / max(k, 1) * 1.05), 5) for k in range(256)]
    osz = [next((i for i, w in enumerate(ORB) if w <= 14 * F / ZU / max(k, 1) * 1.1), 3) for k in range(256)]
    r = [min(65535, 65536 // max(1, k)) for k in range(100)]; open('gen/recip.bin', 'wb').write(bytes(v & 255 for v in r) + bytes(v >> 8 for v in r))
    return [('SQ', q & 255), ('SQH', q >> 8), ('SCALE', scale), ('SCRHI', y >> 3 & 0x18 | y & 7 | 0x40), ('SCRLO', y << 2 & 0xE0), ('SIZES', np.array(size) * 8 + osz)]


def screen():
    import panel
    return panel.screen()
