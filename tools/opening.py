"""The opening film: a ship on its way to a round station with a canyon cut around it. Everything is ray-traced offline, 256 x 144 pixels
(32 x 18 cells), three shots: far away, close to the station, down to its surface (that one is the canyon of the game).
Then a codec after bx3d: each bank holds a run of pictures with their own library of 256 tiles; a picture is tile numbers, packed."""
import hashlib, multiprocessing, os
import numpy as np
import canyon
COLS, ROWS, SS = 32, 18, 2; W, H = COLS * 8, ROWS * 8
SHOTS = (64, 72, 40); TOTAL = sum(SHOTS)
CUT, DEEP = .036, .06                               # half width and depth of the canyon, radius of the station = 1
SUN = np.array([-.78, .42, -.46]); SUN = SUN / np.linalg.norm(SUN)
norm = lambda v: v / np.linalg.norm(v)
ease = lambda s, a=0., b=1.: (lambda q: q * q * q * (q * (6 * q - 15) + 10))(np.clip((s - a) / (b - a), 0, 1))
mix = lambda a, b, k: np.asarray(a, float) * (1 - k) + np.asarray(b, float) * k


def look(at, to, roll=0., up=(0, 1, 0)):
    """-> rows right, up, forward"""
    f = norm(np.subtract(to, at)); r = norm(np.cross(up, f)); u = np.cross(f, r); a = np.radians(roll); return np.stack([r * np.cos(a) - u * np.sin(a), u * np.cos(a) + r * np.sin(a), f])


def turn(yaw, pitch, roll):
    a, b, c = np.radians([yaw, pitch, roll]); Y = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]]); X = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]]); Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]]); return Y @ X @ Z


TILT = turn(0, 14, -24)                             # columns: the station's axes; the canyon lies in its plane y = 0


# ---------------------------------------------------------------- the station
def rnd(a, b, k): v = np.sin(a * 127.1 + b * 311.7 + k * 74.7) * 43758.5453; return v - np.floor(v)


def plates(p, foot):
    """points on the unit ball -> albedo, tilt of the plate (2), lamps; plates of several sizes, none smaller than the pixels"""
    lat, lon = np.arcsin(np.clip(p[:, 1], -1, 1)), np.arctan2(p[:, 2], p[:, 0]) / (2 * np.pi) + .5; alb = np.full(len(p), .74); tilt = np.zeros((len(p), 2)); lamp = np.zeros(len(p))
    for k, (n, amt) in enumerate(((9, .2), (26, .34), (74, .4), (210, .4))):
        v = (lat / np.pi + .5) * n; row = np.floor(v); m = np.maximum(3, np.round(2 * n * np.cos(((row + .5) / n - .5) * np.pi) * (.6 + .5 * rnd(row, 0, k)))); u = lon * m + rnd(row, 1, k); col = np.floor(u) % m
        size = np.pi / n; see = np.clip(size / foot / 2.5 - .6, 0, 1); h = rnd(row, col, k + 2); fu, fv = u - np.floor(u), v - row; gap = np.minimum(np.minimum(fu, 1 - fu) * 2 * np.pi * np.cos(lat) / m, np.minimum(fv, 1 - fv) * size)
        alb += see * amt * (h - .5); alb *= 1 - see * .6 * (gap < np.maximum(foot * .7, size * .04)); tilt += (see * .22)[:, None] * (np.stack([rnd(row, col, k + 8), rnd(row, col, k + 13)], 1) - .5) * (h > .35)[:, None]
        if k >= 1: near = np.hypot(fu - .5, fv - .5) < np.minimum(.25, 2.4 * foot / size); lamp += near * (rnd(row, col, k + 20) > (.93, .93, .95)[k - 1]) * np.clip(size / foot / 2, 0, 1) * np.clip(5 - size / foot / 8, 0, 1)
    return np.clip(alb, .08, 1.1), tilt, np.clip(lamp, 0, 1)


