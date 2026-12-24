"""bx3d-style codec: all views share two libraries of 8x8 tiles (upper and lower canvas rows). A tile number says everything:
pattern, brightness, and the twin that is shown when a laser lights the cell. A view is one byte per cell."""
import hashlib, os
import numpy as np
import canyon
SPLIT, N = 8, 256
BAYER = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) + .5) / 16


def cluster(X, w, n, rounds=22):
    """weighted k-means, seeded from spread-out samples -> centre number per row"""
    rng = np.random.default_rng(1); q = (X ** 2).sum(1); C = [X[0] * 0]; d = q.copy()               # the first centre is black
    for _ in range(n - 1): C.append(X[rng.choice(len(X), p=d * w / (d * w).sum())]); d = np.minimum(d, ((X - C[-1]) ** 2).sum(1))
    C = np.array(C)
    for _ in range(rounds):
        k = np.concatenate([((C ** 2).sum(1) - 2 * x @ C.T).argmin(1) for x in np.array_split(X, 8)]); m = np.bincount(k, w, n)
        for j in range(X.shape[1]): C[:, j] = np.bincount(k, w * X[:, j], n) / np.maximum(m, 1e-9)
        C[0] = 0
    return k


def dither(a, x=np.tile(BAYER, (2, 2))): return np.packbits(a > x, axis=1)[:, 0]


def encode():
    """-> maps (views, rows, cols), per library: day tiles, attributes, lit tiles, lit kinds (0: black + hue, 1: hue + white)"""
    f = 'build/cache/tiles-%s.npz' % hashlib.md5(open(__file__, 'rb').read() + open(canyon.__file__, 'rb').read()).hexdigest()[:12]
    if os.path.exists(f): z = np.load(f); return z['m'], z['d'], z['a'], z['l'], z['k']
    V = canyon.views(); c = V.reshape(len(V), 2, canyon.ROWS, 8, canyon.COLS, 8).transpose(0, 2, 4, 1, 3, 5) ** .8; m = np.zeros(c.shape[:3], np.uint8); out = [[], [], [], []]
    for r0, r1 in ((0, SPLIT), (SPLIT, canyon.ROWS)):
        q = c[:, r0:r1].reshape(-1, 2, 64); X = np.concatenate([q[:, 0], q[:, 1] * .45], 1); w = np.full(len(X), 1.); k = cluster(X, w, N); m[:, r0:r1] = k.reshape(len(V), r1 - r0, canyon.COLS); tab = [[], [], [], []]
        for i in range(N):
            s = q[k == i]; day, lit = (s.mean(0) if len(s) else np.zeros((2, 64))).reshape(2, 8, 8); sharp = lambda a: np.clip(a.mean() + (a - a.mean()) * 1.25, 0, 1); day, lit = sharp(day), sharp(lit)
            hi = day.max() > .74; tab[0].append(dither(day / (1 if hi else .8))); tab[1].append(0x47 if hi else 0x07)
            wh = lit.mean() > .5; tab[2].append(dither((lit - .42) / .58 if wh else lit / .55)); tab[3].append(wh)
        by = np.argsort(np.array(tab[3]), kind='stable'); no = np.empty(N, int); no[by] = np.arange(N); m[:, r0:r1] = no[m[:, r0:r1]]     # white-hot twins last
        for a, b in zip(out, tab): a.append(np.array(b, np.uint8)[by])
    r = (m, *map(np.array, out)); np.savez(f, m=r[0], d=r[1], a=r[2], l=r[3], k=r[4]); return r


def decode(e, v, mask=None, hue=(0, 1, 1)):
    """preview, rgb"""
    m, d, a, l, k = e; lib = (np.arange(canyon.ROWS) >= SPLIT).astype(int)[:, None]; t = m[v]; on = np.zeros(t.shape, int) if mask is None else mask; h = np.array(hue, float)
    b = np.unpackbits(np.where((on == 2)[..., None], l[lib, t], d[lib, t])[..., None], axis=3).astype(bool); bright = np.where(a[lib, t] & 64, 1, .8)[..., None]
    ink = np.where((on == 0)[..., None], bright * np.ones(3), np.where((on == 1)[..., None], h * .8, np.where(k[lib, t][..., None] == 1, np.ones(3), h))); pap = np.where(((on == 2) & (k[lib, t] == 1))[..., None], h, 0)
    im = np.where(b[..., None], ink[:, :, None, None], pap[:, :, None, None]); return (im.transpose(0, 2, 1, 3, 4).reshape(canyon.ROWS * 8, canyon.COLS * 8, 3) * 255).astype(np.uint8)


