#!/usr/bin/env python3
"""Generate assets, assemble, write build/glasscut and build/opening, .sna and .tap (also copied to dist/)."""
import os, shutil, subprocess, sys
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); os.chdir(ROOT); sys.path.insert(0, 'tools')
import boom, canyon, gen, opening, tiles
BOOM_ROOM, BOOM_BANK = 216, 4          # an uncontended bank


def generate():
    const = [f'{n} EQU {getattr(gen, n)}' for n in ('VROW', 'VH', 'VCOLS', 'FLY_Y')] + [f'{n} EQU {getattr(canyon, n)}' for n in ('COLS', 'VPX', 'VPY', 'VIEWS')] + [f'SPLIT EQU {tiles.SPLIT}']; t = b''
    for n, a in gen.tables(): const.append(f'{n} EQU TABLES+{len(t)}'); t += np.asarray(a).astype(np.uint8).tobytes()
    # canyon and way in: banks 1, 3, 4, 6; light lists and barriers: bank 0; tile n of a library at TILES + number*10, its lit twin at TWINS + the same
    enc = tiles.encode(); maps, day, col, lit, kind = enc[:5]; banks = {b: b'' for b in (1, 3, 4, 6, 0)}
    ends = [k for k in range(1, 99) if k - 1 in boom.FULL]; thin, solid, end = boom.pack(); q = b''.join(end); tab = np.cumsum([0] + [len(v) for v in end[:-1]]) + 0xC000 + BOOM_ROOM + 2 * len(end)
    fire = tab.astype('<u2').tobytes() + q + thin + solid; at = 0xC000 + BOOM_ROOM + 2 * len(end) + len(q); way = [w.tobytes() for w in enc[7]]; views = tiles.packed(enc, 4 * 16384 - sum(map(len, way)) - BOOM_ROOM - len(fire) - 200); vt = {}; banks[BOOM_BANK] = bytes(BOOM_ROOM) + fire        # room for src/boom.asm
    for d, k in sorted([(d, ('v', v, b)) for v, (b, d) in enumerate(views)] + [(d, ('w', n, None)) for n, d in enumerate(way)], key=lambda q: -len(q[0])):
        b = next(b for b in (1, 3, 4, 6) if len(banks[b]) + len(d) <= 16384); vt[k[:2]] = bytes((b | (k[2] is not None) << 7,)) + (0xC000 + len(banks[b])).to_bytes(2, 'little'); banks[b] += d
    print('views stored as patches', sum(b is not None for b, _ in views), 'bytes', sum(len(d) for b, d in views if b is not None)); const.append(f'CRUISE EQU {canyon.CRUISE}'); const += [f'WAY_IN EQU {len(way)}', f'BOOM_N EQU {len(end)}', f'BOOM_BANK EQU {BOOM_BANK}', f'BOOM_ROOM EQU {BOOM_ROOM}', f'BOOM_MASKED EQU {boom.MASKED}', f'BOOK1 EQU {at}', f'BOOK2 EQU {at + len(thin)}', f'FULL_A EQU {ends[0]}', f'FULL_N EQU {len(ends)}']
    seg = tiles.masks(); uniq = dict.fromkeys(seg); a = 0xC000 + len(banks[0]) + 2 * len(seg); const += [f'MASKS EQU {0xC000 + len(banks[0])}', f'MASK_MAX EQU {max(map(len, seg))}']
    for q in uniq: uniq[q] = a; a += len(q)
    banks[0] += b''.join(uniq[q].to_bytes(2, 'little') for q in seg) + b''.join(uniq); print('view banks', {b: len(d) for b, d in banks.items()}); assert max(map(len, banks.values())) <= 16384
    pat = tiles.patches(enc); a = 0xC000 + len(banks[0]) + 2 * len(pat); const.append(f'PATCHES EQU {0xC000 + len(banks[0])}'); at0 = b''
    for q in pat: at0 += a.to_bytes(2, 'little'); a += len(q)
    banks[0] += at0 + b''.join(pat); runs = max(int(((u == 2) & (np.pad(u, ((0, 0), (1, 0)))[:, :-1] != 2)).sum()) for u in enc[6]); print('with barriers', len(banks[0])); assert len(banks[0]) <= 16384
    const += [f'RUN_MAX EQU {runs * 3 + 1}', f'BAR_NEAR EQU {canyon.NEAR}', f'BAR_VIEWS EQU {canyon.FAR - canyon.NEAR + 1}', 'BAR_HERE EQU VIEWS/2']
    for b, d in banks.items(): open(f'gen/view{b}.bin', 'wb').write(d)
    code = lambda T: b''.join(bytes(t) + b'\0\0' for t in T.reshape(-1, 8)); open('gen/tiles.bin', 'wb').write(code(day)[:-2]); twins = code(lit)
    for n, a in (('TATTR', col),): const.append(f'{n} EQU TABLES+{len(t)}'); t += a.astype(np.uint8).tobytes()
    const += [f'HOT{q} EQU {int((kind[q] == 0).sum())}' for q in (0, 1)]
    # sprites must be visible whichever screen is drawn: banks 5 and 7 (never paged out), rest in bank 2
    room = [['BIN5', 0x6000, 0x2000, b''], ['BIN7', 0xDB00, 0x2500, b''], ['BIN2', None, 0x3D00, b'']]; at = {}
    room[0][3] = b'\0\0' + twins; const.append(f'TWINS EQU {room[0][1] + 2}')
    for n, d in sorted(gen.sprites().items(), key=lambda q: -len(q[1])):
        r = next(r for r in room if len(r[3]) + len(d) <= r[2]); at[n] = f'{r[1]}+{len(r[3])}' if r[1] else f'BIN2+{len(r[3])}'; r[3] += d
    vt = b''.join(vt['v', v] for v in range(len(views))) + b''.join(vt['w', n] + bytes((gen.flight(n),)) for n in range(len(way)))        # db bank (+128: only what differs), dw address; the way in: + db roll + y*4
    const += [f'VIEWTAB EQU {room[1][1] + len(room[1][3])}', f'WAYTAB EQU VIEWTAB+{len(views) * 3}']; room[1][3] += vt; assert len(room[1][3]) <= room[1][2], len(room[1][3])
    print('sprite bytes', {r[0]: len(r[3]) for r in room}); ref = lambda f, *ns: ''.join('        dw ' + ','.join(f(n, s) for s in range(4)) + '\n' for n in ns)
    p = 'T_SHIP:\n' + ref(lambda n, s: at[f'SHIP{n}_{s}'], 0, 1, 2) + 'T_POD:\n'
    for k in range(3): p += ref(lambda n, s: at[f'POD{k}_{n}_{s & 2}'], *range(6)) + '        ds 16\n'
    p += 'T_BURST:\n'
    for k in range(3): p += ref(lambda n, s: at[f'BURST{k}_{min(max(n - 1, 0), 2)}_0'], *range(6)) + '        ds 16\n'
    p += 'T_ORB:\n' + ref(lambda n, s: at[f'ORB{n}_{s}'], 0, 1, 2, 3) + 'T_SIGHT:\n' + ref(lambda n, s: at[f'SIGHT{s}'], 0) + f"SHIPCOL EQU {at['SHIPCOL']}\n"
    p += 'BAR_BOX:                                ; what may not touch it (x0 x1 y0 y1, margins included), then its place on the radar\n'
    for k, x0, x1, y0, y1 in canyon.BARS:
        g = [round(v * 32) for v in (x0, x1, y0, y1)]; c0, c1 = (3, 9) if k == 'N' else (1 if x0 < -1 else 6, 11 if x1 > 1 else 6); l0 = max(129, 165 - g[3] * 3 // 8)
        p += '        db ' + ','.join(str(v) for v in (max(-120, g[0] - 12), min(120, g[1] + 12), g[2] - 7, g[3] + 7, c0, c1 - c0, l0, 165 - g[2] * 3 // 8 - l0)) + '\n'
    w = lambda n, d: open('gen/' + n, 'wb').write(d if isinstance(d, bytes) else d.encode())
    w('const.inc', '\n'.join(const) + '\n'); w('ptrs.inc', p); w('music.inc', gen.music()); w('tables.bin', t); w('font.bin', gen.font()); w('screen.bin', gen.screen())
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
    s[6144:] = 7; s[6144 + 96:6144 + 96 + 576] = at; w('film.scr', s.tobytes()); w('film.mus', gen.music(opening.P, opening.D, opening.ORDER).encode())
    a, b, _ = opening.SHOTS; w('film.inc', (f'PICTURES EQU {opening.TOTAL}\nSHOT2 EQU {a}\nSHOT3 EQU {a + b}\nFILM_ROWS EQU {opening.ROWS}\nFILMTAB:' + ''.join(f'\n        db {q[3]}\n        dw {0xC000 + q[4]}\n        db {len(q[1])}' for q in r) + '\n').encode())


def assemble(src, name):
    r = subprocess.run([os.path.abspath(os.environ.get('SJASMPLUS', 'tools/bin/sjasmplus.exe')), '--nologo', f'--sym=../build/{name}.sym', src], cwd='src', capture_output=True, text=True)
    print('\n'.join(l for l in (r.stdout + r.stderr).splitlines() if 'Pass' not in l and 'include data' not in l))
    if r.returncode: sys.exit(1)


if __name__ == '__main__':
    for d in ('gen', 'build', 'dist'): os.makedirs(d, exist_ok=True)
    generate(); film(); assemble('main.asm', 'glasscut'); assemble('opening.asm', 'opening'); tap('glasscut', 'GLASSCUT', 'glasscut'); tap('opening', 'GLASSCUT', 'opening', 'glasscut')
    for n in ('glasscut', 'opening'):
        for e in ('sna', 'tap'): shutil.copy(f'build/{n}.{e}', 'dist/')