def ball(O, D, foot0):
    """rays from O -> hit, light, own glow"""
    Q = TILT; o = O @ Q; d = D @ Q; s = SUN @ Q; b = d @ o; cc = o @ o; disc = b * b - cc + 1; hit = disc > 0; t = np.where(hit, -b - np.sqrt(np.maximum(disc, 0)), 0); hit &= t > 0
    lum, glow = np.zeros(len(D)), np.zeros(len(D)); i = np.flatnonzero(hit); e, t = d[i], t[i]; p = o + e * t[:, None]; foot = t * foot0 / np.clip(-(p * e).sum(1), .12, 1)
    alb, tilt, lamp = plates(p, foot); n = p.copy(); east = np.stack([-p[:, 2], 0 * t, p[:, 0]], 1); n = n + east * tilt[:, :1]; n[:, 1] += tilt[:, 1]; n /= np.linalg.norm(n, axis=1)[:, None]
    sun = np.clip(n @ s, 0, 1) * np.clip((p @ s) * 6 + .3, 0, 1); rim = np.exp(-((np.abs(p[:, 1]) - CUT * 1.35) / (CUT * .3)) ** 2); l = (alb + .35 * rim) * (1.2 * sun + .06); g = lamp * (1 - np.clip(sun * 2.2, 0, .9)) * .9
    c = np.flatnonzero(np.abs(p[:, 1]) < CUT)       # into the canyon
    q, f = p[c], e[c]; R = 1 - DEEP; bb = (q * f).sum(1); di = bb * bb - (q * q).sum(1) + R * R; fl = np.where(di > 0, -bb - np.sqrt(np.maximum(di, 0)), 9.); wl = (np.sign(f[:, 1]) * CUT - q[:, 1]) / np.where(np.abs(f[:, 1]) < 1e-6, 1e-6, f[:, 1]); out = -2 * bb
    k = np.minimum(fl, wl); gone = k > out; z = q + f * k[:, None]; floor = fl < wl; r = np.linalg.norm(z, axis=1); nn = np.where(floor[:, None], z / r[:, None], np.stack([0 * k, -np.sign(f[:, 1]), 0 * k], 1)); zs = z @ s; ex = -zs + np.sqrt(np.maximum(zs ** 2 - r * r + 1, 0)); free = np.abs(z[:, 1] + ex * s[1]) < CUT; lon = np.arctan2(z[:, 2], z[:, 0]) / (2 * np.pi)
    rib = np.where((lon * 420) % 1 < .3, .55, 1.); see = np.clip(CUT / foot[c] / 2 - .5, 0, 1); a = 1 - see * (1 - rib); l[c] = .75 * a * (np.clip((nn * s).sum(1), 0, 1) * free + .03)
    deep = (r - R) / DEEP; strip = np.where(floor, np.exp(-(np.abs(z[:, 1]) / (CUT * .22)) ** 2) * ((lon * 210) % 1 < .55), np.exp(-((deep - .72) / .1) ** 2) * ((lon * 210 + .4) % 1 < .5)); g[c] = np.where(see > .1, strip * (.4 + .6 * see), .34)
    l[c[gone]] = 0; g[c[gone]] = 0; lum[i] = l; glow[i] = g; return hit, lum, glow


