#!/usr/bin/env python3
"""Compare every playable view at all four corners and centre, then check both HUD pages."""
import os
import sys
from pathlib import Path
import numpy as np

os.chdir(Path(__file__).resolve().parents[1])
sys.path.insert(0, 'tools')
import canyon, panel, tiles, zx


def start():
    m = zx.ZX('build/glasscut.sna')
    m.press('SPACE')
    m.until('play')
    m.press()
    return m


def windows():
    m = start()
    maps = tiles.encode()[0]
    offset = m.sym['MAPBUF'] - 0x8000
    cells = m.bank[2][offset:offset + 576].reshape(18, 32)
    assert (m.sym['VCOLS'], m.sym['CROWS']) == (32, 18)
    count = 0
    for v in range(6 * canyon.VIEWS):
        for x, y in ((0, 0), (4, 0), (2, 2), (0, 4), (4, 4)):
            m.until('window')
            m.poke('hull', m.sym['HULL'])
            m.poke('vpair', v // canyon.VIEWS)
            m.poke('phase', v % canyon.VIEWS)
            m.poke('panx', x)
            m.poke('pany', y)
            m.until('barrier_cells')
            np.testing.assert_array_equal(cells, maps[v, y:y+18, x:x+32],
                                          err_msg=f'view {v} at {x},{y}')
            count += 1
    print(count, 'windows match encoder')


def hud():
    m = start()
    # Keep real obstacles and scoring out of the 34-page HUD sweep.
    for i in range(m.sym['WAY_N']):
        m.poke(m.sym['way'] + i, 0)
    for table, count in (('obj_tab','NOBJ'), ('far_tab','NFAR')):
        for i in range(m.sym[count]):
            m.poke(m.sym[table] + 8*i, 0)
    m.poke('gap', 255)
    console, attrs = panel.console()
    numbers = panel.digits()

    y = np.arange(144, 192)[:, None]
    offsets = (y & 192)*32 + (y & 7)*256 + (y & 56)*4 + np.arange(32)
    sides = np.r_[:10, 22:32]

    def read_panel(bank):
        return m.bank[bank, offsets], m.bank[bank, 6144 + 18*32:6912].reshape(6, 32)

    for hull in range(m.sym['HULL'], -1, -1):
        score = (m.sym['HULL'] - hull) * 561
        want = console.copy()
        want[16:32, 23:31] = np.hstack([numbers[int(c)] for c in f'{score:04}'])
        colours = attrs.copy()
        colours[2:4, 1:9] = 0
        fill = 0x45 if hull > 4 else 0x42
        colours[2, 1:1+hull//2] = fill
        colours[3, 1:1+(hull+1)//2] = fill
        if hull == m.sym['HULL']:
            fresh = want.copy()
            fresh[8:40, 10:22] = panel.scope('WW', 0)
        m.until('hud_step')
        m.poke('hull', hull)
        m.poke16('score', score)
        m.poke('dirty', 2)
        for page in range(2):
            m.until('flip')
            assert m.pk('dirty') == 1 - page
        for bank in (5, 7):
            pixels, attr = read_panel(bank)
            np.testing.assert_array_equal(pixels[:, sides], want[:, sides])
            np.testing.assert_array_equal(attr[:, sides], colours[:, sides])
    print('Both HUD pages match console, hull and digits at all 17 half levels')
    # Restart from the empty hull and a nonzero score. Both displays should
    # already show the fresh ship by the end of the dive.
    m.poke('over', 77)
    m.until('title')
    m.press('SPACE')
    m.until('play')
    for bank in (5, 7):
        pixels, attr = read_panel(bank)
        np.testing.assert_array_equal(pixels, fresh)
        np.testing.assert_array_equal(attr, attrs)
    print('Fresh HUD on restart')


if __name__ == '__main__':
    windows()
    hud()
    print('PASS')
