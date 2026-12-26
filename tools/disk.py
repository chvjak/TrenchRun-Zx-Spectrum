"""Build the bootable single-sided 40-track +3 disk."""
from pathlib import Path
import struct
from collections import defaultdict


def pack(data):
    """Groups of eight tokens. Set = 12-bit distance and 4-bit length.
    A zero distance ends the stream. Long runs get one extra length byte."""
    seen = defaultdict(list)
    out = bytearray()
    i = bit = 0
    while True:
        if bit == 0:
            flag = len(out)
            out.append(0)
        if i == len(data):
            out[flag] |= 128 >> bit
            out.extend(b'\0\0')
            return bytes(out)
        best = 2
        limit = min(273, len(data) - i)
        for pos in reversed(seen[data[i:i+3]]):
            if i-pos > 4095 or limit <= best:
                break
            if data[pos+best] != data[i+best]:
                continue
            n = 3
            while n < limit and data[pos+n] == data[i+n]:
                n += 1
            if n > best:
                best, distance = n, i-pos
        if best >= 3:
            out[flag] |= 128 >> bit
            out.extend(struct.pack('<H', distance | (min(best-3, 15) << 12)))
            if best >= 18:
                out.append(best-18)
        else:
            best = 1
            out.append(data[i])
        for j in range(i,i+best):
            seen[data[j:j+3]].append(j)
        i += best
        bit = (bit+1) % 8


def chunks(blocks, film):
    # Stage in bank 2 until we need to populate it. Use the empty bank 7
    # screen for the last chunks. Leave screen 5 on display throughout.
    for p, address, data in blocks[3:]:
        if film and p == 23:
            continue
        if p == 23:
            address += 6912
            data = data[6912:]
        yield p, address, 0x8000, data
    if not film:
        yield 23, 0x6000, 0x8000, blocks[1][2]
    fixed = blocks[2][2]
    for i in (0,8192):
        yield 23, 0x8000+i, 0xC000, fixed[i:i+8192]
    if not film:
        yield 23, 0x4000, 0xC000, blocks[0][2]


def plus3(data, kind, param, extra=0x8000):
    header = bytearray(128)
    struct.pack_into('<8sBBBIBHHH', header, 0, b'PLUS3DOS', 26, 1, 0,
                     len(data)+128, kind, len(data), param, extra)
    header[127] = sum(header) & 255
    return header + data


def filesystem(raw, files):
    # One reserved track, two 1K directory blocks. Single-byte block IDs.
    entry = 9*512
    for name, ext, first, data in files:
        assert len(data) + first*1024 <= 175*1024
        start = 9*512 + first*1024
        raw[start:start+len(data)] = data
        for n, off in enumerate(range(0, len(data), 16384)):
            length = min(len(data)-off, 16384)
            d = bytearray(32)
            d[1:12] = (name.ljust(8)+ext.ljust(3)).encode()
            d[12] = n
            d[15] = (length+127)//128
            for i in range((length+1023)//1024):
                d[16+i] = first + n*16 + i
            assert entry < 13*512
            raw[entry:entry+32] = d
            entry += 32


def image(raw):
    out = bytearray(256)
    out[:34] = b'EXTENDED CPC DSK File\r\nDisk-Info\r\n'
    out[34:48] = b'Trench Run +3 '
    out[48:50] = bytes([40, 1])
    out[52:92] = bytes([19])*40
    for cyl in range(40):
        info = bytearray(256)
        info[:12] = b'Track-Info\r\n'
        info[16] = cyl
        info[20:24] = bytes([2,9,0x52,0xE5])
        track = bytearray()
        for j in range(9):
            sector = (j-2*cyl) % 9
            info[24+j*8:32+j*8] = bytes([cyl,0,sector+1,2,0,0,0,2])
            off = (cyl*9+sector)*512
            track += raw[off:off+512]
        out += info + track
    assert len(out) == 194816
    return out


def make(blocks, assemble):
    # Track zero holds a boot sector and the resident loader. DISK and
    # LOADER provide an alternate entry via LOAD "" in +3 BASIC.
    first = 5
    contents = []
    table = []
    for film, name in [(True, 'opening'), (False, 'glasscut')]:
        parts = blocks(name)
        rows = list(chunks(parts, film))
        if film:
            rows.insert(0, (16, 0x4000, 0x8000, parts[0][2]))
        data = bytearray()
        table.append(('film' if film else 'game')+'_list:')
        for i, (page, dest, buf, source) in enumerate(rows):
            compressed = pack(source)
            sectors = (len(compressed)+511)//512
            assert sectors <= (31 if buf == 0x8000 else 13)
            cyl, sid = divmod(9+first*2+len(data)//512, 9)
            progress = 0 if i+1 == len(rows) else (i+1)*32//len(rows)
            table.append(f'        db {page},{cyl},{sid+1},{sectors}\n'
                         f'        dw {buf},{dest}\n        db {progress}')
            data += compressed.ljust(sectors*512, b'\0')
        table.append('        db 0')
        contents.append(('OPENING' if film else 'TRENCH', 'BIN', first, data))
        first += (len(data)+1023)//1024
    Path('gen/disk.inc').write_text('\n'.join(table)+'\n')
    assemble('disk.asm','disk')
    boot = Path('build/boot.bin').read_bytes()
    loader = Path('build/loader.bin').read_bytes()
    assert len(boot) <= 496 and len(loader) <= 1024
    raw = bytearray([0xE5])*(360*512)
    raw[:16] = bytes([0,0,40,9,2,1,3,2,0x2A,0x52,0,0,0,0,0,0])
    raw[16:16+len(boot)] = boot
    raw[15] = (3-sum(raw[:512])) & 255
    raw[512:512+len(loader)] = loader
    # CLEAR 32767: LOAD "LOADER" CODE: RANDOMIZE USR 32768
    def num(x):
        return str(x).encode()+b'\x0E\0\0'+struct.pack('<H',x)+b'\0'
    line = b'\xFD'+num(32767)+b':\xEF"LOADER"\xAF:\xF9\xC0'+num(32768)+b'\r'
    basic = b'\0\x0A'+struct.pack('<H',len(line))+line
    relocate = bytes.fromhex('F3 21 0F 80 11 00 5B 01 00 04 ED B0 C3 00 5B')
    files = [('DISK','',2,plus3(basic,0,10,len(basic))),
             ('LOADER','',3,plus3(relocate+loader,3,32768))]
    filesystem(raw, files+contents)
    Path('build/trench-run.dsk').write_bytes(image(raw))
    print('Single-sided +3 disk:', first, 'of 175 blocks used')
