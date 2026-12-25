#!/usr/bin/env python3
"""The way in: cruise loop, FIRE, dive, handover to the game. Checks speed, that the last picture leads into the first of the game. Writes build/intro.png."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import numpy as np, canyon, zx
m = zx.ZX('build/glasscut.sna'); m.press(); s = m.sym; shots = []; late = []; got = {}
for _ in range(12): m.until('fly')
for _ in range(8): m.until('fly'); late.append(m.pk('late'))
shots.append(m.ram_pic()); m.press('SPACE'); m.until('new_game'); m.press(); got['at the seam'] = m.pk('title.n') == 7; cells = lambda: m.bank[2][s['MAPBUF'] - 0x8000:][:19 * 32].reshape(19, 32)[:, :20].copy()
for k in range(canyon.DIVE):
    m.until('fly'); late.append(m.pk('late')); shots.append(m.ram_pic())
m.until('play'); last = cells(); got['still'] = m.pk('phase') == 0 and m.pk('vpair') == 0 and m.pk('way') & 3 == 0 and m.pk('passed') == 0; got['map full'] = any(m.pk(s['way'] + k) for k in range(6, 11))
m.until('update'); shots.append(m.ram_pic()); m.until('paint'); first = cells(); got['panx pany'] = (m.pk('panx'), m.pk('pany')) == (4, 2)
m.until('update'); m.until('update'); shots.append(m.ram_pic())
print('frames per picture', late, 'cells alike', round(float((last == first).mean()), 2)); got['speed'] = max(late) <= 4 and np.mean(late) < 3.3
pick = shots[:1] + shots[2:-2:2] + shots[-2:]; zx.sheet(pick, 'build/intro.png', 4, 1); zx.sheet([shots[0], shots[10], shots[21], shots[-1]], 'build/zoom.png', 2, 2); print(got); print('PASS' if all(got.values()) else 'FAIL'); sys.exit(not all(got.values()))