# ---------------------------------------------------------------- the ship: the space plane of the game as solids, about 1 wide; nose at +z
def plane():
    U = 1 / 48.; P = lambda q: [((x - 24) * U, (13 - y) * U) for x, y in q]; o = []
    def add(poly, a, b, alb, glow=0., cut=()):
        q = P(poly); area = sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(q, q[1:] + q[:1])); s, al, g = canyon.prism(2, q if area > 0 else q[::-1], a, b, alb, glow)
        for c in cut: v = np.array(c, float); n = np.linalg.norm(v[:3]); s = np.vstack([s, (v / n).astype(np.float32)])
        o.append((s, al, g))
    nose = [(4.2, 0, 1, .92), (-4.2, 0, 1, .92), (0, 5, 1, .95), (0, -5, 1, .95)]
    add([(21, 7), (27, 7), (30, 13), (27, 19.5), (21, 19.5), (18, 13)], -.3, .9, .85, 0, nose); add([(23, 1.5), (25, 1.5), (25.5, 8), (22.5, 8)], -.3, .1, .95, 0, [(0, 2.2, 1, .42)])
    c = lambda x, y, r, n=8: [(x + r * np.cos(k * 2 * np.pi / n + .39), y + r * np.sin(k * 2 * np.pi / n + .39)) for k in range(n)]
    add(c(24, 13.3, 3.6), -.36, -.29, .3); add(c(24, 13.3, 2.7), -.37, -.3, 0, 2.)
    for s in (1, -1):
        m = lambda q: [(24 + s * (x - 24), y) for x, y in q]
        for q in ([(21, 9.6), (12, 5.8), (11.2, 7.6), (20, 12.4)], [(12, 5.8), (3.4, 1.6), (3, 3.2), (11.2, 7.6)], [(20, 14.4), (12, 18.6), (12.8, 20.6), (21, 17)], [(12, 18.6), (6.2, 22.6), (7, 24.2), (12.8, 20.6)]): add(m(q), -.24, .12, 1., 0, [(s * -.9, 0, 1, .34)])
        add(m(c(3.4, 2.6, 1.2, 6)), -.26, .45, .9); add(m(c(6.4, 23.2, 1.2, 6)), -.26, .4, .9); add(m(c(16.4, 13.2, 2.7)), -.32, .2, .75); add(m(c(16.4, 13.2, 1.7)), -.34, -.3, 0, 2.)
    return o


PLANE = plane(); JETS = [(0, -.006, -.37, .058), (-.158, -.004, -.33, .036), (.158, -.004, -.33, .036)]


def put_ship(lum, glow, F, cx, cy, M, at, R, burn, sun):
    """draws it over a picture (at SS times the size). at: place in camera space, R: its axes as columns there, M: the camera, for the sun"""
    if at[2] < .7: return 0
    h, w = lum.shape; x0, y0, r = cx + F * at[0] / at[2], cy - F * at[1] / at[2], F * .75 / max(at[2] - .5, .3) + 3; a, b, c, d = int(max(0, x0 - r)), int(min(w, x0 + r)), int(max(0, y0 - r)), int(min(h, y0 + r))
    if a >= b or c >= d: return 0
    y, x = np.mgrid[c:d, a:b]; V = np.stack([(x + .5 - cx) / F, (cy - y - .5) / F, np.ones(x.shape)], -1).reshape(-1, 3); t, who, N = canyon.trace((-(np.asarray(at)) @ R).astype(np.float32), (V @ R).astype(np.float32), PLANE)
    on = (who >= 0).reshape(x.shape); s = (M @ sun) @ R; al = np.array([q[1] for q in PLANE] + [0])[who]; gl = np.array([q[2] for q in PLANE] + [0])[who]; v = al * (.2 + .95 * np.clip(N @ s, 0, 1) + .22 * np.clip(-N[:, 2], 0, 1))
    if r > 9:                                       # a dark rim sets it off
        k = 2; e = np.pad(on, k); e = np.any([np.roll(e, (i, j), (0, 1)) for i in range(-k, k + 1) for j in range(-k, k + 1)], 0)[k:-k, k:-k]
    else: e = on
    L, G = lum[c:d, a:b], glow[c:d, a:b]; L[e] = 0; G[e] = 0; L[on] = v.reshape(x.shape)[on]; G[on] = gl.reshape(x.shape)[on]
    for jx, jy, jz, jr in JETS:                     # light of the engines
        p = np.asarray(at) + R @ np.array([jx, jy, jz]); q = max(F * jr / p[2], .8); xx, yy = cx + F * p[0] / p[2], cy - F * p[1] / p[2]; k = np.exp(-(((x - xx) ** 2 + (y - yy) ** 2) / (q * 1.2) ** 2)); G[:] = np.maximum(G, burn * 1.3 * k * (R[2, 2] > 0))
    o = np.zeros(lum.shape, bool); o[c:d, a:b] = on; return o


# ---------------------------------------------------------------- the three shots
STAR = np.random.default_rng(4).normal(size=(420, 3)); STAR = STAR / np.linalg.norm(STAR, axis=1)[:, None]


