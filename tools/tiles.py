"""bx3d-style codec: all views share two libraries of 8x8 tiles (upper and lower canvas rows). A tile number says everything:
pattern, brightness, and the twin that is shown when a laser lights the cell. A view is one byte per cell."""
import hashlib, multiprocessing, os
import numpy as np
import canyon
SPLIT, N, WAY_SAY = 13, 256, .55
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


def library(a):
    """one library: cells (n, 2, 64) -> tile number per cell, day tiles, attributes, lit tiles, lit kinds"""
    q, N_, w = a; k = cluster(np.concatenate([q[:, 0], q[:, 1] * .45], 1), w, N_); tab = [[], [], [], []]
    for i in range(N_):
        s = q[k == i]; day, lit = (s.mean(0) if len(s) else np.zeros((2, 64))).reshape(2, 8, 8); sharp = lambda a: np.clip(a.mean() + (a - a.mean()) * 1.25, 0, 1); day, lit = sharp(day), sharp(lit)
        hi = day.max() > .74; tab[0].append(dither(day / (1 if hi else .8))); tab[1].append(0x47 if hi else 0x07)
        wh = lit.mean() > .5; tab[2].append(dither((lit - .42) / .58 if wh else lit / .55)); tab[3].append(wh)
    by = np.argsort(np.array(tab[3]), kind='stable'); no = np.empty(N_, int); no[by] = np.arange(N_)                # white-hot twins last
    return no[k], *[np.array(b, np.uint8)[by] for b in tab]


def encode():
    """-> maps (views, rows, cols), per library: day tiles, attributes, lit tiles, lit kinds (0: black + hue, 1: hue + white); barriers:
    maps like the views', and per cell 0 = as without barrier, 1 = changed, 2 = mostly barrier; the way in: maps of the
    window. It has a small say in what tiles there are; lasers never light it"""
    f = 'build/cache/tiles-%s.npz' % hashlib.md5(open(__file__, 'rb').read() + open(canyon.__file__, 'rb').read()).hexdigest()[:12]
    if os.path.exists(f): z = np.load(f); return [z[k] for k in 'mdalkpcw']
    V = canyon.views(); ni = canyon.CRUISE + canyon.DIVE; W, V = V[-ni:, 0], V[:-ni]; nv = len(canyon.PAIRS) * canyon.VIEWS; c = V.reshape(len(V), 3, canyon.ROWS, 8, canyon.COLS, 8).transpose(0, 2, 4, 1, 3, 5); bar = c[nv:, :, :, 2].mean((-1, -2)); c = c[:, :, :, :2] ** .8
    base = c[[canyon.JOBS.index(j[:2]) for j in canyon.JOBS[nv:-ni]]]; diff = np.abs(c[nv:] - base).mean((-1, -2)).max(-1); use = np.where(bar > .5, 2, np.where(diff > .05, 1, 0)).astype(np.uint8)
    m = np.zeros(c.shape[:3], np.uint8); take = np.concatenate([np.ones(m[:nv].shape, bool), use > 0]); part = [slice(0, SPLIT), slice(SPLIT, canyon.ROWS)]
    way = np.zeros((ni, canyon.IH, canyon.IW), np.uint8); w = W.reshape(ni, canyon.ROWS, 8, canyon.COLS, 8).transpose(0, 1, 3, 2, 4)[:, canyon.IY:canyon.IY + canyon.IH, canyon.IX:canyon.IX + canyon.IW] ** .8
    wp = [slice(0, SPLIT - canyon.IY), slice(SPLIT - canyon.IY, canyon.IH)]; jobs = []
    for r, p in zip(part, wp):
        q = c[:, r][take[:, r]].reshape(-1, 2, 64); x = w[:, p].reshape(-1, 64); few = q[::7]; near = np.concatenate([((few[:, 0] ** 2).sum(1) - 2 * y @ few[:, 0].T).argmin(1) for y in np.array_split(x, 16)])      # lit as the canyon cell most like it
        jobs.append((np.concatenate([q, np.stack([x, few[near, 1]], 1)]), N, np.concatenate([np.ones(len(q)), np.full(len(x), WAY_SAY)])))
    with multiprocessing.Pool(2) as pool: L = pool.map(library, jobs)
    for r, p, l in zip(part, wp, L): q = m[:, r]; n = int(take[:, r].sum()); q[take[:, r]] = l[0][:n]; m[:, r] = q; way[:, p] = l[0][n:].reshape(way[:, p].shape)
    r = [m[:nv], *[np.array([l[k] for l in L]) for k in (1, 2, 3, 4)], m[nv:], use, way]; os.makedirs('build/cache', exist_ok=True)
    for g in os.listdir('build/cache'):
        if g.startswith('tiles-'): os.remove('build/cache/' + g)
    np.savez(f, **dict(zip('mdalkpcw', r))); return r


