"""The end of the ship: a fireball that fills the view, ray-marched through 3D noise (glowing gas, smoke that shades itself, sparks). N
pictures of up to W x H cells, one byte a cell: a number in a book of ready-made cells of two colours, some of them with a mask."""
import hashlib, multiprocessing, os
import numpy as np
W, H, N = 32, 23, 16                                # the whole view
SIZE = {0: (12, 11), 1: (16, 15)}                   # the first ones are smaller and stay at the ship
FULL = range(3, 9)                                  # nothing of the canyon shows through: it need not be drawn
MASKED, BOOK = 72, 240                              # entries 1..MASKED-1 have a mask; 0 = nothing there
BAYER = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) + .5) / 16


def noise(p, seed):
    """smooth value noise, p (..., 3) -> 0..1"""
    v = np.random.default_rng(seed).random((32, 32, 32)).astype(np.float32); i = np.floor(p).astype(int); f = (p - i).astype(np.float32); f = f * f * (3 - 2 * f); r = 0
    for c in range(8):
        d = [c >> k & 1 for k in range(3)]; w = 1
        for k in range(3): w = w * (f[..., k] if d[k] else 1 - f[..., k])
        r = r + w * v[tuple((i[..., k] + d[k]) & 31 for k in range(3))]
    return r


def fbm(p, seed, n=4): return sum(noise(p * 2 ** k + 7.3 * k, seed + k) * .5 ** (k + 1) for k in range(n)) / (1 - .5 ** n)


def glow(T):
    """colour of gas, T 0..1: dark red, orange, yellow, white"""
    return np.stack([np.clip(T * 2.6, 0, 1), np.clip(T * 2.2 - .62, 0, 1), np.clip(T * 3 - 1.9, 0, 1)], -1) * (.25 + 1.3 * T)[..., None]


def picture(i):
    """-> colour (lines, pixels, 3) premultiplied, cover 0..1"""
    U = 103.; t = i / (N - 1); w, h = W * 8, H * 8; grow = 1 - np.exp(-5.2 * (t + .035)); y, x, z = np.mgrid[0:h, 0:w, 0:48].astype(np.float32); x = (x - w / 2 + .5) / U * (1 if i < 3 else 19 / 24); y = (h / 2 - y - .5) / U - .1 * t; z = (z - 23.5) / 22
    rng = np.random.default_rng(5); D = -np.ones(x.shape, np.float32); fade = np.clip((t - .55) / .45, 0, 1); size = .3 + .85 * grow
    for k in range(17):                                                             # puffs thrown outwards
        d = rng.normal(size=3); d *= (0 if k == 0 else rng.uniform(.45, .95)) / np.linalg.norm(d); r = rng.uniform(.34, .52) * size; c = d * grow; D = np.maximum(D, 1 - np.sqrt((x - c[0]) ** 2 + (y - c[1]) ** 2 + (z - c[2]) ** 2) / r)
    p = np.stack([x, y, z], -1) / size; n = fbm(p * 4.6 + [9, 9 - 1.6 * t, 9], 1, 5); m = fbm(p * 3 + [3, 5, 8 + t], 9, 4)
    dens = np.clip((D + (n - .5) * 2.5 + (.65 if i == 3 else .3 if i in FULL else 0) - fade * (.2 + 1.5 * m)) * 3.2, 0, 1); heat = np.clip(1.42 - 1.75 * t, 0, 2); T = np.clip(heat * (.42 + 1.7 * (n - .5) + .5 * np.clip(D, 0, 1)) + (m - .5) * 1.1 - .25 * t, 0, 1) * (dens > 0)
    a = 1 - np.exp(-dens * 9 / 22 * (1 - .55 * fade)); sh = np.exp(-.07 * np.cumsum(dens, 0) - .035 * np.cumsum(dens, 1)); smoke = (.1 + 1.7 * sh)[..., None] * np.array([1, .97, .92]) * (.1 + 1.1 * m)[..., None]
    c = glow(T) * 1.25 + smoke * np.clip(1 - 2.2 * T, 0, 1)[..., None]; left = np.cumprod(1 - a, 2); left = np.concatenate([np.ones_like(left[..., :1]), left[..., :-1]], 2); rgb = ((left * a)[..., None] * c).sum(2); cover = 1 - np.prod(1 - a, 2)
    X, Y = x[..., 0], y[..., 0] + .1 * t; q = np.zeros(X.shape)
    if i < 3: rr = np.hypot(X, Y); an = np.arctan2(Y, X); q = np.clip([1.5, 1.2, .8][i] - rr / [.3, .5, .8][i] * (1 - .35 * np.abs(np.cos(an * 4 + .5)) ** 9), 0, 1) ** .7      # flash
    rgb = np.maximum(rgb, q[..., None] * np.array([1.2, 1.15, 1.])); cover = np.maximum(cover, q)
    for k in range(40):                                                             # sparks and pieces, with tails
        d = rng.uniform(0, 2 * np.pi); v = rng.uniform(.6, 1.9); life = rng.uniform(.35, .85); s = np.clip(1 - t / life, 0, 1)
        if s <= 0 or not i: continue
        for b in np.linspace(0, .07, 14):
            u = 1 - np.exp(-3.4 * max(t - b, 0)); px = np.cos(d) * v * u * 1.1; py = np.sin(d) * v * u * .95 - .5 * t * t; e = np.hypot(X - px, Y - py) < (.018 if k % 3 else .034) * (1 - b * 8); g = (1 - b * 9) * s; rgb[e] = np.maximum(rgb[e], glow(np.array(.4 + .6 * g))); cover[e] = 1
    if i in FULL: cover = np.ones_like(cover)
    return np.concatenate([np.clip(rgb, 0, 1), cover[..., None]], -1).astype(np.float32)