def stars(M, F, cx, cy):
    """-> pixels of the stars, unscaled"""
    v = STAR @ M.T; v = v[v[:, 2] > .2]; return np.stack([cx + F * v[:, 0] / v[:, 2], cy - F * v[:, 1] / v[:, 2]], 1)


def render(n):
    """picture n -> light, glow (H, W), stars that are not hidden (k, 2)"""
    k = 0
    while n >= SHOTS[k]: n -= SHOTS[k]; k += 1
    s = n / (SHOTS[k] - 1); cx, cy = W / 2, H / 2; y, x = np.mgrid[0:H * SS, 0:W * SS]; sun = SUN
    grid = lambda F, cx, cy, M: np.stack([((x + .5) / SS - cx) / F, (cy - (y + .5) / SS) / F, np.ones(x.shape)], -1).reshape(-1, 3) @ M
    if k < 2:
        F = 170.
        if k == 0:
            q = ease(s, -.25, 1.2); d = 10.5 * (3.7 / 10.5) ** q; at = np.array([.35, .5, -1.]); at = norm(at) * d; M = look(at, mix([-.9, -.35, 0], [-.25, -.12, 0], q) * d / 6, 5 - 9 * s)
            u = 1 - (1 - s) ** 2.4; z = 1.15 + 17 * s ** 1.9; ship = np.array([mix(-1.05, 1.15, u), mix(-.62, -.35, u) + .25 * np.sin(s * 5), z]); ship[:2] *= z ** .55; R = turn(mix(30, 3, u), mix(-16, 0, u), 30 * np.cos(s * 4.2) * (1 - .5 * s)); burn = 1
        else:
            q = ease(s, -.35, 1.05); d = 3.4 * (1.13 / 3.4) ** q; a, b = mix(24, -52, s), mix(17, 2.2, ease(s, .1, .95)); on = lambda a, b, r: TILT @ np.array([np.sin(np.radians(a)) * np.cos(np.radians(b)), np.sin(np.radians(b)), -np.cos(np.radians(a)) * np.cos(np.radians(b))]) * r
            at = on(a, b, d); e = ease(s, .12, 1); M = look(at, mix([.1, .1, 0], on(a - 33, 0, 1), e), mix(-4, 0, e), norm(mix([0, 1, 0], norm(at), e)))
            z = mix(2.7, 3.7, s); ship = np.array([-.7 * np.cos(s * 3.4), -.55 + .3 * np.sin(s * 4), z]); R = turn(14 * np.sin(s * 3.4), 6 * np.cos(s * 4), -34 * np.sin(s * 3.4 + .5)); burn = 1
        D = grid(F, cx, cy, M); D /= np.linalg.norm(D, axis=1)[:, None]; hit, L, G = ball(at, D, 1 / F); space = ~hit
    else:                                           # the game's surface; ends like its first picture
        F = 112.; e = ease(s, -.1, 1); z = 34 * s; at = np.array([mix(-19, -4.6, e), mix(27, 9.2, e), z]); yaw, pitch, roll = mix([24, 47, -20], [0, 21, 0], e); a, b, c = np.radians([yaw, pitch, roll]); cy = 64
        f = np.array([np.sin(a) * np.cos(b), -np.sin(b), np.cos(a) * np.cos(b)]); r = np.array([np.cos(a), 0, -np.sin(a)]); u = np.cross(f, r); M = np.stack([r * np.cos(c) - u * np.sin(c), u * np.cos(c) + r * np.sin(c), f]); reach = mix(62, 28, e)
        D = grid(F, cx, cy, M).astype(np.float32); j = int(z // 10); S = [canyon.box(-90, 90, -.5, 0, z - 40, z + 140, .45), canyon.box(2.6, 90, -.5, 2.45, z - 40, z + 140, .6), canyon.box(-90, -2.6, -.5, 2.45, z - 40, z + 140, .6)]
        for i in range(j - 1, j + 9): S += canyon.section('W', i * 10.) + canyon.moved(canyon.surface(), i * 10.)
        S = [q for q in S if q[0][q[0][:, 2] == 1, 3].min(initial=99) > z - 1.5 and -q[0][q[0][:, 2] == -1, 3].max(initial=-99) < z + reach * 1.7]
        canyon.ROWS, canyon.COLS = ROWS, COLS       # this process only draws the film
        L = canyon.shade(S, np.broadcast_to(at.astype(np.float32), D.shape), D, reach)[0].repeat(SS, 0).repeat(SS, 1).ravel() * 1.05; G = L * 0; space = D[:, 1] > 0
        sun = np.array([.45, .8, -.42]); q = ease(s, 0, .8); ship = np.array([mix(1.25, 0, q), mix(-1.15, -.08, q), mix(3.4, 2.2, ease(s))]); R = turn(mix(-20, 0, q), mix(8, 0, q), mix(38, 0, ease(s, .2, .95)) + 5 * np.sin(s * 9)); burn = 1
    L, G = L.reshape(x.shape).copy(), G.reshape(x.shape).copy(); jet = G * 0; mask = G * 0 + put_ship(L, jet, F * SS, cx * SS, cy * SS, M, ship, R, burn, sun)
    if k < 2: G[(jet > 0) & (L == 0)] *= .3
    st = stars(M, F, cx, cy); st = st[(st[:, 0] >= 0) & (st[:, 0] < W) & (st[:, 1] >= 0) & (st[:, 1] < H)].astype(int); sp = space.reshape(x.shape); st = st[[sp[b * SS, a * SS] and sp[min(b * SS + 9, H * SS - 1), min(a * SS + 9, W * SS - 1)] for a, b in st]] if len(st) else st
    f = lambda c: np.clip(c, 0, 1).reshape(H, SS, W, SS).mean((1, 3)).astype(np.float32); return f(L), f(G), f(jet), f(mask), st


def film():
    """light, lamps, engines, where the ship is, of all pictures; stars. Cached until this file's upper part changes"""
    f = 'build/cache/film-%s.npz' % hashlib.md5(open(__file__, encoding='utf8').read().split('# ---- codec')[0].encode() + open(canyon.__file__, 'rb').read()).hexdigest()[:12]
    if os.path.exists(f): z = np.load(f, allow_pickle=True); return z['p'], z['s']
    os.makedirs('build/cache', exist_ok=True)
    with multiprocessing.Pool(max(1, min(12, (os.cpu_count() or 2) - 2))) as pool: r = pool.map(render, range(TOTAL), 1)
    for g in os.listdir('build/cache'):
        if g.startswith('film-'): os.remove('build/cache/' + g)
    p = np.array([q[:4] for q in r]); s = np.empty(TOTAL, object); s[:] = [q[4] for q in r]; np.savez(f, p=p, s=s); return p, s


# ---- codec
BANKS, LIB, PARTS = (0, 1, 3, 4, 6), 240, (3, 4, 3)     # tiles 240..255: one star each; libraries per shot
BAYER = np.tile((np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) + .5) / 16, (2, 2)); HUES = (0x47, 0x46, 0x45)


