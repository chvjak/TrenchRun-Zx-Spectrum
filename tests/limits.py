#!/usr/bin/env python3
"""Flight limits in all four directions, losing the ship, the return to the title, a second game."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import zx
m = zx.ZX('build/glasscut.sna'); m.press('SPACE'); m.until('play'); s = m.sym; got = {}; n = s['setbank'] - 0x8000; code = m.bank[2][3:n].copy()
for k, v, w in (('P', 'shipx', 44), ('O', 'shipx', 212), ('Q', 'shipy', 82), ('A', 'shipy', 14)):
    m.press(k)
    hit = False
    for _ in range(110): m.until('update'); m.poke('hull', s['HULL']); hit |= m.pk(s[v] + 1) == w         # narrow sections squeeze the ship on the way
    got[k] = hit
m.press()
m.poke('hull', 1)
for _ in range(1500):
    m.until('update')
    if m.pk('lost'): break
got['lost'] = m.pk('lost') == 1; m.run(20); zx.save(m.ram_pic(), 'build/over.png'); m.until('title', 1500); got['title'] = True
m.press('SPACE'); m.until('play', 600); m.until('update'); m.until('update'); got['again'] = m.pk('hull') == s['HULL'] and m.pk('over') == 0; got['code intact'] = (m.bank[2][3:n] == code).all()
print(got); ok = all(got.values()); print('PASS' if ok else 'FAIL'); sys.exit(not ok)