PAIRS = [(at, np.array(p, float), np.array(q, float)) for at, p, q in (                         # attribute, paper, ink
    (0x47, (0, 0, 0), (1, 1, 1)), (0x07, (0, 0, 0), (.8, .8, .8)), (0x42, (0, 0, 0), (1, 0, 0)), (0x46, (0, 0, 0), (1, 1, 0)), (0x56, (1, 0, 0), (1, 1, 0)), (0x77, (1, 1, 0), (1, 1, 1)), (0x17, (.8, 0, 0), (.8, .8, .8)))]


def cells(im):
    """-> per cell: kind 0 nothing, 1 masked, 2 full; attribute (0 = a spark, the rock keeps its colour); share of ink; cover (H, W, 8, 8)"""
    K = np.zeros((H, W), np.uint8); A = K.copy(); U = np.zeros((H, W, 8, 8), np.float32); C = U.copy(); B = np.tile(BAYER, (2, 2))
    for r in range(H):
        for c in range(W):
            q = im[r * 8:r * 8 + 8, c * 8:c * 8 + 8]; on = q[..., 3] > .15 + .7 * B
            if on.sum() < 2: continue
            full = on.sum() > 50; best = None; rgb = q[..., :3] ** .8; rgb = np.clip(rgb.mean((0, 1)) + (rgb - rgb.mean((0, 1))) * 1.3, 0, 1)
            for at, p, k in PAIRS:
                if at & 0x38 and not full: continue
                u = np.clip(((rgb - p) @ (k - p)) / ((k - p) @ (k - p)), 0, 1); e = (((p + u[..., None] * (k - p) - rgb) ** 2) * [1, 1.6, .7]).sum(-1)[on].mean() + .15 * (u * (1 - u))[on].mean() + (.14 * np.ptp(rgb[on], axis=-1).mean() if at in (0x47, 0x07, 0x17) else 0)      # fire is never grey
                if best is None or e < best[0]: best = e, at, u
            K[r, c] = 2 if full else 1; A[r, c] = best[1]; U[r, c] = best[2]; C[r, c] = 1 if full else q[..., 3]
            if on.sum() <= 22: A[r, c] = 0; U[r, c] = on; C[r, c] = on
    return K, A, U, C


