# Trench Run

A four-sector trench shooter for the ZX Spectrum 128K and +3. Bank past armoured towers, dodge turret fire and put a shot through the reactor vent.

**[Play in your browser](https://chvjak.github.io/TrenchRun-Zx-Spectrum/)** · [Download the release](https://github.com/chvjak/TrenchRun-Zx-Spectrum/releases/latest) · [Watch the run](dist/trench-run.gif)

![Fighter diving into the trench](dist/intro.gif)

## Play

| Version | How to start |
| --- | --- |
| [Spectrum +3 disk](dist/trench-run.dsk) | Insert the 180 KB disk in drive A and select **Loader**. The film plays, then the game loads automatically. Space skips the film. |
| [128K game tape](dist/trench-run.tap) | Select 48 BASIC on a 128K Spectrum and enter `LOAD ""`. Start tape playback. This version goes straight to the game. |
| [Browser](https://chvjak.github.io/TrenchRun-Zx-Spectrum/) | The emulator boots the same +3 disk. Enable sound with the sound button or click the screen. Fast disk accelerates the loader while the film and game run at normal speed. |

Press fire on the title screen to dive into the trench.

| Keys | Action |
| --- | --- |
| O / P or 5 / 8 | Bank left / right |
| Q / A or 7 / 6 | Climb / dive |
| Space, M or 0 | Fire continuously |
| Kempston | Steer and fire |

The browser also supports arrow keys and touch controls. Hold a turn to lead the lasers into the bank. The white frame tracks the nearest visible turret. The red targeting computer follows the same target and shows a yellow diamond when locked.

The eight hull segments absorb 16 shots. A barrier costs one full segment. Each new sector restores one segment. When the vent warning sounds, line up over the centre rail, dive to deck height and fire at close range.

[Banking](dist/banking.gif) · [Passing fighters](dist/flyovers.gif) · [Target lock](dist/target.gif) · [Final pass](dist/finale.gif) · [AY flight theme](dist/flight-theme.wav)

## Build and test

Install Python 3, NumPy, Pillow and sjasmplus. Set `SJASMPLUS` to the assembler executable or put it in `tools/bin/sjasmplus.exe`. Run from the repository root.

```sh
python tools/build.py
node tests/disk.mjs
python tests/presentation.py
python tests/renderer.py
python tests/taptest.py
```

The first build renders the scenery, film and effects offline. Subsequent builds reuse cached data. The build writes the release disk and tape to both `dist/` and `site/`. Set `TRENCH_SCORE=march` to try the alternate soundtrack. The default is the faster dark score at 150 BPM.

The disk test uses Node.js and the bundled +3 emulator. Python emulator tests need GCC. The tape test also needs a 32 KB Spectrum 128K ROM pointed to by `ZXROM`. The renderer check compares the scanned output with a full redraw across all four sectors. See [architecture](docs/ARCHITECTURE.md) for timings, disk layout and memory use.

Use `python -m http.server 8000 --directory site` to play locally. Run `python tools/capture.py` for GIFs or `python tools/audio_preview.py --video` for video with sound using FFmpeg.

## Credits

The browser player builds on the [Prehistorik 2 ZX](https://chvjak.github.io/Prehistoric2-zxspectrum/) and [Flashback ZX](https://github.com/chvjak/Flashback-ZXSpectrum) players. The emulator uses Klive IDE and a floppy controller based on Fuse. [Emulator sources and licences](site/emulator/README.md). Spectrum +3 ROMs © Amstrad.
