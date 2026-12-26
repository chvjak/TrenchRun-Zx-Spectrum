#!/usr/bin/env python3
"""Record the actual page flips of an uninterrupted game, using keyboard input alone."""
import os
import sys
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
sys.path.insert(0, 'tests')
import canyon, shots, titles, zx


def snapshot(m):
    # Use Spectrum colour indices so all frames share one exact 16-colour palette.
    rgb = m.completed_pic()
    c = ((rgb[:, :, 0] > 0) * 2 + (rgb[:, :, 1] > 0) * 4 +
         (rgb[:, :, 2] > 0) + (rgb.max(2) == 255) * 8)
    im = Image.fromarray(c.astype(np.uint8))
    im.putpalette(zx.PAL.tobytes())
    return im, m.pk('late')


def save(name, frames):
    # 'late' at each flip is the number of 50 Hz ticks the PREVIOUS page was shown.
    durations = [20 * ticks for _, ticks in frames[1:]]
    images = [im.resize((512, 384), Image.Resampling.NEAREST) for im, _ in frames[:-1]]
    path = ROOT / 'dist' / (name + '.gif')
    images[0].save(path, save_all=True, append_images=images[1:], loop=0,
                   optimize=False, duration=durations, disposal=1)
    with Image.open(path) as gif:
        assert gif.size == (512, 384)
        elapsed = 0
        for n in range(gif.n_frames):
            gif.seek(n)
            elapsed += gif.info['duration']
        assert elapsed == sum(durations)
    print(name, len(images), 'pictures,', elapsed / 1000, 'seconds,', path.stat().st_size, 'bytes')


def opening_film(on_frame=None):
    m = zx.ZX('build/opening.sna')
    m.on_frame = on_frame
    frames = []
    for _ in range(m.sym['PICTURES']):
        m.until('caption')
        frames.append(snapshot(m))
    m.until('film.hold')
    if on_frame:
        m.run(100, each=on_frame)
    frames.append((frames[-1][0], 100))
    save('opening', frames)


def controls():
    m = zx.ZX('build/glasscut.sna')
    m.press('SPACE')
    m.until('play')
    frames = []
    for key, count in (('', 10), ('P', 16), ('', 9), ('O', 27), ('', 9), ('P', 14), ('', 12)):
        for _ in range(count):
            m.press(*([key] if key else []), 'SPACE')
            m.until('update')
            frames.append(snapshot(m))
    save('banking', frames)


def run(on_frame=None):
    titles.previews()
    opening_film(on_frame)
    controls()
    m = zx.ZX('build/glasscut.sna')
    m.on_frame = on_frame
    m.press()
    cruise, dive, game = [], [], []
    for _ in range(20):
        m.until('fly')
        cruise.append(snapshot(m))
    cruise[-1][0].resize((768, 576), Image.Resampling.NEAREST).save('dist/title.png')
    m.run(2, each=on_frame)
    m.press('SPACE')
    m.until('new_game')
    m.press()
    for _ in range(canyon.DIVE):
        m.until('fly')
        dive.append(snapshot(m))
    # The first 'fly' still shows the last cruise page. The first update shows
    # the last dive page. Drive the normal controls, never patch gameplay state.
    m.until('play')
    sectors = set()
    for _ in range(1500):
        m.until('update')
        game.append(snapshot(m))
        sectors.add(m.pk('sector'))
        if m.pk('over'):
            break
        shots.pilot(m)
    assert sectors == {1, 2, 3, 4} and m.pk('breach') and not m.pk('lost')
    print('Core breached, hull', m.pk('hull'), 'score', m.pk16('score'))
    m.press()
    final = len(game) - 1
    while m.until_any('update', 'title') == 'update':
        game.append(snapshot(m))
    # Flip out the last escape frame, then read its duration as the title arrives.
    for _ in range(2):
        m.until('fly')
        game.append(snapshot(m))
    save('trench-run', dive[1:] + game)
    # Three short excerpts from the same run. Include the frame after each
    # cut to retain each outgoing frame's actual display time.
    preview = []
    for lo, hi in ((59, 85), (91, 116), (187, 213)):
        clip = game[lo:hi + 1]
        if preview:
            clip[0] = (clip[0][0], preview.pop()[1])
        preview.extend(clip)
    save('flyovers', preview)
    save('intro', cruise[-16:] + dive + game[:21])
    save('target', game[47:208])
    save('hits', game[108:181])
    save('finale', game[final - 52:])

    m = zx.ZX('build/glasscut.sna')
    m.press('SPACE')
    m.until('play')
    m.press()
    live = []
    for _ in range(1500):
        m.until('update')
        live.append(snapshot(m))
        if m.pk('lost'):
            break
    assert m.pk('lost')
    for _ in range(27):
        m.until('update')
        live.append(snapshot(m))
    save('wreck', live[-41:])


if __name__ == '__main__':
    run()
