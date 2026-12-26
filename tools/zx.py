"""Test driver around tools/emu/zxemu.c: load SNA/TAP, press keys, run frames, grab pictures, time routines."""
import ctypes as C, os, subprocess, sys
import numpy as np
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DLL, SRC = os.path.join(ROOT, 'build', 'zxemu.dll'), os.path.join(ROOT, 'tools', 'emu', 'zxemu.c')
ROMS = r'C:\code\_tools\cpcec\SPEC128K.ROM'                 # only needed for the tape test; override with ZXROM
PAL = np.array([[(c >> 1 & 1) * v, (c >> 2 & 1) * v, (c & 1) * v] for v in (205, 255) for c in range(8)], np.uint8)
ROW = ['SHIFT Z X C V', 'A S D F G', 'Q W E R T', '1 2 3 4 5', '0 9 8 7 6', 'P O I U Y', 'ENTER L K J H', 'SPACE SYM M N B']
KEY = {k: (r, 1 << b) for r, l in enumerate(ROW) for b, k in enumerate(l.split())}


class ZX:
    def __init__(s, path=None):
        if not os.path.exists(DLL) or os.path.getmtime(DLL) < os.path.getmtime(SRC):
            subprocess.check_call(['gcc', '-O2', '-shared', '-static', '-o', DLL, SRC])
        s.l = C.CDLL(DLL); g = lambda t, n: t.in_dll(s.l, n)
        s.bank = np.ctypeslib.as_array(g(C.c_uint8 * 16384 * 8, 'bank')); s.fb = np.ctypeslib.as_array(g(C.c_uint8 * (192 * 256), 'fb'))
        s.keys = g(C.c_uint8 * 8, 'keys'); s.ay = g(C.c_uint8 * 16, 'ay'); s.T_ = g(C.c_longlong, 'T'); s.frame_ = g(C.c_int, 'frame')
        s.prof = np.ctypeslib.as_array(g(C.c_uint32 * 65536, 'prof')); s.sym = {}
        s.bank[:] = 0; s.on_frame = None                    # called by until() after every video frame
        rom = os.environ.get('ZXROM', ROMS)
        if os.path.exists(rom): np.ctypeslib.as_array(g(C.c_uint8 * 32768, 'rom'))[:] = np.frombuffer(open(rom, 'rb').read(32768), np.uint8)
        if path: s.load(path)

    def r8(s, n, v=None):
        r = C.c_uint8.in_dll(s.l, n)
        if v is not None: r.value = v
        return r.value

    def r16(s, n, v=None):
        r = C.c_uint16.in_dll(s.l, n)
        if v is not None: r.value = v
        return r.value

    def load(s, path):
        d = open(path, 'rb').read(); h = d[:27]; w = lambda o: h[o] | h[o + 1] << 8
        for n, o in (('HL_', 1), ('DE_', 3), ('BC_', 5), ('AF_', 7), ('IY', 15), ('IX', 17), ('SP', 23)): s.r16(n, w(o))
        for n, o in (('I', 0), ('L', 9), ('H', 10), ('E', 11), ('D', 12), ('C', 13), ('B', 14), ('R', 20), ('F', 21), ('A', 22), ('IM', 25), ('border', 26)): s.r8(n, h[o])
        s.r8('IFF', h[19] >> 2 & 1); m = np.frombuffer(d[27:], np.uint8)
        pc = int(m[49152]) | int(m[49153]) << 8; pg = int(m[49154]); s.r16('PC', pc); s.r8('p7ffd', pg)
        s.bank[5], s.bank[2], s.bank[pg & 7] = m[:16384], m[16384:32768], m[32768:49152]
        o = 49156
        for b in range(8):
            if b not in (5, 2, pg & 7): s.bank[b] = m[o:o + 16384]; o += 16384
        s.l.reset()
        f = os.path.splitext(path)[0] + '.sym'
        if os.path.exists(f):
            for l in open(f):
                n, _, v = l.partition(': EQU ')
                if v: s.sym[n] = int(v, 16)

    def press(s, *names):
        for i in range(8): s.keys[i] = 255
        for n in names: r, b = KEY[n]; s.keys[r] &= ~b & 255

    def run(s, n=1, each=None):
        for _ in range(n):
            while s.l.run(): pass
            if each: each(s)

    def until(s, name, limit=400):
        """run to a symbol/address; returns absolute T"""
        a = s.sym.get(name, name); bp = C.c_int.in_dll(s.l, 'bp'); bp.value = a
        for _ in range(limit):
            if s.l.run(): bp.value = -1; return s.now
            if s.on_frame: s.on_frame(s)
        bp.value = -1; raise TimeoutError(name)

    def until_any(s, a, b, limit=400):
        """run to the first of two symbols; returns its name"""
        b2 = C.c_int.in_dll(s.l, 'bp2'); b2.value = s.sym[b]
        try: s.until(a, limit)
        finally: b2.value = -1
        return a if s.r16('PC') == s.sym[a] else b

    @property
    def now(s): return s.frame_.value * 70908 + s.T_.value
    def pk(s, n): return s.l.peek(s.sym.get(n, n)) & 255
    def pk16(s, n): a = s.sym.get(n, n); return s.pk(a) | s.pk(a + 1) << 8
    def poke(s, n, v): s.l.poke(s.sym.get(n, n), v & 255)
    def poke16(s, n, v): a = s.sym.get(n, n); s.poke(a, v); s.poke(a + 1, v >> 8)
    def pic(s): return PAL[s.fb].reshape(192, 256, 3)

    def completed_bank(s):
        """At a logical flip the finished page may still be awaiting retrace."""
        return 5 if s.pk('scr_or') else 7

    def completed_pic(s):
        return s.ram_pic(s.completed_bank())

    def ram_pic(s, bank=None):
        """picture straight from screen memory (no beam); default: the screen on show"""
        m = s.bank[(7 if s.r8('p7ffd') & 8 else 5) if bank is None else bank]; y = np.arange(192); o = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2
        b = np.unpackbits(m[o[:, None] + np.arange(32)], axis=1); a = np.repeat(np.repeat(m[6144:6912].reshape(24, 32), 8, 0), 8, 1).astype(int)
        return PAL[np.where(b, a & 7, a >> 3 & 7) + ((a & 64) >> 3)]


def save(img, path, k=2): Image.fromarray(img).resize((img.shape[1] * k, img.shape[0] * k), 0).save(path)
def sheet(imgs, path, cols=3, k=2):
    while len(imgs) % cols: imgs.append(np.zeros_like(imgs[0]))
    save(np.vstack([np.hstack(imgs[i:i + cols]) for i in range(0, len(imgs), cols)]), path, k)