def cut(a): return a.reshape(-1, ROWS, 8, COLS, 8).transpose(0, 1, 3, 2, 4).reshape(-1, ROWS * COLS, 64)


def cells(p, s):
    """-> light per cell (pictures, cells, 64), hue 0 grey 1 engine 2 lamps, stars (0 or tile)"""
    l, g, j = (cut(p[:, k]) for k in range(3)); m = lambda a: a.mean(-1); hue = np.where((m(j) > .12) & (m(j) > .85 * m(l)), 1, np.where((m(g) > .05) & (m(g) > .8 * m(l)), 2, 0)); v = np.where((hue == 1)[..., None], np.maximum(l * .8, j), np.maximum(l, g)); v = np.clip(v, 0, 1) ** .8; v[v.max(-1) < .1] = 0
    hue[v.max(-1) == 0] = 0; st = np.zeros(v.shape[:2], int)
    for n, q in enumerate(s):
        for x, y in q: st[n, y // 8 * COLS + x // 8] = LIB + (x % 8 // 2) + (y % 8 // 2) * 4
    st[v.max(-1) > 0] = 0; return v.astype(np.float32), hue, st, 1 + 7. * (m(cut(p[:, 3])) > .04)


def pack(t, old):
    """tile numbers -> bytes: n + tiles, 128 + n as in the picture before, 192 + n black (n < 64); 0 ends"""
    o = bytearray(); lit = bytearray(); i = 0; N = len(t); same = np.zeros(N, bool) if old is None else t == old; run = lambda m, i: next((k for k in range(i, min(N, i + 63)) if not m[k]), min(N, i + 63)) - i; dark = t == 0
    def put():
        for k in range(0, len(lit), 63): o.extend(bytes((len(lit[k:k + 63]),)) + lit[k:k + 63])
        lit.clear()
    while i < N:
        a, b = run(same, i), run(dark, i)
        if max(a, b) > 1: put(); o.append(128 + a if a >= b else 192 + b); i += max(a, b)
        else: lit.append(t[i]); i += 1
    put(); return bytes(o) + b'\0'


def segment(a):
    """one run of pictures -> attributes + tiles, packed pictures, tile numbers"""
    import tiles
    v, hue, st, w, thr = a; hot = np.eye(3)[hue] * 4 * (v.max(-1) > 0)[..., None]; X = np.concatenate([v, hot], -1).astype(np.float64); on = v.max(-1) > 0; q = X[on]; k = tiles.cluster(np.vstack([q[:1] * 0, q]), np.concatenate([[1], w[on]]), LIB, 16)[1:]
    C = np.zeros((LIB, 67)); at = np.zeros(256, np.uint8); px = np.zeros((256, 8), np.uint8); at[LIB:] = 0x47
    for i in range(1, LIB):
        if not (k == i).any(): C[i] = 9; continue
        C[i] = np.average(q[k == i], 0, w[on][k == i]); u = C[i, :64]; h = C[i, 64:].argmax(); hi = u.max() > .74 or h == 1; u = np.clip(u.mean() + (u - u.mean()) * 1.25, 0, 1); at[i] = HUES[h] if hi else HUES[h] & 7; px[i] = np.packbits(u.reshape(8, 8) / (1 if hi else .8) > BAYER, axis=1)[:, 0]
    for i in range(16): px[LIB + i, i // 4 * 2] = 128 >> i % 4 * 2
    T = np.zeros(v.shape[:2], np.uint8); o = []
    for n in range(len(v)):
        e = (X[n] ** 2).sum(1)[:, None] - 2 * X[n] @ C.T + (C ** 2).sum(1); e[:, 0] += 1e3; b = e.argmin(1)
        if n: p = T[n - 1].astype(int); ok = (p > 0) & (p < LIB); r = np.arange(len(b)); b = np.where(ok & (e[r, np.minimum(p, LIB - 1)] < e[r, b] + thr / w[n] ** 2), p, b)
        T[n] = np.where(on[n], b, st[n]); o.append(pack(T[n], T[n - 1] if n else None))
    return at.tobytes() + px.tobytes(), o, T


def encode():
    """-> runs of pictures: (library, pictures, tile numbers, bank, offset); the fewer cells changed the tighter it gets"""
    f = 'build/cache/reel-%s.npz' % hashlib.md5(open(__file__, 'rb').read() + open(canyon.__file__, 'rb').read()).hexdigest()[:12]
    if os.path.exists(f): return list(np.load(f, allow_pickle=True)['r'])
    v, hue, st, ship = cells(*film()); w = (v.max(-1) > 0).sum(1) + 25.; at = [0]; thr = .05
    for a, b, n in zip(np.cumsum((0,) + SHOTS), np.cumsum(SHOTS), PARTS): c = np.cumsum(w[a:b]); at += [a + int(np.searchsorted(c, c[-1] * k / n)) for k in range(1, n)] + [int(b)]
    with multiprocessing.Pool(min(len(at) - 1, max(1, (os.cpu_count() or 2) - 2))) as pool:
        while thr < 9:
            r = pool.map(segment, [(v[a:b], hue[a:b], st[a:b], ship[a:b], thr) for a, b in zip(at, at[1:])], 1); size = [len(q[0]) + sum(map(len, q[1])) for q in r]; full = dict.fromkeys(BANKS, 0); place = {}
            for k in np.argsort(size)[::-1]:
                b = min(full, key=full.get); place[k] = b, full[b]; full[b] += size[k]
            print('film: pictures', np.diff(at), 'bytes', size, 'banks', list(full.values()), 'slack %.2f' % thr, flush=True)
            if max(full.values()) <= 16384: break
            thr *= 1.6
        else: raise SystemExit('the film does not fit')
    z = np.empty(len(r), object); z[:] = [(*q, *place[k]) for k, q in enumerate(r)]
    for g in os.listdir('build/cache'):
        if g.startswith('reel-'): os.remove('build/cache/' + g)
    np.savez(f, r=z); return list(z)


def picture(lib, t):
    at, px = np.frombuffer(lib[:256], np.uint8)[t], np.frombuffer(lib[256:], np.uint8).reshape(256, 8)[t]; b = np.unpackbits(px[..., None], axis=2).reshape(ROWS, COLS, 8, 8).transpose(0, 2, 1, 3).reshape(H, W); a = np.repeat(np.repeat(at.reshape(ROWS, COLS), 8, 0), 8, 1); return np.stack([b * (a >> k & 1) for k in (1, 2, 0)], -1) * np.where(a & 64, 255, 205)[..., None].astype(np.uint8)


# ---------------------------------------------------------------- score: the game's key, a drone that gathers pace
P = {'e1': 'D1 . . . . . . . . . . . A1 . . .', 'e2': 'A#1 . . . . . . . . . F1 . . . . .', 'e3': 'D1 . D1 . . . D1 . F1 . F1 . . . F1 .', 'e4': 'G1 . G1 . . . G1 . A1 . A1 . A1 . A1 .', 'e5': 'D1 D1 D2 D1 D1 D2 D1 D1 D2 D1 D1 D2 D1 D1 C2 A1',
     'f1': '. . . . D4 . . . . . A4 . . . . .', 'f2': 'F4 . . . . . E4 . . . . . C4 . . .', 'f3': 'D4 . A4 . . . F4 . . . . . E4 . F4 .', 'f4': 'G4 . . . A#4 . . . A4 . . . C#5 . . .', 'f5': 'D5 . A4 D5 . A4 D5 . F5 . D5 F5 . E5 D5 A4'}
D = {'g0': '................', 'g1': 'k...........k...', 'g2': 'k.....k.k.....k.', 'g3': 'k.h.k.h.k.k.ssss', 'g4': 'k.hks.hkk.hks.hs'}
ORDER = ['e1 f1 g1', 'e2 f2 g1', 'e3 f3 g2', 'e4 f4 g3', 'e5 f5 g4', 'e5 f5 g4']


if __name__ == '__main__':
    import sys
    from PIL import Image
    if len(sys.argv) == 1:
        im = [picture(q[0], t) for q in encode() for t in q[2]][::7]; Image.fromarray(np.vstack([np.hstack(im[i:i + 4]) for i in range(0, 24, 4)])).save('build/film.png')
    else:                           # a few pictures only: opening.py step
        with multiprocessing.Pool(10) as pool: P = pool.map(render, range(0, TOTAL, int(sys.argv[1])), 1)
        im = []
        for l, g, j, _, st in P: a = np.stack([np.maximum(l, np.maximum(j, g * .3)), np.maximum(l, np.maximum(j * .8, g)), np.maximum(l, np.maximum(j * .2, g))], -1); a[st[:, 1], st[:, 0]] = 1; im.append(a)
        while len(im) % 4: im.append(im[0] * 0)
        im = np.vstack([np.hstack(im[i:i + 4]) for i in range(0, len(im), 4)]); Image.fromarray((np.clip(im, 0, 1) ** .8 * 255).astype(np.uint8)).save('build/film.png')
