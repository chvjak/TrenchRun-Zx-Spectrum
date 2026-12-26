#!/usr/bin/env python3
"""Check both title pages and the AY register output of both snapshots."""
import os
import sys
from pathlib import Path
import numpy as np

os.chdir(Path(__file__).resolve().parents[1])
sys.path.insert(0, 'tools')
import gen, score, titles, zx


def logo(m, row):
    logo = Path('gen/logo.bin').read_bytes()
    assert logo in [titles.data(k) for k in titles.STYLES]
    y = np.arange(row*8, row*8+16)[:, None]
    pixels = (y & 192)*32 + (y & 7)*256 + (y & 56)*4 + np.arange(32)
    attr = 6144 + row*32
    for bank in (5, 7):
        assert m.bank[bank, pixels].tobytes() + m.bank[bank, attr:attr+64].tobytes() == logo


def fighter_match():
    """Compare actual ink in the film hold and the first gameplay cruise."""
    film = zx.ZX('build/opening.sna')
    film.until('film.hold', 800)
    end = film.completed_pic()
    game = zx.ZX('build/glasscut.sna')
    game.until('fly')
    game.until('fly')
    cruise = game.completed_pic()
    mask, ink = gen.ship(0)
    y = gen.FLY_Y + gen.flight(0)//4
    for image in (end, cruise):
        pixels = image[y-13:y+13, 100:156].any(axis=2)
        np.testing.assert_array_equal(pixels[mask], ink[mask])
    zx.sheet([im[y-36:y+36, 60:196] for im in (end,cruise)], 'build/fighter.png', 2, 4)
    print('Opening and cruise match all', mask.sum(), 'opaque fighter pixels')


def sound(m, film=False):
    ticks = m.sym['ROW_TICKS']
    assert ticks == 5
    style = 'march' if 'DEFINE MARCH' in Path('gen/cue.inc').read_text() else 'dark'
    _, drums, order = score.SCORES[style][int(film)]
    bars = []
    m.until('music_tick')
    for bar in order[:3]:
        for row, hit in enumerate(drums[bar.split()[2]]):
            for tick in range(ticks):
                m.until('music_tick')
                assert m.pk('m_row') == row and m.pk('m_tempo') == ticks-tick
                if tick == 0 and hit != '.':
                    assert m.pk('m_drum') == 4 + '.ksh'.index(hit)
                bars.append(bytes(m.ay[:11]))
    assert len({r[:2] for r in bars if r[8]}) >= 3
    assert len({r[2:4] for r in bars if r[9]}) >= 3
    assert all(max(r[8:]) <= 15 for r in bars)


if __name__ == '__main__':
    fighter_match()
    film = zx.ZX('build/opening.sna')
    sound(film, film=True)
    film.until('film.hold', 700)
    logo(film, 21)
    game = zx.ZX('build/glasscut.sna')
    sound(game)
    game.until('fly')
    logo(game, 2)
    for effect, duration in [(1,8), (2,22), (3,12), (4,15)]:
        game.until('music_tick')
        game.poke('sfx', effect)
        game.poke('sfx_t', 0)
        regs = []
        for _ in range(duration+1):
            game.until('music_tick')
            regs.append(bytes(game.ay[:11]))
        assert game.pk('sfx') == 0
        assert len({r[4:6] for r in regs[:-1]}) >= 2
        assert all(r[8] <= 15 and r[9] <= 15 and r[10] <= 15 for r in regs)
        if effect in (1,2,3):
            assert all(not r[7] & 32 for r in regs[:-1])
    print('Both title pages, film and flight music and four sound effects PASS')
