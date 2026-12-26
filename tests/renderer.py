#!/usr/bin/env python3
"""Compare the scanned video, completed pages and an uncached render of the run."""
from pathlib import Path
import os
import sys
import numpy as np

os.chdir(Path(__file__).resolve().parents[1])
sys.path[:0] = ['tools', 'tests']
import canyon, gen, panel, shots, zx


def scanlines(page):
    # Spectrum lines are interleaved within each screen third.
    y = np.arange(192)
    offsets = (y & 192) * 32 + (y & 7) * 256 + (y & 56) * 4
    ink = np.unpackbits(page[offsets[:, None] + np.arange(32)], axis=1)
    attrs = page[6144:].reshape(24, 32).repeat(8, 0).repeat(8, 1)
    assert not (attrs & 128).any()
    return (np.where(ink, attrs & 7, (attrs >> 3) & 7) + ((attrs & 64) >> 3)).tobytes()


def scope_check(m, back, views):
    """Compare the complete instrument, including the cell under the previous tag."""
    image = views[m.pk('vpair'), m.pk('phase') // 4].copy()
    colour = np.full((4, 12), 0x42, np.uint8)
    if m.pk('tg_old'):
        col, row = m.pk('tg_x') * 12 >> 8, m.pk('tg_y') * 7 >> 8
        locked = m.pk('tg_drawn') == m.sym['TG_STEPS']
        glyph = m.sym['scope_step.lock' if locked else 'scope_step.track'] - 0x8000
        image[8*row:8*row+8, col] = m.bank[2, glyph:glyph+8]
        colour[row, col] = 0x46 if locked else 0x47
    y = np.arange(32)[:, None]
    pixels = back[4096 + (y % 8)*256 + (3 + y//8)*32 + np.arange(10, 22)]
    assert np.array_equal(image, pixels), ('projection', m.pk('pos'))
    assert np.array_equal(colour, back[6144:].reshape(24, 32)[19:23, 10:22])


def replay(force=False):
    m = zx.ZX('build/glasscut.sna')
    m.press()
    for _ in range(20):
        m.until('fly')
    m.run(2)
    m.press('SPACE')
    m.until('play')
    m.press()
    pages, intervals = [], []
    expected = {}
    counts = [0, 0, 0]
    views = {(i, k): panel.scope(pair, k)
             for i, pair in enumerate(canyon.PAIRS[:6]) for k in range(4)}
    skies = set()
    shown = []
    def check_beam(machine):
        bank = 7 if machine.r8('p7ffd') & 8 else 5
        if bank in expected:
            assert machine.fb.tobytes() == expected[bank], ('torn screen', machine.frame_.value, bank)
            if not shown or shown[-1][0] != bank:
                shown.append([bank, 0])
            shown[-1][1] += 1
    if not force:
        m.on_frame = check_beam
    # The ISR can interrupt a POP anywhere inside the fighter stream.
    sprite_start = m.sym['CACHE7'] - 0x4000 + m.sym['CROWS'] * 32
    sprites = lambda: (m.bank[5, sprite_start:].tobytes(), m.bank[7, 6912:].tobytes())
    pristine = sprites()
    for n in range(1500):
        m.until('update')
        bank = m.completed_bank()
        page = m.bank[bank, :6912].copy()
        pages.append(page)
        if not force:
            expected[bank] = scanlines(page)
        intervals.append(m.pk('late'))
        if m.pk('over'):
            break
        shots.pilot(m)
        m.until('towers')
        offset = m.sym['MAPBUF'] - 0x8000
        cells = m.bank[2, offset:offset + m.sym['CROWS'] * 32]
        before = cells.copy()
        m.until('paint')
        if (cells != before).any():
            assert not before[cells != before].any()
            counts[2] += 1
        if force:
            base = m.sym['CACHE7' if m.pk('scr_or') else 'CACHE5'] - 0x4000
            m.bank[5, base:base + m.sym['CROWS'] * 32] = 255
        m.until('stars')
        back = m.bank[7 if m.pk('scr_or') else 5, :6912]
        before = back.copy()
        m.until('flyover')
        # The first third of the screen has one 256-byte plane per scanline.
        stars = back[:2048] ^ before[:2048]
        assert not stars.reshape(8, 256)[:, cells[:256] != 0].any()
        assert np.array_equal(back[2048:], before[2048:])
        if m.pk('panx') == 2 and m.pk('pany') == 2 and m.pk('vpair') == 0:
            skies.add(stars.tobytes())
        before = back.copy()
        m.until('lights')
        if (back != before).any():
            counts[(m.pk('pos') >> 7) & 1] += 1
        if m.pk('over'):
            continue
        m.until('target')
        before = back.copy()
        m.until('ship_pos')
        # The tracking frame and aiming pip may set ink, never erase pixels
        # or replace PAPER in a lit cell.
        assert not (before[:6144] & ~back[:6144]).any()
        assert not ((before[6144:] ^ back[6144:]) & 56).any()
        changed = back[6144:] != before[6144:]
        assert ((back[6144:][changed] & 71) == 71).all()
        m.until('flip')
        scope_check(m, back, views)
    assert len(skies) > 10, len(skies)
    assert m.pk('breach') and min(counts) > 0 and sprites() == pristine
    if not force:
        assert [duration for _, duration in shown] == intervals[1:], (len(shown), len(intervals))
        fps = 50 * len(shown) / sum(intervals[1:])
        print('Scanned', sum(intervals[1:]), 'refreshes,', len(shown), 'pictures, %.3f fps' % fps)
        print('Visible pictures for each fighter and tower', counts)
        print(len(skies), 'distinct star patterns at centred camera in wide trench')
        print(intervals[1:].count(2), 'pictures within the two-refresh budget')
        assert fps >= 17.0
    return np.array(pages)


def fighter():
    """Compare native and streamed poses against the art on both pages,
    including every alignment as the 26-line ship crosses a screen third."""
    m = zx.ZX('build/glasscut.sna')
    m.press('SPACE')
    m.until('play')
    m.press()
    for roll in range(3):
        mask, ink = gen.ship(roll-1)
        for shift in range(4):
            raw = gen.pack(mask, ink, shift*2)
            pairs = np.frombuffer(raw[2:], np.uint8).reshape(26, 8, 2)
            for dy in range(8):
                y = np.arange(48+dy, 74+dy)[:, None]
                address = (y & 192)*32 + (y & 7)*256 + (y & 56)*4 + np.arange(12, 20)
                for _ in range(2):
                    m.until('update')
                    m.poke('hull', m.sym['HULL'])
                    m.until('draw_ship')
                    page = m.bank[7 if m.pk('scr_or') else 5, :6144]
                    want = page.copy()
                    want[address] = (want[address] & pairs[:, :, 0]) | pairs[:, :, 1]
                    m.poke('roll', roll)
                    m.poke16('sx', 12*8 + 28 + shift*2)
                    m.poke16('sy', 48 + dy + 13)
                    m.until('draw_text')
                    np.testing.assert_array_equal(page, want)
    print('192 fighter poses match original masks')


if __name__ == '__main__':
    fighter()
    cached = replay()
    redraw = replay(force=True)
    np.testing.assert_array_equal(cached, redraw)
    print(len(cached), 'completed pages match full redraw')
    print('PASS')
