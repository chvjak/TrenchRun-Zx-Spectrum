"""Tables, sprites, font, score and first screen of GLASSCUT. Everything is computed here; no art files."""
import numpy as np
from PIL import Image, ImageDraw
FLY_Y = 21                        # added to the heights in flight()
VROW, VH, VCOLS = 2, 152, 20      # view: first cell row, pixel height, cells across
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
0 #######/#.....#/#..#..#/##.#.##/##...##/##...##/#######
1 .###.../...#.../...#.../..##.../..##.../..##.../.#####.
2 #######/#.....#/......#/#######/##...../##...../#######
3 #######/......#/......#/.######/.....##/.....##/#######
4 #....#./#....#./#....#./#######/....##./....##./....##.
5 #######/#....../#....../#######/.....##/#....##/#######
6 #######/#....../#....../#######/##...##/##...##/#######
7 #######/#.....#/......#/....##./...##../...##../...##..
8 #######/#.....#/#.....#/#######/##...##/##...##/#######
9 #######/#.....#/#.....#/#######/.....##/.....##/#######
/ ......#/.....#./....#../...#.../..#..../.#...../#......'''.split('\n')}


def glyph(c):
    g = np.zeros((8, 8), bool)
    if c in ART: g[1:, :7] = [[p == '#' for p in r] for r in ART[c]]
    return g


def font(): return b''.join(np.packbits(glyph(chr(c)), 1).tobytes() for c in range(32, 91))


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
    """like pack, but every row says which part of it is used: db skip, bytes, then the pairs. For the ship, which is never clipped"""
    p = pack(m, i, sh); w, h = p[:2]; o = bytes((w, h))
    for r in range(h):
        q = p[2 + r * w * 2:2 + (r + 1) * w * 2]; u = [k for k in range(w) if q[k * 2] != 255]; a, b = (u[0], u[-1] + 1) if u else (0, 1); o += bytes((a, b - a)) + q[a * 2:b * 2]
    return o


def ship(roll):
    """A space plane from behind: slim six-sided hull with one round main drive, a small engine on each side, a tail fin, and four slim
    wings in a cross, the upper pair longer and cranked; a gun at every tip"""
    a = Art(48, 26); t = np.radians(roll * 11); k = 1 - .14 * abs(roll)          # banked it is drawn a little smaller, to fit
    R = lambda P: [(24 + k * ((x - 24) * np.cos(t) - (y - 13) * np.sin(t)), 13 + k * ((x - 24) * np.sin(t) + (y - 13) * np.cos(t))) for x, y in P]
    mir = lambda P: [(48 - x, y) for x, y in P]
    up, low = [(21, 10), (12, 6.6), (4, 1.6), (3, 3.6), (11, 9.2), (20, 13)], [(20, 14), (12, 18.2), (6, 23), (7.4, 24.6), (13, 20.6), (21, 17)]
    for f in (list, mir):
        a.p(R(f(up)), 1, .8); a.p(R(f(low)), 1, .8)
        a.p(R(f([(2, 0.6), (5, .6), (5, 5.4), (2, 5.4)])), 1, .7); a.p(R(f([(5, 20.6), (8, 20.6), (8, 25.4), (5, 25.4)])), 1, .7)
        q = R(f([(16.4, 13.2)]))[0]; a.o(*q, 3.1, 1, .8); a.o(*q, 1.4, 0, .1)
    a.p(R([(23, 2), (25, 2), (26, 8), (22, 8)]), 1, .7); a.p(R([(21, 7), (27, 7), (30, 13), (27, 19.5), (21, 19.5), (18, 13)]))
    q = R([(24, 13.4)])[0]; a.o(*q, 3.9, 0, .2); a.o(*q, 2.5, 1, .1); a.o(*q, 1., 0, .1)
    return a.get()


