"""The canyon: convex solids, ray-traced offline. Three kinds of section, 10 units long: W wide, N narrow, G gallery (terraces and arches).
A view shows section `cur` from inside with `nxt` behind it. Every view is rendered twice: in daylight, and as a laser flying past would light it."""
import hashlib, multiprocessing, os
import numpy as np
COLS, ROWS, VPX, VPY, F = 36, 27, 144, 96, 100.     # canvas in cells (the screen shows IW x 19 of it), vanishing point, focal length
CAM, LEN, VIEWS = 1.6875, 10., 16                   # camera height, section length, views per section
PAIRS = ['WW', 'WN', 'WG', 'NN', 'NW', 'GW', 'GG']  # GG supplies the repeating gallery background
HALF = {'W': 1.95, 'N': 1.12, 'G': 1.95}


def prism(axis, poly, a, b, alb=.7, glow=0.):
    """convex polygon (counterclockwise, in the two other axes, cyclic order) from a to b along axis -> planes n.p <= d"""
    u, v = (axis + 1) % 3, (axis + 2) % 3; P = []
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        n = np.zeros(3); n[u], n[v] = y1 - y0, x0 - x1; l = np.hypot(n[u], n[v]); n /= l; P.append((*n, n[u] * x0 + n[v] * y0))
    for s, q in ((-1, a), (1, b)): n = np.zeros(3); n[axis] = s; P.append((*n, s * q))
    return np.array(P, np.float32), alb, glow


def box(x0, x1, y0, y1, z0, z1, alb=.7, glow=0.): return prism(2, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, alb, glow)


def side(s, solids):
    """solids are modelled for the right wall; mirror them for the left one"""
    if s > 0: return solids
    return [(P * np.array([-1, 1, 1, 1], np.float32), a, g) for P, a, g in solids]


def ngon(cx, cy, r, n=6, t=0.): return [(cx + r * np.cos(t + k * 2 * np.pi / n), cy + r * np.sin(t + k * 2 * np.pi / n)) for k in range(n)]


def wall(kind, s, z, i):
    """Armour courses above and below a recessed service channel. The cast
    shadows and the ends of the projecting blocks give strong motion cues."""
    w = HALF[kind]
    k = (i + (s > 0)) % 2
    top = (3.45, 3.8)[k]
    o = [box(w + .22, w + 2.6, -.1, top, z, z + 2.5, .42),
         box(w, w + .32, 0, 1.28, z + .04, z + 2.47, .83),
         box(w, w + .32, 1.89, top - .15, z + .04, z + 2.47, .88),
         box(w - .08, w + .26, 1.82, 1.92, z, z + 2.5, 1., .28)]
    if k == 0:
        # A stepped equipment bay, with a vertical bank of cooling fins.
        for dz in (.18, .51, .84):
            o.append(box(w - .14, w + .04, 2.12, 3.21, z + dz, z + dz + .2, .95))
        o.append(box(w - .12, w + .1, .32, .91, z + 1.3, z + 2.32, .68))
    else:
        o += [box(w - .16, w + .04, 2.25, 2.84, z + .28, z + 1.96, .72),
              box(w - .1, w + .03, .14, 1.35, z + 2, z + 2.34, .94)]
    if kind == 'G':
        o.append(box(w - .32, w + .1, -.1, .42, z, z + 2.5, .8))
    return o


def section(kind, z0):
    o = []
    for i in range(4):
        z = z0 + i * 2.5
        for s in (-1, 1):
            o += side(s, wall(kind, s, z, i))
    if kind == 'G':
        for z in (z0 + 2., z0 + 7.):
            o += [box(-2.6, 2.6, 2.75, 3.32, z, z + .5, .9),
                  box(-2.4, 2.4, 2.78, 2.89, z - .04, z, .8, .55)]
            for s in (-1, 1):
                o += side(s, [prism(2, [(1.1, 2.8), (2.05, 1.6), (2.4, 1.6), (2.4, 2.8)], z, z + .5, 1.)])
    if kind == 'N':
        for z in (z0 + .1, z0 + 5.1):
            o.append(box(-1.6, 1.6, 2.9, 3.2, z, z + .6, .8))
    return o


