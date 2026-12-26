"""Pre-render small high-contrast flyovers and distant structures for the open sky."""
from math import sin, cos, pi
import numpy as np
from PIL import Image, ImageDraw

# Work in the upper 64 pixels of the overscan canvas. Store only nonempty
# 8x8 cells, with the original canvas position so the camera can pan.
S = 4


def render(kind, frame):
    image = Image.new("L", (288*S, 64*S))
    draw = ImageDraw.Draw(image)
    u = frame / 15
    if kind == 2:
        # A stepped communications tower on the approaching right rim.
        depth = 10.1 - frame * .45
        def project(p):
            x, y, z = p
            return (144 + 100*(x+1.16)/(depth+z), 96 - 100*(y-.52)/(depth+z))
    else:
        # Perspective approach. The bank reverses as the craft crosses the axis.
        depth = 1.32 - .61*u
        direction = 1 if kind == 0 else -1
        angle = direction * (.53 - .93*u)
        yaw = direction * .56
        def project(p):
            x, y, z = p
            if kind == 1: y -= z*.55
            x, z = x*cos(yaw)+z*sin(yaw), z*cos(yaw)-x*sin(yaw)
            x, y = x*cos(angle)-y*sin(angle), x*sin(angle)+y*cos(angle)
            return (144 + (direction*(u-.53)*126+x)/(depth+z*.006),
                    96 - (53+2*u+y)/(depth+z*.006))

    def poly(pts, ink=255):
        draw.polygon([(round(x*S), round(y*S)) for x,y in map(project, pts)], ink)

    def slab(x0,x1,y0,y1,z0,z1):
        poly([(x0,y0,z0),(x0,y0,z1),(x0,y1,z1),(x0,y1,z0)],130)
        poly([(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0)])

    if kind == 0:
        # Split swept fins, a transverse spar and a faceted central pod.
        for side in (-1,1):
            x = side*7
            poly([(x,-6,-2),(x,-3,3),(x,4,4),(x,6,-2),(x,0,-.8)])
            poly([(x,-6,-2),(x+.95,-6,-2),(x+.95,6,-2),(x,6,-2)])
            poly([(x,-3,.5),(x,2,2),(x,3,1)],0)
        poly([(-7,-.9,0),(7,-.9,0),(7,.9,0),(-7,.9,0)])
        for r, shade in ((3.85,255),(2.3,0),(1,255)):
            poly([(r*cos(i*pi/4),r*sin(i*pi/4),-1.8) for i in range(8)],shade)
    elif kind == 1:
        for side in (-1,1):
            poly([(0,1.3,-7),(side*10,-2.8,5),(side*2,0,3)])
            poly([(side*8,-2,4),(side*10,-2.8,5),(side*9,1,6)])
            x = side*3
            slab(x-1,x+1,-1.2,1.2,-2,4)
        poly([(0,1.8,-8),(2.1,1,1),(0,3,6),(-2.1,1,1)])
        poly([(0,.9,-6),(.9,1,-1),(-.9,1,-1)],0)
    else:
        slab(2.12,2.95,2.9,5.25,0,.9)
        slab(2.24,2.80,5.25,5.95,.1,.75)
        slab(2.37,2.46,5.95,6.85,.3,.38)
        slab(2.62,2.70,5.95,6.36,.3,.38)
        for y in (4.1,4.35,4.6,5.46):
            poly([(2.17,y,0),(2.88,y,0),(2.88,y+.12,0),(2.17,y+.12,0)],0)
    pix = np.asarray(image.resize((288,64), Image.Resampling.BOX))
    threshold = np.where(np.indices(pix.shape).sum(0)%2, 154, 84)
    y,x = np.indices(pix.shape)
    return (pix >= threshold) & (abs(x-144) < (96-y)*1.09)


def sequence(day):
    """Fighters use exact scanline masks. Towers use the existing daylight tiles."""
    frames = []
    library = np.unpackbits(day[0], axis=1).astype(int)
    for kind in range(3):
        for frame in range(16):
            raw = np.packbits(render(kind, frame), axis=1).reshape(8, 8, 36)
            cells = bytearray()
            for y, x in zip(*raw.any(1).nonzero()):
                if not 4 <= x < 32:
                    continue
                lines = raw[y, :, x]
                if kind == 2:
                    bits = np.unpackbits(lines).astype(int)
                    cost = (library != bits).sum(1) + abs(library.sum(1) - bits.sum())*.4
                    tile = int(cost.argmin())
                    if library[tile].any():
                        cells.extend((int(y*32+x), tile))
                else:
                    cells.append(int(y*32+x))
                    cells.append(int(np.packbits(lines != 0)[0]))
                    cells.extend(lines[lines != 0].tobytes())
            frames.append(bytes(cells))
    return frames


def star_tracks():
    # Project both layers once. Each frame has constant size. Positions are
    # stored as offsets into the upper screen third, just like flyovers.
    far = [(44,9),(69,47),(74,44),(91,18),(123,4),(117,57),(134,33),
           (158,39),(163,48),(166,41),(186,12),(208,23)]
    near = [(61,36),(98,6),(105,51),(142,23),(147,20),(173,56),(194,2)]
    def track(seeds):
        out = bytearray()
        for phase in range(64):
            for seed, start in seeds:
                y = (start - phase) % 64
                shift = (63-y) // 4
                x = seed + 16 + (shift if seed >= 128 else -shift)
                assert 4 <= x//8 < 32
                # Keep the original three RRCAs: both the cell and the
                # scanline used the bottom three bits of the phase.
                out.extend((y%8*32 + x//8, 128 >> (x%8)))
        return bytes(out)
    return track(far), track(near)
