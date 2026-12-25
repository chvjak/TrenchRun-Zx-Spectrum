# GLASSCUT

A trench-run shooter for the ZX Spectrum 128K. Fly a cross-winged space plane through a pre-rendered grey machine canyon that widens, narrows and runs under arches. Shoot the guard pods on the walls and the floor, dodge barriers. Laser bolts and blasts light up the walls and floor they pass, with tiles rendered for that light.

Load `dist/glasscut.sna`, or `dist/glasscut.tap` (choose 48 BASIC, `LOAD ""`; 128K model).

`dist/opening.tap` starts with a pre-rendered film, about eleven seconds: the ship flies up to a round station and down to the canyon that is cut around it. Then the same tape loads the game; with a real recorder stop the tape while the film runs. Fire skips it. `dist/opening.sna` is the film alone.

| Key | |
|---|---|
| O / P, cursor 5 / 8, Kempston | left / right |
| Q / A, cursor 7 / 6, Kempston | up / down |
| SPACE, M, 0, Kempston fire | lasers (hold) |

Before the game the plane cruises high above the surface; fire rolls it over and down into the canyon, a pre-rendered flight that ends where the game begins.

The radar on the right shows a map of eight sections of canyon ahead, and below it a cross-section seen from behind, both to the same width. Rock is green, barriers yellow, pods red, your ship white. What comes nearer grows from faint dots to a bright mark, and fades once you pass it. Score and hull are below it.

Four sectors. A shot costs one hull cell, a barrier two; each new sector repairs one.

## Build
`python tools/build.py` (some minutes when the canyon, the tiles, the explosion or the film changed, else seconds; Python 3, numpy, Pillow; sjasmplus in `tools/bin/` or env `SJASMPLUS`). Tests, in the bundled emulator (gcc needed): `python tests/shots.py` (autopilot, picture rate, `build/play.png`), `tests/barriers.py` (each barrier: hit and gap, `build/barriers.png`), `tests/intro.py` (way in, `build/intro.png`), `tests/wreck.py` (explosion, `build/wreck.png`), `tests/opening.py` (film, `build/opening.png`), `tests/limits.py`, `tests/taptest.py` and `tests/taptest.py opening` (the tapes; 128K ROM, env `ZXROM`). T-states: `python tools/prof.py 200 [routine]`.

How it works: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