def spans(t, u):
    """the cells of map t where u: first row, then spans: column + 64 if mostly barrier + 128 if one row down; cells; their tiles. Ends with (0, 255)"""
    rows = np.flatnonzero(u.any(1)); at = int(rows[0]) if len(rows) else 0; o = bytearray([at])
    for r in rows:
        while at < r - 1: o += bytes((128, 0)); at += 1
        down = 128 * (r > at); at = r; c = 0
        while c < canyon.COLS:
            n = c
            while n < canyon.COLS and u[r, n] == u[r, c]: n += 1
            if u[r, c]: o += bytes((c | (u[r, c] == 2) << 6 | down, n - c)) + t[r, c:n].tobytes(); down = 0
            c = n
    return bytes(o + b'\0\xFF')


def patches(e): return [spans(t, u) for t, u in zip(e[5], e[6])]


def short(m):
    """a map row by row, runs of black cells as 0, number"""
    o = bytearray(); q = m.ravel().tolist() + [-1]; i = 0
    while q[i] >= 0:
        n = i
        while q[n] == 0 and n - i < 255: n += 1
        o += bytes((0, n - i)) if n > i else bytes((q[i],)); i = max(n, i + 1)
    return bytes(o)


def transition(frame, base, window):
    """Emit the always-visible spans as offsets and unrolled copy lengths.
    Edge spans still need the same clipping as barriers at runtime."""
    rows, cols = window
    top, left = frame.shape[0] - rows, frame.shape[1] - cols
    changed = frame != base
    out = bytearray()
    for y, row in enumerate(changed):
        # Paying for a short gap is cheaper than starting another span.
        ids = np.flatnonzero(row)
        for x, x1 in zip(ids, ids[1:]):
            if x1-x <= 4:
                row[x:x1] = True
        if not top <= y < rows:
            continue
        limits = np.flatnonzero(np.diff(np.r_[False, row, False]))
        for x, end in zip(limits[::2], limits[1::2]):
            if x >= left and end <= cols:
                # The leading byte is a JR displacement plus one (zero ends).
                out.append(int(2*(cols - (end-x)) + 1))
                out.extend(int(y*cols+x).to_bytes(2, 'little'))
                out.extend(frame[y, x:end].tobytes())
                row[x:end] = False
    return bytes(out) + bytes(1) + spans(frame, changed)


def packed(e, window=None):
    """Three eight-picture loops. Transitions patch the loop under the camera.
    The second half of a straight run aliases the first in the view table."""
    m, V = e[0], canyon.VIEWS
    out = []
    for v, frame in enumerate(m):
        pair = canyon.PAIRS[v // V]
        base = canyon.PAIRS.index(pair[0] * 2) * V + v % (V // 2)
        if pair[0] == pair[1]:
            assert np.array_equal(frame, m[base])
            out.append((None, frame.tobytes()))
        else:
            out.append((base, transition(frame, m[base], window) if window else
                        spans(frame, (frame != m[base]).astype(np.uint8))))
    return out


def decode(e, v, mask=None, hue=(0, 1, 1)):
    """preview, rgb"""
    m, d, a, l, k = e[:5]; lib = (np.arange(canyon.ROWS) >= SPLIT).astype(int)[:, None]; t = m[v]; on = np.zeros(t.shape, int) if mask is None else mask; h = np.array(hue, float)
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
    e = encode(); q = patches(e); n = canyon.FAR - canyon.NEAR + 1; print('patch bytes', [sum(map(len, q[b * n:b * n + n])) for b in range(len(canyon.BARS))], 'longest', max(map(len, q))); im = []
    for b in range(len(canyon.BARS)):
        for k in (14, 8, 5):
            j = b * n + k - canyon.NEAR; v = canyon.JOBS.index(canyon.seen(b, k)[:2]); f = list(e); f[0] = np.where(e[6][j] > 0, e[5][j], e[0][v])[None]; a = decode(f, 0)
            y = np.repeat(np.repeat(e[6][j] == 2, 8, 0), 8, 1); a[..., 2] = np.where(y, 0, a[..., 2]); im.append(a)
    Image.fromarray(np.vstack([np.hstack(im[i:i + 3]) for i in range(0, len(im), 3)])).save('build/tiles.png')
