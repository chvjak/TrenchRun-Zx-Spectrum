"""Original 1-bit title lettering at the Spectrum's native resolution."""
import numpy as np
from PIL import Image, ImageDraw

TITLE = 'TRENCH RUN'
STYLES = ('gold', 'velocity', 'stencil')


def glyph(char):
    """16 by 16, four-pixel stems and mitred corners."""
    im = Image.new('1', (16, 16))
    pen = ImageDraw.Draw(im)
    def box(*p):
        pen.rectangle(p, 1)
    if char == 'T':
        box(0,0,15,3)
        box(6,4,9,15)
    if char == 'R':
        pen.polygon([(0,0),(12,0),(15,3),(15,7),(12,10),(10,10),
                     (15,15),(10,15),(5,10),(3,10),(3,15),(0,15)],1)
        pen.rectangle((4,4,11,6),0)
    if char == 'E':
        box(0,0,3,15)
        box(4,0,15,3)
        box(4,6,12,9)
        box(4,12,15,15)
    if char == 'N':
        box(0,0,3,15)
        box(12,0,15,15)
        pen.polygon([(0,0),(5,0),(15,14),(15,15),(10,15),(0,1)],1)
    if char == 'C':
        pen.polygon([(3,0),(15,0),(15,3),(4,3),(4,12),(15,12),
                     (15,15),(3,15),(0,12),(0,3)],1)
    if char == 'H':
        box(0,0,3,15)
        box(12,0,15,15)
        box(4,6,11,9)
    if char == 'U':
        pen.polygon([(0,0),(3,0),(3,11),(4,12),(11,12),(12,11),(12,0),
                     (15,0),(15,12),(12,15),(3,15),(0,12)],1)
    return np.asarray(im)


def artwork(style):
    """Return 16 pixel rows and two 32-cell attribute rows."""
    im = np.zeros((16,256),bool)
    attr = np.full((2,32),0x47,np.uint8)
    if style == 'gold':
        # Wide, close-set capitals. Join the T's cap to the first R and
        # sweep the tails of both Rs under the adjacent upright.
        for k, ch in enumerate(TITLE):
            x = 25 + 22*k - 10*(k > 6)
            shape = glyph(ch)[:,np.arange(20)*16//20]
            im[:,x:x+20] = shape
            if ch == 'R':
                im[12:,x+16:x+24] = 1
        im[:4,6:48] = 1
        im[-4:,230:250] = 1
        # Hollow the lettering by a pixel for a continuous gold keyline.
        solid = np.pad(im,1)
        im &= ~np.logical_and.reduce([solid[y:y+16,x:x+256] for y,x in
                                     ((0,1),(1,0),(1,2),(2,1))])
        attr[:] = 0x46
    elif style == 'velocity':
        for k, ch in enumerate(TITLE):
            x = 32 + 19*k
            im[:, x:x+16] = glyph(ch)
        im[8] = 0
        for y in (0,4,10,14):
            im[y:y+2, 6+y:30] = 1
            im[y:y+2, 222:246-y] = 1
        for y in range(16):
            im[y] = np.roll(im[y],(15-y)//3)
        attr[1] = 0x45
    elif style == 'stencil':
        for k, ch in enumerate(TITLE):
            x = 34 + k*19 - 3*(k > 6)
            if ch == ' ':
                continue
            shape = glyph(ch).copy()
            if ch in 'UCR':
                shape[:,7:9] = False
            if ch in 'EH':
                shape[6:10,7:9] = False
            if ch == 'N':
                shape[7:9,4:12] = False
            if ch == 'T':
                shape[4] = False
            im[:,x:x+16] = shape
        for y in range(16):
            dx = min(y,15-y)
            for x in (8,15):
                im[y,x+dx:x+dx+4] = im[y,252-x-dx:256-x-dx] = True
        attr[:,:18] = 0x47
        attr[:,18:] = attr[:,:4] = 0x42
    else:
        raise ValueError(style)
    return np.packbits(im,axis=1),attr


def data(style):
    rows, colour = artwork(style)
    return rows.tobytes() + colour.tobytes()


def previews():
    from zx import PAL
    rows = []
    for style in STYLES:
        bits, colours = artwork(style)
        pixels = np.unpackbits(bits, axis=1)
        ink = np.repeat(np.repeat(colours, 8, axis=0), 8, axis=1)
        rows.append(PAL[np.where(pixels, (ink & 7) + 8, 0)])
    sheet = np.zeros((28 * len(rows), 256, 3), np.uint8)
    for i, row in enumerate(rows):
        sheet[28*i+6:28*i+22] = row
    Image.fromarray(sheet).resize((1024, len(sheet)*4), Image.Resampling.NEAREST).save('dist/title-options.png')
