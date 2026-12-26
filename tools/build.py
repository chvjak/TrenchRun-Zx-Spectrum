#!/usr/bin/env python3
"""Generate artwork, assemble the programs and package snapshots, tape and +3 disk."""
import os, shutil, subprocess, sys
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import boom, canyon, disk, gen, opening, panel, score, sky, tiles, titles
SCORE = os.environ.get('TRENCH_SCORE', 'dark')
FLIGHT, OPENING = score.SCORES[SCORE]
BOOM_ROOM, BOOM_BANK = 216, 4          # an uncontended bank


def generate():
    const = [f'{n} EQU {getattr(gen, n)}' for n in ('VROW', 'VH', 'VCOLS', 'FLY_Y')] + [f'{n} EQU {getattr(canyon, n)}' for n in ('COLS', 'VPX', 'VPY', 'VIEWS')] + [f'SPLIT EQU {tiles.SPLIT}']; t = b''
    for n, a in gen.tables(): const.append(f'{n} EQU TABLES+{len(t)}'); t += np.asarray(a).astype(np.uint8).tobytes()
    # canyon and way in: banks 1, 3, 4, 6; light lists and barriers: bank 0; day and lit tiles share the same layout
    enc = tiles.encode(); maps, day, col, lit, kind = enc[:5]; banks = {b: b'' for b in (1, 3, 4, 6, 0)}
    ends = [k for k in range(1, 99) if k - 1 in boom.FULL]; thin, solid, end = boom.pack(gen.VH // 8); q = b''.join(end); tab = np.cumsum([0] + [len(v) for v in end[:-1]]) + 0xC000 + BOOM_ROOM + 2 * len(end)
    fire = tab.astype('<u2').tobytes() + q + thin + solid
    at = 0xC000 + BOOM_ROOM + 2 * len(end) + len(q)
    banks[BOOM_BANK] = bytes(BOOM_ROOM) + fire
    assert canyon.IW == gen.VCOLS == boom.W and gen.VH // 8 <= min(canyon.IH, boom.H)
    way = [tiles.short(w[:gen.VH // 8]) + bytes(2) for w in enc[7]]  # 0,0 ends the stream
    # Keep four rows of vertical camera travel beyond the playfield.
    views = tiles.packed([maps[:, :gen.VH // 8 + 4]], window=(gen.VH // 8, gen.VCOLS))
    # Identical loop frames share storage. Bit 7 means a patch, bits 4..6
    # select the loop's pair in VIEWTAB, and bits 0..2 select the RAM bank.
    payloads = {d for _, d in views} | set(way)
    print('view bytes', sum(map(len, payloads)), 'including approach', sum(map(len, way)), 'fire', len(banks[BOOM_BANK]))
    addr = {}
    for d in sorted(payloads, key=lambda data: (-len(data), data)):
        bank = next(b for b in (1, 3, 4, 6) if len(banks[b]) + len(d) <= 16384)
        addr[d] = bank, (0xC000 + len(banks[bank])).to_bytes(2, 'little')
        banks[bank] += d
    def entry(d, base=None):
        bank, ptr = addr[d]
        return bytes([bank if base is None else bank | 128 | (base & 0x70)]) + ptr
    vt = b''.join(entry(d, base) for base, d in views)
    vt += b''.join(entry(d) + bytes([gen.flight(n)]) for n, d in enumerate(way))
    const.append(f'CRUISE EQU {canyon.CRUISE}')
    const += [f'WAY_IN EQU {len(way)}', f'BOOM_N EQU {len(end)}', f'BOOM_BANK EQU {BOOM_BANK}', f'BOOM_ROOM EQU {BOOM_ROOM}', f'BOOM_MASKED EQU {boom.MASKED}', f'BOOK1 EQU {at}', f'BOOK2 EQU {at + len(thin)}', f'FULL_A EQU {ends[0]}', f'FULL_N EQU {len(ends)}']
    seg = tiles.masks(); uniq = dict.fromkeys(seg); a = 0xC000 + len(banks[0]) + 2 * len(seg); const += [f'MASKS EQU {0xC000 + len(banks[0])}', f'MASK_MAX EQU {max(map(len, seg))}']
    for q in uniq: uniq[q] = a; a += 1 + len(q)
    banks[0] += b''.join(uniq[q].to_bytes(2, 'little') for q in seg) + b''.join(bytes([len(q)]) + q for q in uniq); print('view banks', {b: len(d) for b, d in banks.items()}); assert max(map(len, banks.values())) <= 16384
    pat = tiles.patches(enc); a = 0xC000 + len(banks[0]) + 2 * len(pat); const.append(f'PATCHES EQU {0xC000 + len(banks[0])}'); at0 = b''
    for q in pat: at0 += a.to_bytes(2, 'little'); a += len(q)
    banks[0] += at0 + b''.join(pat); runs = max(int(((u == 2) & (np.pad(u, ((0, 0), (1, 0)))[:, :-1] != 2)).sum()) for u in enc[6]); print('with barriers', len(banks[0])); assert len(banks[0]) <= 16384
    const += [f'RUN_MAX EQU {runs * 3 + 1}', f'BAR_NEAR EQU {canyon.NEAR}', f'BAR_VIEWS EQU {canyon.FAR - canyon.NEAR + 1}', 'BAR_HERE EQU VIEWS/2']
    # All sky poses live in bank 6 next to the instruments.
    pointers = []
    for frame in sky.sequence(day):
        assert len(frame) + 1 <= max(map(len, seg))  # includes the runtime terminator
        pointers.append(str(0xC000 + len(banks[6])))
        banks[6] += bytes([len(frame)]) + frame
    open('gen/sky.inc', 'w').write('        dw ' + ','.join(pointers) + '\n')
    # Share repeated pairs of scope scanlines. The display list in bank 6
    # contains 16 source addresses per image, in raster order.
    base = 0xC000 + len(banks[6])
    const.append(f'SCOPE EQU {base}')
    scopes = np.array([panel.scope(pair, phase) for pair in canyon.PAIRS[:6] for phase in range(4)])
    strips, refs = np.unique(scopes.reshape(-1, 24), axis=0, return_inverse=True)
    addresses = base + refs.size * 2 + refs * 24
    banks[6] += addresses.astype('<u2').tobytes() + strips.tobytes()
    for name, track in zip(('FAR_STARS', 'NEAR_STARS'), sky.star_tracks()):
        const.append(f'{name} EQU {0xC000 + len(banks[6])}')
        banks[6] += track
    const.append(f'NUMBERS EQU {0xC000 + len(banks[6])}')
    banks[6] += panel.digits().tobytes()
    sprites = gen.sprites()
    # The infrequent pod explosions can use a banked stream. This leaves
    # room in bank 7 for the straight-line level-flight routines.
    at = {}
    for n in list(sprites):
        if n.startswith('BURST'):
            data = sprites.pop(n)
            at[n] = 0xC000 + len(banks[6])
            banks[6] += bytes([len(data)]) + data
    assert len(banks[6]) <= 16384
    for b, d in banks.items(): open(f'gen/view{b}.bin', 'wb').write(d)
    # Eight pages per library. Each page contains the same scanline of all
    # 256 tiles, so INC H selects the next line without a pointer lookup.
    def planes(data):
        return data.transpose(0, 2, 1).tobytes()
    open('gen/tiles.bin', 'wb').write(planes(day))
    twins = planes(lit)
    for n, a in (('TATTR', col),): const.append(f'{n} EQU TABLES+{len(t)}'); t += a.astype(np.uint8).tobytes()
    const += [f'HOT{q} EQU {int((kind[q] == 0).sum())}' for q in (0, 1)]
    # sprites must be visible whichever screen is drawn: banks 5 and 7 (never paged out), rest in bank 2
    room = [['BIN5', 0x6000, 0x2000, b''], ['BIN7', 0xDB00, 0x2500 - len(vt), b''], ['BIN2', None, 0x3D00, b'']]
    room[0][3] = twins + bytes(gen.VH // 8 * gen.VCOLS); const.append(f'TWINS EQU {room[0][1]}')
    for n, d in sorted(sprites.items(), key=lambda q: -len(q[1])):
        r = next(r for r in room if len(r[3]) + len(d) <= r[2]); at[n] = f'{r[1]}+{len(r[3])}' if r[1] else f'BIN2+{len(r[3])}'; r[3] += d
    const += [f'VIEWTAB EQU {room[1][1] + len(room[1][3])}', f'WAYTAB EQU VIEWTAB+{len(views) * 3}']
    room[1][3] += vt
    const.append(f'BIN2_SIZE EQU {len(room[2][3])}')
    print('sprite bytes', {r[0]: len(r[3]) for r in room}); ref = lambda f, *ns: ''.join('        dw ' + ','.join(f(n, s) for s in range(4)) + '\n' for n in ns)
    p = 'T_SHIP:\n' + ref(lambda n, s: f'level{s}' if n == 1 else at[f'SHIP{n}_{s}'], 0, 1, 2) + 'T_POD:\n'
    for k in range(3): p += ref(lambda n, s: at[f'POD{k}_{n}_{s & 2}'], *range(6))
    p += 'T_VENT:\n' + ref(lambda n, s: at[f'VENT{n}'], 0, 1, 1, 2, 3, 4)
    p += 'T_BURST:\n'
    for k in range(boom.SMALL):
        p += '        dw ' + ','.join(str(at[f'BURST{k}_{n}_0']) for n in range(4)) + '\n'
    p += 'T_ORB:\n' + ref(lambda n, s: at[f'ORB{n}_{s & 2}'], 0, 1, 2, 3) + f"SHIPCOL EQU {at['SHIPCOL']}\n"
    sprite_index = p
    p = 'BAR_BOX:                                ; x0 x1 y0 y1, margins included\n'
    for _, x0, x1, y0, y1 in canyon.BARS:
        x0, x1, y0, y1 = [round(v * 32) for v in (x0, x1, y0, y1)]
        p += '        db ' + ','.join(map(str, (max(-120, x0 - 12), min(120, x1 + 12), y0 - 7, y1 + 7))) + '\n'
    w = lambda n, d: open('gen/' + n, 'wb').write(d if isinstance(d, bytes) else d.encode())
    w('level.inc', sprite_index + gen.level_code() + gen.sight_code())
    w('cue.inc', '        DEFINE MARCH\n' if SCORE == 'march' else '; Dark score\n')
    w('logo.bin', titles.data(os.environ.get('TRENCH_TITLE', 'gold')))
    w('const.inc', '\n'.join(const) + '\n'); w('ptrs.inc', p); w('music.inc', score.music(*FLIGHT)); w('tables.bin', t); w('font.bin', gen.font()); w('font0.bin', bytes(8) + gen.font(48)[:80] + gen.font(65)); w('screen.bin', gen.screen())
    for r in room: w(r[0].lower() + '.bin', r[3])


def blocks(name):
    """a snapshot as tape blocks: db port value, address, bytes"""
    s = open(f'build/{name}.sna', 'rb').read(); b5, b2, b0, rest = s[27:27 + 16384], s[27 + 16384:27 + 32768], s[27 + 32768:27 + 49152], s[49183:]; bank = {0: b0, **{b: rest[k * 16384:(k + 1) * 16384] for k, b in enumerate((1, 3, 4, 6, 7))}}
    return [(0x10, 0x4000, b5[:6912]), (0x10, 0x6000, b5[0x2000:]), (0x10, 0x8000, b2)] + [(0x10 | b, 0xC000, d) for b, d in bank.items()]


def tap(out_name, title, *progs):
    """programs that load one after the other: each but the last finds the address of the next one's loader at CHAIN"""
    w16 = lambda *v: b''.join(int(x & 0xFFFF).to_bytes(2, 'little') for x in v); code = bytearray(b'\xF3'); base = 0x5CCB + 5; tape = []       # the loaders live in line 1 REM
    for p in progs:
        bl = blocks(p); tape.append(bl)
        for p, a, d in bl: code += bytes((0x01, 0xFD, 0x7F, 0x3E, p, 0xED, 0x79, 0xDD, 0x21)) + w16(a) + b'\x11' + w16(len(d)) + b'\x3E\xFF\x37\xCD\x56\x05\xD2\x00\x00'
        code += b'\xF3\xC3' + w16(0x8000)
        if len(tape) < len(progs): _, a, d = bl[2]; bl[2] = 0x10, a, d[:3] + w16(base + len(code)) + d[5:]
    assert base + len(code) < 0x5F00
    line = lambda n, t: bytes((n >> 8, n & 255)) + w16(len(t) + 1) + t + b'\r'; num = lambda v: str(v).encode() + b'\x0E\0\0' + w16(v) + b'\0'
    basic = line(1, b'\xEA' + bytes(code)) + line(2, b'\xE7' + num(0) + b':\xDA' + num(0) + b':\xD9' + num(0) + b':\xFD' + num(24575) + b':\xF9\xC0' + num(base)); out = bytearray()
    def blk(flag, d):
        d = bytes([flag]) + bytes(d); x = 0
        for c in d: x ^= c
        out.extend(w16(len(d) + 1) + d + bytes([x]))
    blk(0, b'\0' + title.ljust(10).encode() + w16(len(basic), 2, len(basic))); blk(255, basic)
    for bl in tape:
        for _, _, d in bl: blk(255, d)
    open(f'build/{out_name}.tap', 'wb').write(out)


def film():
    """data of the opening"""
    r = opening.encode(); w = lambda n, d: open('gen/' + n, 'wb').write(d); assert opening.LIB + 16 == 256
    for b in opening.BANKS: w(f'film{b}.bin', b''.join(q[0] + b''.join(q[1]) for q in sorted(r, key=lambda q: q[4]) if q[3] == b))
    im = opening.picture(r[5][0], r[5][2][0]); s = np.zeros(6912, np.uint8); at = np.frombuffer(r[5][0][:256], np.uint8)[r[5][2][0]]
    raw = np.zeros((192, 32), np.uint8); raw[24:168] = np.packbits(im.max(-1) > 0, 1)                    # shown while the rest loads
    for y in range(192): o = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2; s[o:o + 32] = raw[y]
    s[6144:] = 7; s[6144 + 96:6144 + 96 + 576] = at; w('film.scr', s.tobytes()); w('film.mus', score.music(*OPENING).encode())
    a, b, _ = opening.SHOTS; w('film.inc', (f'PICTURES EQU {opening.TOTAL}\nSHOT2 EQU {a}\nSHOT3 EQU {a + b}\nFILM_ROWS EQU {opening.ROWS}\nFILMTAB:' + ''.join(f'\n        db {q[3]}\n        dw {0xC000 + q[4]}\n        db {len(q[1])}' for q in r) + '\n').encode())


def assemble(src, name):
    r = subprocess.run([os.path.abspath(os.environ.get('SJASMPLUS', 'tools/bin/sjasmplus.exe')), '--nologo', f'--sym=../build/{name}.sym', src], cwd='src', capture_output=True, text=True)
    print('\n'.join(l for l in (r.stdout + r.stderr).splitlines() if 'Pass' not in l and 'include data' not in l))
    if r.returncode: sys.exit(1)


if __name__ == '__main__':
    for d in ('gen', 'build', 'dist'): os.makedirs(d, exist_ok=True)
    generate(); film(); assemble('main.asm', 'glasscut'); assemble('opening.asm', 'opening'); tap('glasscut', 'TRENCH RUN', 'glasscut'); tap('opening', 'TRENCH RUN', 'opening', 'glasscut')
    for n in ('glasscut', 'opening'):
        for e in ('sna', 'tap'): shutil.copy(f'build/{n}.{e}', 'dist/')

    disk.make(blocks, assemble)
    for name, ext in (('trench-run','dsk'), ('glasscut','tap')):
        for dest in ('dist', 'site'):
            shutil.copyfile(f'build/{name}.{ext}', f'{dest}/trench-run.{ext}')
