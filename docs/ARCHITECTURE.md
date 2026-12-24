# Architecture

From VOLTWAY (wipeout-zx): two screens with page flip, pre-rendered views built from a shared tile library (after [bx3d](https://www.bxfoundry.com/bx3d/)), AY driver, emulator core and test driver, build and tape loader.

- **Canyon** (`tools/canyon.py`): convex solids, ray-traced with sun, shadows and fog. Sections are 10 units long: W wide, N narrow, G gallery. A view shows one section from inside and the next behind it; the 7 pairs in `PAIRS` x 16 views = 112 views. Each is rendered twice: in daylight, and lit from close by.
- **Tiles** (`tools/tiles.py`): k-means over both renders gives two libraries of 256 tiles (canvas rows above and below `SPLIT`). A tile number carries the pattern, the brightness and the lit twin, so a view is one byte per cell of a 40 x 17 canvas (680 bytes).
- **Renderer** (`src/view.asm`): the 32 x 13 window (`panx`, `pany`) follows the ship in whole cells. `window` copies the cells out of the bank, `paint` draws tiles with POP, `attrs` colours them. Interrupts stay on: two spare bytes lie in front of every tile, and `isr` puts back the word its return address overwrote. This needs DE to hold the word popped last while SP is on a tile.
- **Laser light** (`src/light.asm`): `tiles.light` works out offline which cells a light at each of 144 places reaches. Outer cells get the laser's tint, inner ones their lit twin in that colour. `LIGHTS` and `TWIN_MAX` limit the work per picture.
- **The way ahead** (`game.asm`, `advance`): a queue of 5 sections. `section_at` gives the kind at any depth: it places pods on the right wall, squeezes the ship in narrow parts and hides what stands behind them.
- **Radar** (`src/radar.asm`): cross-section, 2 units a pixel, from the object ring; redrawn on two pictures (one per screen) out of four.
- **Sprites** (`src/sprite.asm`): masked and clipped; ship rows store only their used bytes.
- **Memory**: banks 1, 3, 4, 6, 0 views (24 each), light lists at the end of 0; bank 7 second screen, sprites, view table; bank 5 `$5B00` tile addresses, `$6000` lit twins, sprites; bank 2 code, tables, day tiles, stacks `$BD00`, IM2 `$BE00`. Bank 2 is full to the page: code may grow by about 60 bytes (up to the page border before `TABLES`).
- **Speed**: at least 3 frames a picture (`STEP_T`), 4 when two lights are near.
