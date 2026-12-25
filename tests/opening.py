#!/usr/bin/env python3
"""The opening film: speed, every picture against what the encoder meant, tiles intact, then fire starts it again. Writes build/opening.png."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import numpy as np, opening, zx
m = zx.ZX('build/opening.sna'); m.press(); s = m.sym; r = opening.encode(); late = []; shots = []; bad = 0; n = 0; got = {}; tiles = lambda: m.bank[2][s['TILES'] - 0x8000:][:2560].reshape(256, 10)[:, :8].copy()
for lib, pics, T, *_ in r:
    want = np.frombuffer(lib[256:], np.uint8).reshape(256, 8)
    for t in T:
        m.until('caption'); late.append(m.pk('late')); q = m.ram_pic(); bad += (q[24:168] != opening.picture(lib, t)).any(); shots.append(q) if n % 14 == 0 or n == opening.TOTAL - 1 else None; n += 1
    bad += (tiles() != want).any()
got['pictures right'] = bad == 0; got['speed'] = max(late[1:]) <= 4 and np.mean(late[1:]) < 3.15; print('pictures', n, 'frames per picture: mean %.2f' % np.mean(late[1:]), {k: late.count(k) for k in sorted(set(late))}, 'wrong', bad)
m.until('film.w', 300); m.run(5); shots.append(m.pic()); m.press('SPACE'); m.run(5); m.press(); m.until('film', 60); got['again'] = True
for _ in range(9): m.until('caption')
m.press('SPACE'); m.until('film.out', 20); got['fire skips'] = True
zx.sheet(shots, 'build/opening.png', 4, 1); print(got); print('PASS' if all(got.values()) else 'FAIL'); sys.exit(not all(got.values()))
