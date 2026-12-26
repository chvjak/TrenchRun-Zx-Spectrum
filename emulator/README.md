# The emulator's source

`plus3.wasm` is [Klive IDE](https://github.com/Dotneteer/kliveide)'s ZX
Spectrum +3 core (MIT, `LICENSE-klive`) with `upd765.c`, a uPD765A floppy
controller whose behaviour follows [Fuse](https://fuse-emulator.sourceforge.net/)'s
(GPL-2.0-or-later, `COPYING`); the whole is distributed under the GPL,
version 2 or later.

The browser uses the +3 build from [Flashback ZX](https://github.com/chvjak/Flashback-ZXSpectrum/tree/55bf4f4/emulator). This directory includes the source and build script with paths adapted for this repository. Run `python site/emulator/build_emu.py --fetch` with Git and a wasm32-capable clang plus wasm-ld to build under `build/emu`. The script pins the Klive and Fuse revisions. You can point it at existing checkouts with `KLIVE_SRC` and `FUSE_SRC` and set `CLANG` to an executable.

The player imports `plus3.mjs` and loads the WASM and four +3 ROMs from `site/`. The ROMs are © Amstrad. See Fuse’s `roms/README.copyright` for the emulator distribution terms.