# ---------------------------------------------------------------- which cells does a laser at (x, y, z) light? Game units: 32 = 1, z steps of 5
LX = [('W', x) for x in (-40, -20, 0, 20, 40)] + [('N', x) for x in (-20, 0, 20)]; LY = (24, 48, 72); LZ = (13, 18, 27, 39, 54, 72); CORE = 44       # most lit twins of one light, see TWIN_MAX


def light(kind, x, y, z):
    """0 dark, 1 tinted, 2 lit twin; for a plain canyon of the right width"""
    w = canyon.HALF[kind] - .15; r, c = np.mgrid[0:canyon.ROWS, 0:canyon.COLS]; D = np.stack([(c * 8 + 4 - canyon.VPX) / canyon.F, (canyon.VPY - r * 8 - 4) / canyon.F, np.ones(r.shape)], -1)
    tx = w / np.maximum(np.abs(D[..., 0]), 1e-6); ty = np.where(D[..., 1] < 0, canyon.CAM / np.maximum(-D[..., 1], 1e-6), 1e9); t = np.minimum(tx, ty); p = D * t[..., None]; h = p[..., 1] + canyon.CAM
    n = np.where((tx < ty)[..., None], np.stack([-np.sign(D[..., 0]), 0 * tx, 0 * tx], -1), np.array([0, 1., 0])); l = np.array([x / 32, y / 32, z * 5 / 32]) - np.stack([p[..., 0], h, p[..., 2]], -1); d = np.linalg.norm(l, axis=-1)
    i = np.where(h < 2.9, np.clip((n * l).sum(-1) / d, 0, 1) ** .7 / (d * 1.05 + .12), 0); core = max(.56, np.sort(i.ravel())[-CORE - 1]); return (i > .38).astype(int) + (i > core)


def masks():
    """-> lists of cells: first row, then pairs (column + 64 if lit twin + 128 if one row further down; cells), last pair (0, 255)"""
    seg = []
    for k, x in LX:
        for y in LY:
            for z in LZ:
                m = light(k, x, y, z); rows = np.flatnonzero(m.any(1)); at = int(rows[0]) if len(rows) else 0; o = bytearray([at])
                for r in rows:
                    while at < r - 1: o += bytes((128, 0)); at += 1
                    down = 128 * (r > at); at = r
                    for lv in (1, 2):                       # tint first, the twins go on top
                        q = np.flatnonzero(np.diff(np.concatenate([[0], m[r] >= lv, [0]]).astype(int)))
                        for c, e in zip(q[::2], q[1::2]): o += bytes((int(c) | (lv - 1) << 6 | down, int(e - c))); down = 0
                seg.append(bytes(o + b'\0\xFF'))
    return seg


if __name__ == '__main__':
    from PIL import Image
    e = encode(); s = masks(); print('mask bytes', sum(map(len, s)), 'longest', max(map(len, s))); G = lambda q: np.vstack([np.hstack(q[i:i + 3]) for i in range(0, len(q), 3)])
    a = G([decode(e, v) for v in (0, 24, 40, 51, 72, 90)]); b = G([decode(e, v, light(k, x, y, z), h) for v, k, x, y, z, h in ((0, 'W', 0, 48, 13, (0, 1, 1)), (4, 'W', 40, 48, 18, (1, 0, 1)), (10, 'W', -40, 24, 27, (0, 1, 0)), (51, 'N', 0, 48, 18, (0, 1, 1)), (72, 'N', 20, 48, 27, (1, 0, 1)), (90, 'W', 0, 24, 39, (0, 1, 0)))])
    Image.fromarray(np.vstack([a, b])).save('build/tiles.png')
