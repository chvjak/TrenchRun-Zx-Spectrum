# GLASSCUT

A trench-run shooter for the ZX Spectrum 128K. Fly a glider through a pre-rendered grey machine canyon that widens, narrows and runs under arches. Shoot the guard pods on the walls and the floor, dodge barriers. Laser bolts and blasts light up the walls and floor they pass, with tiles rendered for that light.

Load `dist/glasscut.sna`, or `dist/glasscut.tap` (choose 48 BASIC, `LOAD ""`; 128K model).

| Key | |
|---|---|
| O / P, cursor 5 / 8, Kempston | left / right |
| Q / A, cursor 7 / 6, Kempston | up / down |
| SPACE, M, 0, Kempston fire | lasers (hold) |

The radar in the dashboard has a map of the canyon ahead on top and a cross-section seen from behind below it, both to the same width: rock green, barriers yellow, pods red, your ship white. What comes nearer grows from faint dots to a bright mark, and fades once you pass it.

Four sectors. A shot costs one hull cell, a barrier two; each new sector repairs one.

## Build
`python tools/build.py` (about half a minute when the canyon or the tiles changed, else a second; Python 3, numpy, Pillow; sjasmplus in `tools/bin/` or env `SJASMPLUS`). Tests, in the bundled emulator (gcc needed): `python tests/shots.py` (autopilot, picture rate, `build/play.png`), `tests/barriers.py` (each barrier: hit and gap, `build/barriers.png`), `tests/limits.py`, `tests/taptest.py` (128K ROM, env `ZXROM`). T-states: `python tools/prof.py 200 [routine]`.

How it works: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