def plating(p, N, alb, glow):
    """World-space deck rails, inspection grilles, wall plates and running
    lights. These repeat exactly on section boundaries in both light passes."""
    x, y, z = p.T
    u, v = np.abs(x), z % 2.5
    deck = (N[:, 1] > .99) & (y < .01)
    rail = (u > .45) & (u < .55)
    hatch = (u < .35) & (v > .24) & (v < 1.84)
    ribs = (v % .32) < .09
    plate = np.where((v < .09) | (u % .72 < .055), .12, .55)
    plate = np.where(u < .45, np.where(hatch & ribs, .43, .06), plate)
    alb[deck] = np.where(rail, .96, plate)[deck]
    glow[deck & rail] = .34
    glow[deck & (u > .82) & (u < 1.07) & (v < .35)] = .95
    wall = (np.abs(N[:, 0]) > .99) & (y < 3.9) & (u < 2.5)
    bay = wall & (y > 1.28) & (y < 1.82)
    alb[bay] = .06
    glow[bay & (y > 1.45) & (y < 1.62) & (v < 1.88) & (v % .65 < .46)] = 1.25
    # Inset panel seams, staggered across adjacent courses.
    row = np.floor(y / .62)
    seam = ((z + row * .43) % 1.25 < .065) | (y % .62 < .045)
    alb[wall & ~bay & seam] *= .18
    vent = wall & (y > 2.36) & (y < 2.71) & (v > .45) & (v < 1.8)
    alb[vent & (v % .29 < .19)] = .08
    glow[wall & (y > .98) & (y < 1.09) & (v > 1.5) & (v < 2.26)] = .82


# barriers stand in the middle of a W or N section: kind, x0, x1, y0, y1 (units; 32 game units = 1)
BARS = [('W', -2.3, 2.3, 0, 1.12), ('W', -2.3, 2.3, 1.85, 2.75), ('W', -2.3, -.22, 0, 2.6), ('W', .22, 2.3, 0, 2.6), ('N', -1.5, 1.5, 0, 1.05), ('N', -1.5, 1.5, 1.9, 2.7)]
NEAR, FAR = 3, 24                                   # seen from this many views away


def barrier(b, z):
    """bulkhead: a dark plate in a pale chamfered frame, slanted ribs, lamps. All its solids have albedo > 1.2 or < .3, see render"""
    _, x0, x1, y0, y1 = BARS[b]; w, h = x1 - x0, y1 - y0; o = [box(x0, x1, y0, y1, z - .05, z + .25, .28)]; e = .13
    o += [prism(0, [(a - e, z), (a, z - .2), (a + e, z - .2), (a + e, z + .3), (a - e, z + .3)], x0, x1, 1.35) for a in (y0 + e, y1 - e)]
    for x in (x0, x1): o.append(box(x - .13, x + .13, y0, y1, z - .22, z + .3, 1.3))
    n = max(2, round(w / .5))
    for k in range(n):
        x = x0 + (k + .2) * w / n; o.append(prism(2, [(x, y0 + e), (x + .2, y0 + e), (x + .2 + .18, y1 - e), (x + .18, y1 - e)], z - .14, z, 1.45))
    if y0: o += [box(x - .06, x + .06, y1, 9, z, z + .12, 1.25) for x in (x0 + w * .3, x0 + w * .7)]       # hangers
    return o


def scene(cur, nxt): return section(cur, 0) + section(nxt, LEN) + section(nxt, 2 * LEN) + [box(-9, 9, -.5, 0, -5, 60, .45)]


def trace(O, D, S, far=1e9):
    """nearest hit -> t, solid, normal"""
    n = len(D); best = np.full(n, far, np.float32); who = np.full(n, -1, np.int16); nor = np.zeros((n, 3), np.float32)
    for q, (P, _, _) in enumerate(S):
        near = np.full(n, 1e-3, np.float32); end = best.copy(); face = np.full(n, -1, np.int8)
        for f, p in enumerate(P):
            dn = D @ p[:3]; t = (p[3] - O @ p[:3]) / np.where(np.abs(dn) < 1e-7, 1e-7, dn); m = dn < 0
            up = m & (t > near); near = np.where(up, t, near); face[up] = f; end = np.where(m, end, np.minimum(end, t))
        h = (near < end) & (face >= 0); best[h] = near[h]; who[h] = q; nor[h] = P[face[h], :3]
    return best, who, nor