def book(R):
    """-> numbers per picture, the book: attribute, 8 bytes of pixels; masked ones: attribute + 128 (128 alone: the rock keeps its colour), 8 pairs (what stays, pixels)"""
    import tiles
    K, A, U, C = map(np.array, zip(*map(cells, R))); ats = [0] + [p[0] for p in PAIRS]; hot = np.stack([A == a for a in ats], -1) * 4.; no = np.zeros(K.shape, int); o = []; B = np.tile(BAYER, (2, 2)); at = 1
    for kind, n in ((1, MASKED - 1), (2, BOOK - MASKED)):
        s = K == kind; X = np.concatenate([U[s].reshape(-1, 64), C[s].reshape(-1, 64) * (kind == 1), hot[s]], 1).astype(np.float64); k = tiles.cluster(X, np.ones(len(X)), n); no[s] = k + at; at += n
        for j in range(n):
            m = X[k == j].mean(0) if (k == j).any() else np.zeros(X.shape[1]); a = ats[m[128:].argmax()]; u, c = m[:64].reshape(8, 8), m[64:128].reshape(8, 8); u = np.clip(u.mean() + (u - u.mean()) * 1.3, 0, 1); px = u > B
            if kind == 2: o.append(bytes((a,)) + np.packbits(px, 1)[:, 0].tobytes()); continue
            on = c > .15 + .7 * B
            if a: keep = ~on; px &= on; a |= 128
            else: on = c > .5; px = on; e = np.pad(on, 1); keep = ~(e | np.roll(e, 1, 0) | np.roll(e, -1, 0) | np.roll(e, 1, 1) | np.roll(e, -1, 1))[1:-1, 1:-1]          # a dark rim sets a spark off
            o.append(bytes((a or 128,)) + np.stack([np.packbits(keep, 1)[:, 0], np.packbits(px, 1)[:, 0]], 1).tobytes())
    return no.astype(np.uint8), o


def pictures():
    f = f'build/cache/boom-{hashlib.md5(open(__file__).read().split("PAIRS =")[0].encode()).hexdigest()[:12]}.npy'
    if os.path.exists(f): return np.load(f)
    os.makedirs('build/cache', exist_ok=True)
    with multiprocessing.Pool(max(1, min(4, (os.cpu_count() or 2) - 2))) as pool: r = np.array(pool.map(picture, range(N), 1))
    for g in os.listdir('build/cache'):
        if g.startswith('boom-'): os.remove('build/cache/' + g)
    np.save(f, r); return r


KEEP = 14                                           # the last wisps are not worth the room


