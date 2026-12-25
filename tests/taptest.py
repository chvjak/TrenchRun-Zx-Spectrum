#!/usr/bin/env python3
"""Loads build/glasscut.tap, or with "opening" build/opening.tap (film, then the game), through the real 128K ROM (LOAD "" in 48 BASIC, tape trap at $0556; ROM path: env ZXROM), checks every block, then flies."""
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import zx


def sym(m, name):
    for l in open(f'build/{name}.sym'):
        n, _, v = l.partition(': EQU ')
        if v: m.sym[n] = int(v, 16)


def main(name):
    m = zx.ZX(); d = open(f'build/{name}.tap', 'rb').read(); blocks = []; o = 0
    while o < len(d): n = d[o] | d[o + 1] << 8; blocks.append(d[o + 2:o + 2 + n]); o += 2 + n
    m.r8('p7ffd', 0x10); m.r16('PC', 0); m.l.reset(); m.run(150)
    for k in (['J'], ['SYM', 'P'], ['SYM', 'P'], ['ENTER']):
        m.press(*k)
        if k != ['ENTER']: m.run(5); m.press(); m.run(12)
    for k, b in enumerate(blocks):
        if name == 'opening' and k == 11: sym(m, 'opening'); m.until('film', 600); m.press(); m.run(200); print('film at picture', m.pk('pic')); m.press('SPACE'); m.run(20); m.press()       # cut it short
        m.until(0x0556, 3000); m.press(); a, n = m.r16('IX'), m.r8('D') << 8 | m.r8('E'); ok = b[0] == m.r8('A') and n == len(b) - 2
        print(f'block {b[0]:3} to {a:04X} len {n:5}', 'ok' if ok else 'MISMATCH')
        if not ok: return False
        for i in range(n): m.poke(a + i, b[1 + i])
        sp = m.r16('SP'); m.r16('PC', m.pk16(sp)); m.r16('SP', sp + 2); m.r8('F', 1); m.r16('IX', a + n); m.r8('D', 0); m.r8('E', 0)
    sym(m, 'glasscut'); m.press()
    m.until('title', 600); m.run(60); m.press('SPACE'); m.until('play'); m.press('SPACE', 'P'); m.run(300); zx.save(m.ram_pic(), 'build/tap.png'); return m.pk16('pos') > 50


if __name__ == '__main__': r = main(sys.argv[1] if len(sys.argv) > 1 else 'glasscut'); print('PASS' if r else 'FAIL'); sys.exit(not r)