def pod(kind):
    """Guard pod: a faceted bud with one eye on a stalk. 0 = left wall, 1 = right wall, 2 = floor"""
    a = Art(40, 34)
    if kind == 2: a.p([(9, 33), (14, 24), (26, 24), (31, 33)])
    else: a.p([(0, 5), (12, 12), (12, 23), (0, 30)])
    a.p([(20, 1), (32, 6), (37, 16), (31, 26), (20, 30), (9, 26), (4, 16), (9, 6)]); a.p([(20, 2), (20, 8), (10, 7)], 0, .2); a.p([(31, 25), (26, 21), (35, 17)], 0, .2); a.p([(9, 25), (14, 21), (5, 17)], 0, .2)
    a.o(20, 16, 7, 0, .2); a.o(20, 16, 4.4); a.o(20, 16, 1.7, 0, .1)
    if kind == 1:
        a.m, a.i = (q.transpose(Image.FLIP_LEFT_RIGHT) for q in (a.m, a.i))
    return a


POD = [(40, 34), (32, 27), (24, 20), (16, 14), (10, 9), (6, 5)]


def burst(k):
    a = Art(40, 34); rng = np.random.default_rng(k + 3); n = 11; r = (9, 16, 16)[k]
    pt = [(20 + np.cos(q) * rr * 1.15, 17 + np.sin(q) * rr) for j in range(n * 2) for q, rr in [(j * np.pi / n + rng.random() * .2, r * (1 if j % 2 else .5 + .2 * rng.random()))]]
    if k < 2: a.p(pt)
    if k == 1: a.o(20, 17, 6, 0, .3); a.o(20, 17, 3)
    if k == 2:
        for x, y in pt[1::2]: a.p([(x - 2, y - 2), (x + 3, y), (x - 1, y + 3)])
    return a


ORB = [16, 11, 7, 4]


def orb():
    a = Art(16, 16); a.o(8, 8, 6.6); a.o(8, 8, 4.3, 0, .1); a.o(8, 8, 2.6, 1, .1); return a


def flight(n):
    """the ship in picture n of the way in: roll 0..2 + height on the screen * 4"""
    import canyon
    k = n - canyon.CRUISE; q = k / canyon.DIVE
    if k < 0: return 1 + 4 * (47 + round(2 * np.sin(n * np.pi / 4)))
    return (2 if .05 <= q < .46 else 0 if .58 <= q < .84 else 1) + 4 * (47 + round(5 * np.sin(np.pi * q)))


def sight():
    m = np.zeros((9, 9), bool); m[4, [0, 1, 2, 6, 7, 8]] = 1; m[[0, 1, 2, 6, 7, 8], 4] = 1; o = m.copy()
    for d in (1, -1): o |= np.roll(m, d, 0) | np.roll(m, d, 1)
    return o, m


def sprites():
    """-> {name: bytes}; four versions, 2 px apart, of everything"""
    o = {}; col = []
    for k in range(3):
        m, i = ship(k - 1)
        for s in range(4):
            o[f'SHIP{k}_{s}'] = runs(m, i, s * 2)
            for y in range(4):                       # which cells turn white: one byte per row
                M = np.zeros((40, 56), bool); M[y * 2:y * 2 + 26, s * 2:s * 2 + 48] = m & i; c = M.reshape(5, 8, 7, 8).sum((1, 3)); col += [int(''.join('01'[v] for v in q), 2) << 1 for q in (c > 13).astype(int)]
    for t in range(3):
        for k, (w, h) in enumerate(POD): m, i = pod(t).get(w, h); o.update({f'POD{t}_{k}_{s}': pack(m, i, s * 2) for s in (0, 2)})
    for b in range(3):
        for k, (w, h) in enumerate(POD[1:4]): m, i = burst(b).get(w, h); o.update({f'BURST{b}_{k}_{s}': pack(m, i, s * 2) for s in (0,)})
    for k, w in enumerate(ORB): m, i = orb().get(w, w); o.update({f'ORB{k}_{s}': pack(m, i, s * 2) for s in range(4)})
    m, i = sight(); o.update({f'SIGHT{s}': pack(m, i, s * 2) for s in range(4)})
    o['SHIPCOL'] = bytes(col); return o


