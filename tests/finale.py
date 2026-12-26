#!/usr/bin/env python3
"""Fly the final approach with and without a shot. Check the escape, miss and restart."""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
sys.path.insert(0, 'tools')
import zx


def approach(x, y, fire):
    m = zx.ZX('build/glasscut.sna')
    s = m.sym
    m.press('SPACE')
    m.until('play')
    m.until('update')
    # Start just before the vent enters the queue, with a clear approach.
    for tab, count in (('obj_tab', 'NOBJ'), ('far_tab', 'NFAR')):
        for k in range(s[count]):
            m.poke(s[tab] + 8 * k, 0)
    for k in range(s['WAY_N']):
        m.poke(s['way'] + k, s['S_WIDE'])
    m.poke('sector', s['SECTORS'])
    m.poke('passed', s['SECTOR_LEN'] - 7)
    m.poke('phase', s['VIEWS'] - 1)
    m.poke16('shipx', x * 256)
    m.poke16('shipy', y * 256)
    m.press(*(['SPACE'] if fire else []))
    pictures = []
    warned = seen = locked = False
    for _ in range(100):
        m.until('update')
        warned |= m.pk16('msg_ptr') == s['txt_attack']
        seen |= any(m.pk(s['obj_tab'] + 8 * i) == s['VENT_ID'] for i in range(s['NOBJ']))
        locked |= m.pk('tg_k') == s['TG_STEPS']
        pictures.append(m.completed_pic())
        if m.pk('over'):
            break
    hit = fire and abs(x) < 12 and y < 26
    print((x, y, fire), 'pictures', len(pictures), 'warned', warned, 'seen', seen,
          'locked', locked, 'breach', m.pk('breach'), 'kills', m.pk16('kills'))
    assert warned and seen and locked and m.pk('over') and not m.pk('lost')
    assert m.pk('breach') == m.pk16('kills') == int(hit)
    assert m.pk16('msg_ptr') == s['txt_won' if hit else 'txt_miss']
    assert m.pk('hull') == s['HULL'] and m.pk('passed') == s['SECTOR_LEN']
    m.press()
    for _ in range(20):
        m.until('update')
        pictures.append(m.completed_pic())
    if hit:
        assert m.pk('panx') == 2 and m.pk('pany') == 2 and not m.pk('full')
    m.until('title', 600)
    m.press('SPACE')
    m.until('play', 600)
    assert not any(m.pk(k) for k in ('breach', 'lost', 'over', 'passed', 'full'))
    return pictures


if __name__ == '__main__':
    win = approach(0, 14, True)
    miss = approach(0, 14, False)
    approach(12, 14, True)
    approach(0, 26, True)
    zx.sheet([win[k] for k in (48, 61, 70, -21, -19, -16, -12, -1)] +
             [miss[k] for k in (72, 78, 82, -1)], 'build/finale.png', 4, 1)
    print('PASS')
