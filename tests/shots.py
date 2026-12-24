#!/usr/bin/env python3
"""Plays with a simple autopilot; prints picture rate and checks; writes build/play.png."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import numpy as np, zx
sg = lambda v: v - 256 if v > 127 else v


def pilot(m):
    """fly at the height and side of the next pod, dodge girders, keep shooting"""
    s = m.sym; objs = [(m.pk(a + 3), m.pk(a), sg(m.pk(a + 1)), m.pk(a + 2)) for a in (s['obj_tab'] + 8 * k for k in range(8)) if m.pk(a)]
    x, y = sg(m.pk(s['shipx'] + 1)), m.pk(s['shipy'] + 1); tx, ty = x, y
    pods = [o for o in sorted(objs) if o[1] <= 3 and o[0] > 25]; beams = [o for o in sorted(objs) if o[1] == 4 and o[0] < 90]
    if pods: tx, ty = pods[0][2], pods[0][3]
    if beams and abs(ty - beams[0][3]) < 21: ty = beams[0][3] + (24 if beams[0][3] < 50 else -24)
    k = ['SPACE'] + (['P'] if tx > x + 5 else ['O'] if tx < x - 5 else []) + (['Q'] if ty > y + 4 else ['A'] if ty < y - 4 else []); m.press(*k)


def main():
    m = zx.ZX('build/glasscut.sna'); m.press(); shots = []
    for _ in range(60): m.until('step')
    m.run(2); shots.append(m.pic()); m.press('SPACE'); m.until('play'); m.press(); late = []; seen = {'x': set(), 'y': set(), 'w': set()}; n = 0; T = [m.sym['TILES'] - 0x8000, m.sym['TWINS'] - 0x4000]; tiles = lambda: np.concatenate([m.bank[b][o:o + 5120].reshape(512, 10)[:, :8] for b, o in zip((2, 5), T)]).copy(); guard = tiles(); last = m.now; sector = 1
    hits = 0
    while n < 1500 and not m.pk('over'):
        m.until('update'); hits += 8 - m.pk('hull'); m.poke('hull', 8); pilot(m)                  # it does not dodge shots: repair it, count the damage
        late.append((m.now - last) / 70908); last = m.now; n += 1
        seen['x'].add(sg(m.pk(m.sym['shipx'] + 1))); seen['y'].add(m.pk(m.sym['shipy'] + 1))
        seen['w'].add(m.pk('vpair'))
        if n in (30, 66, 91, 133, 171, 200, 260, 301, 330, 377, 400) or m.pk('border') == 7 and len(shots) < 12: shots.append(m.ram_pic())
    late = np.array(late[2:]); print('pictures', n, 'sector', m.pk('sector'), 'damage', hits, 'kills', m.pk16('kills'), 'score', m.pk16('score'))
    print('frames per picture: mean %.2f' % late.mean(), 'share at 25 fps %.1f%%' % (100 * (late < 2.5).mean()), 'worst %.1f' % late.max())
    print('distribution', {k: int((late.round() == k).sum()) for k in range(2, 8)}); print('ship x', min(seen['x']), max(seen['x']), 'y', min(seen['y']), max(seen['y'])); zx.sheet(shots[:12], 'build/play.png', 3, 2)
    clean = (tiles() == guard).all(); kinds = len(seen['w']); print('tiles intact', clean, 'section pairs seen', kinds)
    ok = clean and kinds == 7 and m.pk16('kills') > 20 and late.mean() < 3.3 and max(seen['x']) > 35 and min(seen['x']) < -35; print('PASS' if ok else 'FAIL'); return ok


if __name__ == '__main__': sys.exit(not main())
