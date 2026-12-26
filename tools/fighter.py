"""Fighter in rear-view pixel units. Positive Z runs forward from the wing roots."""
from dataclasses import dataclass
import numpy as np
import canyon


@dataclass(frozen=True)
class Part:
    # Each part has an aft profile (polygon or circular section), a depth
    # interval, a surface reflectance and optional clipping planes.
    profile: tuple
    aft: float
    fore: float
    albedo: float
    outline: float
    cuts: tuple = ()
    hot: bool = False

    def solid(self):
        points = self.profile
        if len(points) == 3:
            points = canyon.ngon(*points, n=12, t=np.pi/12)
        # Model units are one full sprite width. Screen Y points down.
        poly = [(x/56, -y/56) for x,y in points]
        if sum(x*v-y*u for (x,y),(u,v) in zip(poly, poly[1:]+poly[:1])) < 0:
            poly.reverse()
        planes, albedo, glow = canyon.prism(2, poly, self.aft/56, self.fore/56,
                                            self.albedo, 1.0 if self.hot else 0.)
        for normal in self.cuts:
            p = np.array(normal, np.float32)
            p[3] /= 56
            planes = np.vstack((planes, p/np.linalg.norm(p[:3])))
        return planes, albedo, glow


def airframe():
    # Draw order is back to front for the orthographic sprite. The film
    # traces against these same profiles extruded along the flight axis.
    for side in (-1, 1):
        for up in (-1, 1):
            wing = tuple((side*x, up*y) for x,y in ((4,1),(25,8.7),(25,10.4),(5,4.8)))
            tip = tuple((side*x, up*y) for x,y in ((24,7.3),(26.5,7.3),(26.5,11.7),(24,11.7)))
            yield Part(wing, -6, 12, 1., 1., ((side*.55,0,1,16),))
            # Bevel the tip housings into long, narrow forward barrels.
            yield Part(tip, -9, 22, .88, .9, ((side*19,0,1,510),(-side*19,0,1,-446),
                                             (0,up*10,1,122),(0,-up*10,1,-68)))
    taper = ((7,0,1,48),(-7,0,1,48),(0,5,1,48),(0,-7,1,48))
    yield Part(((-5,-2),(-2,-7),(2,-7),(5,-2),(5,2),(3,5),(-3,5),(-5,2)),
               -10, 44, .92, .8, taper)
    yield Part(((-2,-5),(2,-5),(3,-2),(-3,-2)), -10.3, -9.9, .06, .1)
    yield Part(((-3,0),(3,0),(2,3),(-2,3)), -10.3, -9.9, .04, .1)
    for x in (-8, 8):
        for y in (-4, 4):
            yield Part((x,y,3.35), -14, 11, .96, .9)
            yield Part((x,y,2.25), -14.5, -13.9, .035, .05)
            yield Part((x,y,1.15), -14.8, -14.4, 1., .05, hot=True)


PARTS = tuple(airframe())