# ---------------------------------------------------------------- the way in: CRUISE pictures high above the surface (a loop), then DIVE of them
CRUISE, DIVE, IX, IY, IW, IH = 8, 24, 2, 2, 32, 23          # IX, IY: window of the canvas they are drawn for, IW: its width, in cells


def surface():
    """what lies around the canyon, 10 units of it: plates, blocks, ducts"""
    rng = np.random.default_rng(11); o = []
    for s in (-1, 1):
        q = []
        for i in range(26):
            x, z, w, d = 5 + 22 * rng.random() ** 1.5, 9.2 * rng.random(), .5 + 1.8 * rng.random(), .5 + 1.6 * rng.random(); d = min(d, 9.9 - z); h = .12 + .9 * rng.random() ** 2; a = .45 + .55 * rng.random()
            q.append(box(x, x + w, 2.3, 2.45 + h, z, z + d, a))
            if i % 4 == 0: q.append(box(x + w * .25, x + w * .6, 2.3, 2.6 + h * 1.7, z + d * .2, z + d * .6, 1.))
        q += [box(x, x + .35, 2.3, 2.7, 0, LEN, .95) for x in (5.6, 11.5, 19.)] + [box(4.5, 30, 2.3, 2.53, z, z + .3, .9) for z in (2.4, 7.4)]
        o += side(s, q)
    return o


def moved(o, z):
    r = []
    for P, a, g in o: P = P.copy(); P[:, 3] += P[:, 2] * z; r.append((P, a, g))
    return r


def way_in(t):
    """picture t -> camera position, rows right / up / forward, reach of the fog. Picture CRUISE + DIVE would be view 1 of a wide section"""
    v0, v1 = LEN / CRUISE, LEN / VIEWS; n = DIVE + 1; s = max(0., (t - CRUISE + 1) / n) if t >= CRUISE else 0.; end = 3 * LEN + v1
    z = t * v0 if t < CRUISE else (s ** 3 - 2 * s ** 2 + s) * n * v0 + (3 * s ** 2 - 2 * s ** 3) * end + (s ** 3 - s ** 2) * n * v1
    e = lambda a, b: (lambda q: q * q * q * (q * (6 * q - 15) + 10))(np.clip((s - a) / (b - a), 0, 1)); hump = lambda a, b: np.sin(np.pi * np.clip((s - a) / (b - a), 0, 1)) ** 2
    x = -4.6 * (1 - e(.05, .72)); y = 9.2 + (CAM - 9.2) * e(.08, .97); pitch = np.radians(21 * (1 - e(.45, 1)) + 11 * hump(.1, .85)); yaw = np.radians(14 * hump(.05, .7)); roll = np.radians(34 * hump(0, .62) - 13 * hump(.5, .95))
    f = np.array([np.sin(yaw) * np.cos(pitch), -np.sin(pitch), np.cos(yaw) * np.cos(pitch)]); r = np.array([np.cos(yaw), 0, -np.sin(yaw)]); u = np.cross(f, r)
    return np.array([x, y, z]), np.stack([r * np.cos(roll) - u * np.sin(roll), u * np.cos(roll) + r * np.sin(roll), f]), 11 + 17 * (1 - e(.4, 1))


