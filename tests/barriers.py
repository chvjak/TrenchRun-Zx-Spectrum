#!/usr/bin/env python3
"""Every kind of barrier: flying into it costs hull, flying through its gap does not; how often they and pods turn up. Writes build/barriers.png."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import zx
sg = lambda v: v - 256 if v > 127 else v; ok = True; shots = []


def fly(b, x, y, pics=()):
    """past barrier b with the ship held at x, y -> hull lost"""
    m = zx.ZX('build/glasscut.sna'); m.press('SPACE'); m.until('play'); m.press(); s = m.sym; kind = 1 if b > 4 else 0; m.until('update'); lost = 0
    for k, w in enumerate((kind, kind | b << 2, kind, kind, kind)): m.poke(s['way'] + k, w)
    for a in [s['obj_tab'] + 8 * k for k in range(8)] + [s['far_tab'] + 8 * k for k in range(5)]: m.poke(a, 0)      # no pods: only the barrier may cost hull
    m.poke('phase', 0); m.poke('vpair', 3 if kind else 0)
    for _ in range(28):
        m.poke('gap', 255); m.poke('hull', s['HULL']); m.poke(s['shipx'] + 1, x); m.poke(s['shipy'] + 1, y); m.until('update'); lost += s['HULL'] - m.pk('hull')
        if m.pk('bar_k') in pics and m.pk('bar_b') == b: shots.append(m.completed_pic())
    return lost


m = zx.ZX('build/glasscut.sna'); assert {k: m.sym[k] for k in ('S_WIDE', 'S_NARROW')} == {'S_WIDE': 0, 'S_NARROW': 1}
boxes = [[sg(m.pk(m.sym['BAR_BOX'] + b * 4 + i)) for i in range(4)] for b in range(6)]
for b, (x0, x1, y0, y1) in enumerate(boxes, 1):
    if x1 - x0 > 100: into, gap = (0, max(18, min(78, (y0 + y1) // 2))), (0, y1 + 5 if y0 < 10 else y0 - 5)
    else: into, gap = ((x0 + x1) // 2 // 2, 40), ((x1 + 8 if x0 < -50 else x0 - 8), 40)
    hit, free = fly(b, *into), fly(b, *gap, (14, 8, 4)); good = hit == 2 and free == 0; ok &= good; print('barrier', b, 'box', (x0, x1, y0, y1), 'into', into, hit, 'gap', gap, free, 'ok' if good else 'BAD')
m = zx.ZX('build/glasscut.sna'); m.press('SPACE'); m.until('play'); m.press(); bars = []; pods = 0; head = m.pk('head'); n = 1000
for _ in range(n):
    m.until('update'); m.poke('hull', m.sym['HULL']); m.poke('passed', 0); b = m.pk('bar_b'); k = m.pk('bar_k')
    if b and k == 3: bars.append(b)
    pods += m.pk('head') != head; head = m.pk('head')
print('in', n, 'pictures of sector 1:', len(bars), 'barriers', bars, pods, 'pods'); zx.sheet(shots, 'build/barriers.png', 3, 2); print('PASS' if ok else 'FAIL'); sys.exit(not ok)
