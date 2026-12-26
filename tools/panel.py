"""Cabin instruments and the targeting computer's perspective views."""
from PIL import Image, ImageDraw
import numpy as np

# Narrow, square-cut stencil lettering for the enamel instrument legends.
LABELS = {
    'H': (17,17,31,17,17), 'U': (17,17,17,17,14),
    'L': (16,16,16,16,31), 'S': (15,16,14,1,30),
    'C': (15,16,16,16,15), 'O': (14,17,17,17,14),
    'R': (30,17,30,18,17), 'E': (31,16,30,16,31)
}


def digits():
    """Fourteen-pixel, mitred seven-segment instrument numerals."""
    rows = []
    for bars in ('abcdef', 'bc', 'abdeg', 'abcdg', 'bcfg', 'acdfg',
                 'acdefg', 'abc', 'abcdefg', 'abcdfg'):
        im = Image.new('1', (16,16))
        draw = ImageDraw.Draw(im)
        for key,y in [('a',1),('g',7),('d',13)]:
            if key in bars:
                draw.polygon([(3,y),(12,y),(11,y+1),(4,y+1)],1)
        for key,x,y in [('f',2,2),('b',12,2),('e',2,8),('c',12,8)]:
            if key in bars:
                draw.polygon([(x,y),(x+1,y+1),(x+1,y+4),(x,y+5)],1)
        rows.append(np.packbits(np.asarray(im),axis=1))
    return np.array(rows)


def console():
    im = Image.new('1',(256,48))
    d = ImageDraw.Draw(im)
    attr = np.full((6,32),7,np.uint8)
    # Sheet-metal shoulders meet a recessed optical display.
    for flip in (False,True):
        def line(*points):
            d.line([(255-x if flip else x,y) for x,y in points],1)
        line((0,2),(58,2),(67,10),(74,10),(74,39),(67,39),(60,46),(0,46))
        line((0,4),(57,4),(65,12),(72,12),(72,37),(65,37),(58,44),(0,44))
        line((62,0),(70,7),(74,7),(78,3),(78,1))
        line((76,9),(76,38))
        line((62,47),(70,41),(74,41),(78,45))
        for x in range(3,56,4):
            line((x,3),(x+1,3))
        for y in (16,31):
            line((2,y),(4,y))
        for x in (10,57):
            line((x,39),(x+4,39))
    for label, cx in [('HULL',39),('SCORE',217)]:
        start = cx - (len(label)*8-2)//2
        for n,ch in enumerate(label):
            for y,row in enumerate(LABELS[ch]):
                for x in range(5):
                    if row & (16>>x):
                        d.point((start+8*n+x,9+y),1)
    # The casing stays on both screens. Only ink attributes change on damage.
    for i in range(8):
        x = 8+8*i
        d.polygon([(x,21),(x+4,17),(x+5,17),(x+5,28),(x+2,31),(x,31)],1)
        d.line([(x,25),(x+5,25)],0)
        d.line([(x+1,34),(x+4,34)],1)
    attr[2:4,1:9] = 0x45
    attr[2:4,23:31] = 0x46
    attr[1:5,10:22] = 0x42
    # Alignment ticks above and below the glass.
    for x in range(83,174,8):
        d.line((x,4,x,6),1)
        d.line((x,41,x,43),1)
    for y in (1,45):
        d.line((81,y,174,y),1)
    for x in (126,129):
        d.line((x,3,x,7),1)
        d.line((x,40,x,44),1)
    attr[[0,5],10:22] = 2
    return np.packbits(np.asarray(im),axis=1),attr


def scope(pair, phase):
    """Looking along a projected trench, with moving transverse bulkhead ribs."""
    im = Image.new('1',(96,32))
    d = ImageDraw.Draw(im)
    def end(k, depth, side, height):
        width = 17 if k == 'N' else 28
        return round(47.5 + side*width/depth), round(14 + height/depth)
    def line(*p):
        d.line(p,1)
    # The visible width changes at the seam between the two sections.
    seam = 4.65 - phase*.98
    for side in (-1,1):
        for h in (-10,7,10,14):
            line(end(pair[0],.57,side,h), end(pair[0],seam,side,h),
                 end(pair[1],seam,side,h), end(pair[1],8,side,h))
        line((round(47.5 + side*9),31),(round(47.5 + side*1),16))
    for j in range(6):
        z = .72 + (j + (3-phase)*.25)*.99
        k = pair[int(z >= seam)]
        for side in (-1,1):
            line(end(k,z,side,-10),end(k,z,side,14))
        line(end(k,z,-1,14),end(k,z,1,14))
        if k == 'G' or (k == 'N' and j%2 == 0):
            line(end(k,z,-1,-10),end(k,z,1,-10))
    return np.packbits(np.asarray(im),axis=1)


def screen():
    screen = np.zeros(6912,np.uint8)
    screen[6144:] = 7
    pixels,attr = console()
    pixels[8:40,10:22] = scope('WW',0)
    for y,row in enumerate(pixels,144):
        o = (y & 192)*32 + (y & 7)*256 + (y & 56)*4
        screen[o:o+32] = row
    screen[6144+18*32:] = attr.ravel()
    return screen.tobytes()