def tables():
    """page-aligned tables -> [(name, bytes)]"""
    n = np.arange(512); q = n * n // 4; x = np.arange(256); z = np.maximum(x, 1); y = np.arange(256) + VROW * 8
    scale = np.where(x < 64, F / ZU / z * 64, F / ZU / z * 512).round().clip(0, 255)
    size = [next((i for i, (w, _) in enumerate(POD) if w <= 34 * F / ZU / max(k, 1) * 1.05), 5) for k in range(256)]
    osz = [next((i for i, w in enumerate(ORB) if w <= 14 * F / ZU / max(k, 1) * 1.1), 3) for k in range(256)]
    r = [min(65535, 65536 // max(1, k)) for k in range(100)]; open('gen/recip.bin', 'wb').write(bytes(v & 255 for v in r) + bytes(v >> 8 for v in r))
    return [('SQ', q & 255), ('SQH', q >> 8), ('SCALE', scale), ('SCRHI', y >> 3 & 0x18 | y & 7 | 0x40), ('SCRLO', y << 2 & 0xE0), ('SIZES', np.array(size) * 8 + osz)]


# ---------------------------------------------------------------- score: an own tune in D minor, 16 rows a pattern
N = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}
P = {'b1': 'D1 . . D2 D1 . A1 . D1 . . D2 C2 . A1 .', 'b2': 'A#1 . . A#2 A#1 . F1 . A#1 . . A#2 A1 . F1 .', 'b3': 'G1 . . G2 G1 . D1 . G1 . . G2 A#1 . D2 .', 'b4': 'A1 . . A2 A1 . E1 . A1 . C#2 . E2 . C#2 .',
     'a1': 'D4 . A4 . F4 . D4 E4 F4 . E4 . C4 . A3 .', 'a2': 'D4 . F4 . A#4 . A4 F4 D4 . F4 . C5 . A4 .', 'a3': 'A#4 . G4 . D4 . G4 A4 A#4 . D5 . C5 . A#4 .', 'a4': 'A4 . . E4 . . C#4 . E4 . G4 . A4 . . .',
     'c1': 'F5 . . . E5 . D5 . . . A4 . . . C5 .', 'c2': 'D5 . . . . . F5 . E5 . D5 . . . C5 .', '-': ' '.join('.' * 16)}
D = {'d0': 'k...h...k.k.h...', 'd1': 'k.h.s.h.k.hks.h.', 'd2': 'k.h.s.hkk.s.s.ss'}
ORDER = ['b1 - d0', 'b2 - d0', 'b3 - d0', 'b4 - d2', 'b1 a1 d1', 'b2 a2 d1', 'b3 a3 d1', 'b4 a4 d2', 'b1 c1 d1', 'b2 c2 d1', 'b3 a3 d1', 'b4 a4 d2']


def music(P=P, D=D, ORDER=ORDER):
    names = list(P) + list(D); note = lambda s: 0 if s == '.' else int(s[-1]) * 12 + N[s[:-1]] - 11; J = lambda v: ','.join(map(str, v))
    o = ['M_PERIODS: dw ' + J(min(4095, round(1773400 / 16 / (440 * 2 ** ((k - 46) / 12)))) for k in range(1, 61)), 'M_PATTERNS:']
    o += ['        db ' + J(note(x) for x in v.split()) for v in P.values()] + ['        db ' + J('.ksh'.index(x) for x in v) for v in D.values()] + ['M_ORDER:'] + ['        db ' + J(names.index(x) for x in l.split()) for l in ORDER]
    return '\n'.join(o) + '\n        db 255\n'


def screen():
    """frame and dashboard, both screens start with it"""
    b = np.zeros((192, 256), bool); a = np.full((24, 32), 0x07, np.uint8); yy, xx = np.mgrid[0:192, 0:256]; e = VROW * 8 + VH; b[e] = 1
    def text(r, c, s, at):
        a[r, c:c + len(s)] = at
        for k, ch in enumerate(s): b[r * 8 + 1:r * 8 + 8, (c + k) * 8:(c + k) * 8 + 8] = glyph(ch)[1:]
    b[e, 160:] = 0; b[VROW * 8 - 1, :160] = 1
    text(21, 20, 'SCORE', 0x05); text(21, 27, 'HULL', 0x05); a[22, 20:24] = 0x47; a[23, 20:24] = 0x45      # numbers in two tones
    b[128, 160:] = 1; a[:21, 20:] = 0x04                                                                    # radar, cells 20..31: map above, cross-section below
    raw = np.packbits(b, 1); s = np.zeros(6144, np.uint8)
    for y in range(192): o = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2; s[o:o + 32] = raw[y]
    return s.tobytes() + a.astype(np.uint8).tobytes()
