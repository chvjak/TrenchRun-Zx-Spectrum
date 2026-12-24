#!/usr/bin/env python3
"""T-states per routine and picture, averaged while the autopilot plays.  prof.py [pictures]"""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path[:0] = ['tools', 'tests']
import ctypes as C, zx, shots
m = zx.ZX('build/glasscut.sna'); m.press('SPACE'); m.until('play'); n = int(sys.argv[1]) if len(sys.argv) > 1 else 200
for k in range(n + 60):
    m.until('update'); shots.pilot(m)
    if k == 60: m.prof[:] = 0; C.c_int.in_dll(m.l, 'profon').value = 1
names = 'update edges wall_tex floor_tex walls middle colours lights draw_all draw_spr draw_ship draw_beam draw_bolt hud_step isr flip'.split()
marks = sorted((v, k) for k, v in m.sym.items() if '.' not in k and 0x8000 <= v < 0xBE00); t = {}
for q, (a, k) in enumerate(marks): e = marks[q + 1][0] if q + 1 < len(marks) else 0xBE00; t[k] = m.prof[a:e].sum() / n
for k, v in sorted(t.items(), key=lambda q: -q[1])[:32]: print(f'{k:12s} {v:8.0f}')
print('busy', round(sum(v for k, v in t.items() if k != 'flip')))
if len(sys.argv) > 2:                                   # one routine, label by label
    a = m.sym[sys.argv[2]]; l = sorted((v, k) for k, v in m.sym.items() if v >= a and k.startswith(sys.argv[2])); e = next(v for v, _ in marks if v > a)
    for q, (v, k) in enumerate(l):
        if v < e: print(f'{k:24s} {m.prof[v:l[q + 1][0] if q + 1 < len(l) else e].sum() / n:8.0f}')
