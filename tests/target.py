#!/usr/bin/env python3
"""The target box: starts as large as the view, closes in on the nearest pod in sight, holds it, goes when the pod is hit or passed. Writes build/target.png."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path[:0] = ['tools', 'tests']
import zx, shots
m = zx.ZX('build/glasscut.sna'); s = m.sym; m.press('SPACE'); m.until('play'); m.press(); pics = []; log = []; locks = 0; bad = []
for n in range(420):
    m.until('update'); m.poke('hull', m.sym['HULL']); (shots.pilot if n < 200 else lambda m: m.press())(m)                  # later it holds its fire: the box stays until the pod is passed
    m.until('target'); seen = m.pk('tg_id'); x, y, size = m.pk('tg_x'), m.pk('tg_y'), m.pk('tg_s') // 8; m.until('hud_step')
    k = m.pk('tg_k') if seen else -1; pics.append(m.completed_pic()); log.append((seen, k))
    if not seen: continue
    pod = next(a for a in (s['obj_tab'] + 8 * i for i in range(8)) if a & 255 | 1 == seen); box = [m.pk('target.' + q) for q in ('x0', 'x1', 'y0', 'y1')]; w, h = ((23, 20), (19, 16), (15, 13), (11, 10), (8, 8), (6, 6))[size]
    if not 1 <= m.pk(pod) <= 3: bad.append((n, 'not a pod'))
    fresh = n and log[n - 1][0] != seen
    if fresh and (box[0] > 2 or box[1] < 253 or box[2] > 2 or box[3] < s['VH'] - 3): bad.append((n, 'does not start at the edges', box))
    if n and k == 9 and log[n - 1] == (seen, 9):
        locks += 1
        if box != [max(0, x - w), min(255, x + w), max(0, y - h), min(s['VH'] - 1, y + h)]: bad.append((n, 'off the pod', box, x, y))
starts = [n for n in range(1, len(log)) if log[n][0] and log[n][0] != log[n - 1][0]]; ends = [n for n in range(1, len(log)) if log[n - 1][0] and not log[n][0]]
zx.sheet([pics[min(n + k, len(pics) - 1)] for n in starts[1:4] for k in (0, 2, 4, 9)], 'build/target.png', 4, 2); print('boxes', len(starts), 'locked pictures', locks, 'gone', len(ends), 'wrong', bad[:5])
ok = not bad and len(starts) > 3 and locks > 20 and len(ends) > 2; print('PASS' if ok else 'FAIL'); sys.exit(not ok)