def render(a):
    """-> canvas in daylight and under laser light, luminance 0..1; share of barrier"""
    pair, v, *bar = a; ss = 2
    if pair == 'I':
        at, M, reach = way_in(v); z = at[2]; k = int(z // LEN); S = [box(-60, 60, -.5, 0, z - 9, z + 70, .45), box(2.6, 60, -.5, 2.45, z - 9, z + 70, .6), box(-60, -2.6, -.5, 2.45, z - 9, z + 70, .6)]
        for j in range(k - 1, k + 6): S += section('W', j * LEN) + moved(surface(), j * LEN)
        S = [s for s in S if s[0][s[0][:, 2] == 1, 3].min(initial=99) > z - 1.5 and -s[0][s[0][:, 2] == -1, 3].max(initial=-99) < z + reach * 1.9]
        y, x = np.mgrid[0:ROWS * 8 * ss, 0:COLS * 8 * ss]; D = (np.stack([((x + .5) / ss - VPX) / F, (VPY - (y + .5) / ss) / F, np.ones(x.shape)], -1).reshape(-1, 3) @ M).astype(np.float32); return shade(S, np.broadcast_to(at.astype(np.float32), D.shape), D, reach)
    # Each straight section repeats after five units, including its sun shadows.
    if pair[0] == pair[1] and not bar: v %= VIEWS // 2
    z = v * LEN / VIEWS; S = scene(*pair) + (barrier(*bar) if bar else [])
    S = [s for s in S if s[0][:, 2].size and -s[0][s[0][:, 2] == -1, 3].max(initial=-99) < z + 20 and s[0][s[0][:, 2] == 1, 3].min(initial=99) > z]
    y, x = np.mgrid[0:ROWS * 8 * ss, 0:COLS * 8 * ss]; D = np.stack([((x + .5) / ss - VPX) / F, (VPY - (y + .5) / ss) / F, np.ones(x.shape)], -1).reshape(-1, 3).astype(np.float32)
    return shade(S, np.broadcast_to(np.array([0, CAM, z], np.float32), D.shape), D, 11.)


def shade(S, O, D, reach, ss=2):
    t, who, N = trace(O, D, S); hit = who >= 0; p = O + D * np.where(hit, t, 0)[:, None]
    alb = np.array([s[1] for s in S] + [0], np.float32)[who]; glow = np.array([s[2] for s in S] + [0], np.float32)[who]; L = np.array([.45, .8, -.42], np.float32); L /= np.linalg.norm(L)
    bulkhead = ((alb > 1.2) | (alb < .3)) & hit
    plating(p, N, alb, glow)
    sun = np.clip(N @ L, 0, 1); q = hit & (sun > 0); sh = trace((p + N * 4e-3)[q], np.broadcast_to(L, (q.sum(), 3)), S, 30.)[1] >= 0; sun[np.nonzero(q)[0][sh]] = 0
    bounce = .21 + .1 * N[:, 1] + .13 * np.clip(-N[:, 2], 0, 1) + .07 * np.clip(-N[:, 0], 0, 1); depth = np.where(hit, t, 99); fog = np.exp(-(depth / reach) ** 2)
    day = np.where(hit, (alb * (bounce * (.6 + .3 * np.clip(p[:, 1], 0, 2)) +  .79 * sun) + glow) * fog, 0)
    l = np.stack([0 * p[:, 0], np.full(len(p), 1.4), p[:, 2] - .7], 1) - p; d = np.linalg.norm(l, axis=1); lit = np.where(hit, alb * (.16 + 1.15 * np.clip((N * l).sum(1) / np.maximum(d, .1), 0, 1) * np.clip(1.9 / np.maximum(d, .1), 0, 1.25)) + glow * .4 + .25 * day, 0) * .68
    f = lambda c: c.reshape(ROWS * 8, ss, COLS * 8, ss).mean((1, 3)); return np.stack([f(np.clip(day, 0, 1)), f(np.clip(lit, 0, 1)), f(bulkhead)]).astype(np.float32)


def seen(b, k):
    """barrier b, k views away: the job that renders it"""
    p = BARS[b][0] * 2; return (p, 24 - k, b, LEN * 1.5) if k > 8 else (p, 8 - k, b, LEN * .5)


JOBS = [(p, v) for p in PAIRS for v in range(VIEWS)] + [seen(b, k) for b in range(len(BARS)) for k in range(NEAR, FAR + 1)] + [('I', t) for t in range(CRUISE + DIVE)]


def views():
    """(pairs*views, then barriers*distances, then the way in; 3, lines, pixels), cached until this file changes"""
    f = f'build/cache/canyon-{hashlib.md5(open(__file__, "rb").read()).hexdigest()[:12]}.npy'
    if os.path.exists(f): return np.load(f)
    os.makedirs('build/cache', exist_ok=True)
    # Reuse the identical second half of each straight run.
    keys = [(j[0], j[1] % (VIEWS // 2)) if len(j) == 2 and j[0] in ('WW','NN','GG') else j for j in JOBS]
    unique = list(dict.fromkeys(keys))
    with multiprocessing.Pool(max(1, min(12, (os.cpu_count() or 2) - 2))) as pool:
        rendered = dict(zip(unique, pool.map(render, unique, 1)))
    r = np.array([rendered[j] for j in keys])
    for g in os.listdir('build/cache'):
        if g.startswith('canyon-'): os.remove('build/cache/' + g)
    np.save(f, r); return r