def pack(rows=H):
    """-> book with masks, book without, pictures: db columns, rows, numbers; 0 is followed by how many cells are empty, row by row"""
    import tiles
    no, o = book(pictures()[:KEEP]); q = []
    for i, m in enumerate(no): w, h = SIZE.get(i, (W, rows)); q.append(bytes((w, h)) + b''.join(tiles.short(l) for l in m[(H - h) // 2:(H - h) // 2 + h, (W - w) // 2:(W - w) // 2 + w]))
    assert all((no[i] > 0).all() for i in FULL); return b''.join(o[:MASKED - 1]), b''.join(o[MASKED - 1:]), q


SMALL = 5                                           # pictures of a pod's end: flash, fire, fire, embers, smoke


def small(k, w, h):
    """a pod's end, the same gas in w x h pixels of one colour -> what covers, ink"""
    S = 6; t = (.0, .16, .36, .62, .9)[k]; grow = (.5, .78, 1., 1.05, 1.05)[k]; y, x, z = np.mgrid[0:h * S, 0:w * S, 0:24].astype(np.float32); x = ((x + .5) / S / w * 2 - 1) * 1.04; y = (1 - (y + .5) / S / h * 2) * 1.04; z = (z - 11.5) / 11; rng = np.random.default_rng(4); D = 1 - np.sqrt(x * x + y * y + z * z) / (.62 * grow); X, Y = x[..., 0], y[..., 0]
    for j in range(9):                                                              # puffs all round, so that it stays a ball
        q = j * 2 * np.pi / 9 + rng.uniform(-.2, .2); d = rng.uniform(.5, .66) * grow; r = rng.uniform(.26, .42) * grow; D = np.maximum(D, 1 - np.sqrt((x - np.cos(q) * d) ** 2 + (y - np.sin(q) * d) ** 2 + (z - rng.uniform(0, .4)) ** 2) / r)
    p = np.stack([x, y, z], -1); n = fbm(p * 3.4 + [9, 9 - t, 9], 1, 3); m = fbm(p * 3 + [3, 5, 8 + t], 9, 2)
    dens = np.clip((D + (n - .5) * 1.1 - max(0, t - .3) * 2.6 * (m - .25)) * 5, 0, 1); T = np.clip((1.5 - 1.1 * t) * (.4 + 2.6 * (n - .5) + .45 * np.clip(D, 0, 1)), 0, 1); a = 1 - np.exp(-dens * .7)
    left = np.cumprod(1 - a, 2); left = np.concatenate([np.ones_like(left[..., :1]), left[..., :-1]], 2); q = (left * a * T).sum(2); cover = 1 - np.prod(1 - a, 2); R, A = np.hypot(X, Y), np.arctan2(Y, X)
    if k == 0: cover = q = (R < .3 + .62 * np.abs(np.cos(A * 4 + .5)) ** 5 * (.75 + .25 * np.cos(A * 2))).astype(float)      # flash
    f = lambda v: v.reshape(h, S, w, S).mean((1, 3)); q, cover = f(q), f(cover); on = cover > .45; lo, hi = np.percentile(q[on], (12, 70)); u = np.clip((q - lo) / (hi - lo + 1e-6), 0, 1) * (1, 1.1, 1., .85, .6)[k]
    ink = on & ((u > .1 + .8 * np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w]) if k else on)
    for j in range(7 if k in (2, 3) and w > 8 else 0):                              # sparks
        q = j * 2 * np.pi / 7 + .3; d = rng.uniform(.74, .95) + .06 * (k - 2); r, c = int((1 - np.sin(q) * d) * h / 2), int((1 + np.cos(q) * d) * w / 2); ink[min(max(r, 0), h - 1), min(max(c, 0), w - 2):][:2] = 1
    e = np.pad(ink, 1); return on | ink | e[2:, 1:-1] | e[:-2, 1:-1] | e[1:-1, 2:] | e[1:-1, :-2], ink            # a dark rim


if __name__ == '__main__':
    from PIL import Image
    R = pictures()[:KEEP]; no, o = book(R); o = [None] + o; z = []; at = {0: (0, .8), **{a: (p, k) for a, p, k in PAIRS}}
    for q, n in zip(R, no):
        v = np.zeros((H * 8, W * 8, 3)) + [0, .25, .3]
        for r in range(H):
            for c in range(W):
                if not n[r, c]: continue
                e = o[n[r, c]]; p, k = at[e[0] & 127]; b = np.frombuffer(e[1:], np.uint8); f = lambda b: np.unpackbits(b[:, None], axis=1)[..., None]; s = v[r * 8:r * 8 + 8, c * 8:c * 8 + 8]
                if len(b) == 8: s[:] = np.where(f(b), k, p)
                else: s[:] = np.where(f(b[::2]), s, np.where(f(b[1::2]), k, p))
        z.append(v)
    R, rows = [q[..., :3] for q in R], []
    while len(z) % 4: z.append(z[0] * 0); R.append(R[0] * 0)
    for i in range(0, len(z), 4): rows += [np.hstack(R[i:i + 4] + z[i:i + 4])]
    im = np.vstack(rows); Image.fromarray((np.clip(im, 0, 1) * 255).astype(np.uint8)).save('build/boom.png'); print([len(q) for q in pack()[:2]], sum(map(len, pack()[2])))
