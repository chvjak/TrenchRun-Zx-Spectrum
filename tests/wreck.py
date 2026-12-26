#!/usr/bin/env python3
"""The end of the ship in the middle, at both walls, high and low: every cell of the explosion is right, tiles, tables and code stay intact. Writes build/wreck.png."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import numpy as np, boom, zx


def exact():
    """every cell of the first twelve pictures against the book: tiles are read with POP while interrupts run"""
    m = zx.ZX('build/glasscut.sna'); m.press('SPACE'); m.until('play'); m.press(); s = m.sym; bad = 0
    for _ in range(12): m.until('update'); m.poke('hull', s['HULL'])
    m.poke('lost', 1); m.poke('over', 1); cell = lambda b, r, c: (int(b[6144 + (r + s['VROW']) * 32 + c]), bytes(int(b[((r + s['VROW']) & 24) << 8 | ((r + s['VROW']) & 7) << 5 | c | k << 8]) for k in range(8)))
    for k in range(12):
        m.until('wreck'); b = m.bank[7 if m.pk('scr_or') else 5]; w, h = boom.SIZE.get(k, (boom.W, s['CROWS']))
        for r in range(h):
            m.until('wreck.cells'); old = b[:6912].copy(); col, row, p, want = m.pk('wreck.col'), m.r16('IY') >> 8, s['MAPBUF'] + 2, []
            for c in range(w):
                a, (oa, op) = m.pk(p), cell(old, row, col + c); d = [m.pk(p + 1 + i) for i in range(16)]
                if not a: want.append((oa, op)); p += 1
                elif a & 128: want.append((a & 127 or oa, bytes(op[i] & d[i * 2] | d[i * 2 + 1] for i in range(8)))); p += 17
                else: want.append((a, bytes(d[:8]))); p += 9
            m.until(s['wreck.sp'] - 1); bad += sum(cell(b, row, col + c) != want[c] for c in range(w))
    print('cells drawn wrong', bad); return not bad


shots = []; ok = exact()
for x, y in ((0, 48), (-44, 82), (44, 14)):
    m = zx.ZX('build/glasscut.sna'); m.press('SPACE'); m.until('play'); m.press(); s = m.sym
    for _ in range(12): m.until('update'); m.poke('hull', s['HULL'])
    tile = lambda b, t, o: m.bank[b][s[t] - o:][:4096].copy(); keep = lambda: (tile(2, 'TILES', 0x8000), tile(5, 'TWINS', 0x4000), m.bank[2][3:s['setbank'] - 0x8000].copy(), m.bank[2][s['TABLES'] - 0x8000:s['MAPBUF'] - 0x8000].copy()); a = keep(); late = []
    m.poke('hull', 1); m.poke(s['shipx'] + 1, x & 255); m.poke(s['shipy'] + 1, y); m.poke('vx', 0); m.poke('vy', 0)
    m.poke('lost', 1); m.poke('over', 1); m.poke('msg_t', 255); m.poke('msg_ptr', s['txt_over'] & 255); m.poke(s['msg_ptr'] + 1, s['txt_over'] >> 8)                                                 # what damage does; tests/limits.py loses the ship for real
    for k in range(26):
        m.until('hud_step'); late.append(m.pk('late')); m.until('flip'); m.until('update')
        if x == 0 and k < 24 or k in (3, 7): shots.append(m.completed_pic())
    # Transparent fire draws both the full-width canyon and the blast.
    good = all((p == q).all() for p, q in zip(a, keep())) and max(late) <= 11 and max(late[4:10]) <= 8; ok &= good; print((x, y), 'frames per picture', late, [bool((p == q).all()) for p, q in zip(a, keep())], 'ok' if good else 'BAD')
    m.until('title', 1500)
zx.sheet(shots[:24], 'build/wreck.png', 4, 1); zx.sheet([shots[k] for k in (2, 5, 21, 22)], 'build/zoom.png', 2, 2); print('PASS' if ok else 'FAIL'); sys.exit(not ok)
