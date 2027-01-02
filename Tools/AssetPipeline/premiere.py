"""The way into a film theatre on the night of a premiere (A Star Is Born, 1937), built after the pictures of the film.

Same rules as in places.py: game coordinates, metres, Y up, and the camera usually looks towards -Z.
"""
import math
import random

import numpy as np

from crowd import Crowd
from film_places import drape
import paintings
from places import balls, letters, painting, plain, shape, sheet, tubes, wall
from set_layouts import glowing, mark, practical
from streets import front, leaves
from tower import disc
import stagekit as kit


def rounded(b, material, parts, item, power=0.55, sides=28, casts=True, baked=True):
    """Boxes with round edges, as the body of an old car is made of: (middle, size, [power])."""
    out, count = [[] for _ in range(5)], 0
    u, v = np.meshgrid(np.linspace(-math.pi, math.pi, sides + 1), np.linspace(-math.pi / 2, math.pi / 2, sides // 2 + 1))

    def bent(values, k):
        return np.sign(values) * np.abs(values) ** k
    for middle, size, *more in parts:
        k = more[0] if more else power
        n_ = 2 - k
        p = np.stack([bent(np.cos(v), k) * bent(np.cos(u), k), bent(np.sin(v), k), bent(np.cos(v), k) * bent(np.sin(u), k)], -1).reshape(-1, 3) * np.asarray(size) / 2
        n = np.stack([bent(np.cos(v), n_) * bent(np.cos(u), n_), bent(np.sin(v), n_), bent(np.cos(v), n_) * bent(np.sin(u), n_)], -1).reshape(-1, 3) / np.asarray(size)
        t = np.stack([-np.sin(u), np.zeros_like(u), np.cos(u)], -1).reshape(-1, 3)
        i = (np.arange(u.shape[0] - 1)[:, None] * u.shape[1] + np.arange(u.shape[1] - 1)).reshape(-1)
        a, c = i, i + u.shape[1]
        out[0].append(p + np.asarray(middle, float)), out[1].append(kit.normalize(n)), out[2].append(t), out[3].append(np.stack([u, v], -1).reshape(-1, 2)), out[4].append(np.concatenate([np.stack([a, c, c + 1], 1), np.stack([a, c + 1, a + 1], 1)]) + count)
        count += len(p)
    shape(b, material, *(np.concatenate(v) for v in out), item, casts, baked)


def star_flowers(r, spots, size=0.115):
    """Poinsettias: a star of large red leaves over a ring of green ones. Gives the red and the green leaves, and the small yellow middles."""
    red, green, middles = [], [], []
    for x, y, z in spots:
        lean = (r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3))
        for ring_, (many, long, rise, leaf) in enumerate(((5, 0.62, 0.50, red), (7, 1.0, 0.18, red), (6, 1.05, -0.25, green))):
            for k in range(many):
                a = 2 * math.pi * (k + 0.5 * ring_) / many + r.uniform(-0.15, 0.15)
                s = size * long * r.uniform(0.85, 1.12)
                way = np.array((math.cos(a), rise + lean[0] * math.cos(a) + lean[1] * math.sin(a), math.sin(a)))
                at = np.array((x, y - 0.014 * ring_, z))
                leaf.append((at + way * 0.008, at + way * s, s * 0.52))
        middles += [(x + r.uniform(-0.008, 0.008), y + 0.016, z + r.uniform(-0.008, 0.008)) for _ in range(3)]
    return red, green, middles


def shrub(r, x, z, radius, high, count, long, foot=0.1, point=0.0):
    """The outer leaves of a dense bush, one over the other like feathers. `point` draws it out into a cypress."""
    out = []
    for i in range(count):
        v = (i + 0.5) / count
        a, y = i * 2.39996 + r.uniform(-0.2, 0.2), v ** 0.85
        wide = math.sqrt(max(0.0, 1 - (2 * y - 1) ** 2)) * (1 - point * 0.75 * y) * r.uniform(0.80, 1.06) * (1 + 0.12 * math.sin(3 * a + 5 * y))
        at = np.array((x + math.cos(a) * radius * wide, foot + y * high, z + math.sin(a) * radius * wide))
        way = np.array((math.cos(a) * 0.75, 0.55 + 0.9 * point, math.sin(a) * 0.75)) + np.array([r.uniform(-0.35, 0.35) for _ in range(3)])
        way /= np.linalg.norm(way)
        out.append((at, at + way * long * r.uniform(0.7, 1.25), long * 0.42))
    return out


class Premiere:
    """The forecourt of a large theatre, late in the evening: a green roof of cloth from the kerb to the doors, a crowd behind a rope, and a microphone
    for the whole world. In the film it is Grauman's in Hollywood, on the spot. Ours is a theatre of our own; the awning, the plants, the slabs and the
    microphone stand where the film shows them."""
    name, note, is_exterior = "A premiere in Hollywood, 1937", "A green awning from the street to the theatre, poinsettias, a crowd behind a rope, and a microphone for the radio.", True
    low, high, centre = [-4.4, 0.2, -13.6], [10.6, 5.2, 5.0], [0.6, 1.6, 1.2]
    mirror = None
    facing, sun = 180, {"latitude": 34, "dayOfYear": 110}
    probes = {"low": [-4.3, 0.3, -12.8], "high": [4.3, 4.3, 4.9], "spacing": 1.15, "rays": 128, "patch": 0.5}
    # Half the width of the awning, how high its edge and its ridge are, from where to where it goes; the slab with the two footprints.
    HALF, EAVE, RIDGE, FAR, NEAR, SLAB = 1.55, 2.42, 2.98, -14.0, 0.1, (-0.28, -3.05)
    marks = [mark("car", "Where the car stopped", -0.25, -8.6, 0), mark("carB", "Beside her, where the car stopped", 0.22, -8.75, 0), mark("slab", "Before the slab", -0.30, -3.95, 4), mark("slabB", "Beside her, before the slab", 0.10, -4.08, -14),
             mark("stand", "Behind the microphone, on his arm", -0.42, 1.08, 76), mark("standB", "Beside her, behind the microphone", -0.35, 0.58, 68), mark("mike", "At the microphone", 0.12, 1.24, 89), mark("announcer", "On the other side of the microphone", 1.40, 0.80, -69), mark("lettie", "With her back to the camera", 1.50, 2.22, -118),
             mark("rope", "At the rope", -2.05, -6.2, -90), mark("doors", "Before the doors", 0.5, 4.2, 180), mark("plants", "Before the bushes", -2.55, 2.2, 90), mark("press", "Where the press stands", 3.2, 2.9, -140), mark("walk", "Under the awning", 0.05, -6.1, 0)]
    practicals = [practical("awning", "Lamps under the awning, near the doors", [0, 2.74, -3.3], [0, -1, 0], (0.5, 3.4), 7000, 3000, 140, shadow=False, many=True),
                  practical("awningB", "Lamps under the awning, in the middle", [0, 2.74, -6.7], [0, -1, 0], (0.5, 3.4), 7000, 3000, 140, shadow=False, many=True),
                  practical("awningC", "Lamps under the awning, near the street", [0, 2.74, -10.1], [0, -1, 0], (0.5, 3.4), 7000, 3000, 140, shadow=False, many=True),
                  practical("arc", "An arc lamp on a stand", [3.55, 3.35, -0.9], [-3.2, -1.75, 2.35], (0.34, 0.34), 16000, 3600, 46, shadow=True),
                  practical("beam", "An arc lamp beside the doors", [-2.3, 2.55, 4.3], [2.2, -1.2, -9.7], (0.34, 0.34), 13000, 3600, 20, shadow=True),
                  practical("foot", "Lamps at the foot of the wall", [-4.0, 0.35, 1.3], [-0.45, 1, 0], (0.3, 4.6), 5200, 2900, 130, shadow=False, many=True),
                  practical("marquee", "Lamps of the theatre", [0, 3.55, 4.95], [0, -0.75, -1], (5.0, 0.3), 9000, 2950, 160, shadow=False, many=True),
                  practical("street", "Lights of the street", [0, 4.6, -15.4], [0, -0.55, 1], (6.0, 0.5), 16000, 3400, 150, shadow=False, many=True)]

    def build(self, b, lib):
        r = random.Random(1937)
        concrete = lib.surface("concrete_wall_008", tint=[0.72, 0.68, 0.62], metallic=0, paint="walls")
        stucco = lib.surface("plastered_wall_02", tint=[0.72, 0.62, 0.50], metallic=0, paint="walls")
        paving = lib.surface("grey_plaster_03", tint=[0.64, 0.79, 1.08], metallic=0, paint="floor", model="ground", wet=0.10)
        asphalt = lib.surface("asphalt_02", tint=[0.7, 0.7, 0.7], model="ground", wet=0.25)
        cloth = lib.surface("cotton_jersey", tint=[0.035, 0.155, 0.085], metallic=0, model="fabric", doubleSided=True)
        green, brass = plain("green paint", [0.030, 0.125, 0.070], 0.42, paint="trim"), plain("brass", [0.72, 0.52, 0.22], 0.28, 1.0)
        black, chrome = plain("black lacquer", [0.012, 0.012, 0.014], 0.10), plain("chrome", [0.72, 0.73, 0.75], 0.10, 1.0)
        m = {"concrete": concrete, "stucco": stucco, "paving": paving, "cloth": cloth, "green": green, "brass": brass, "black": black, "chrome": chrome, "iron": plain("dark iron", [0.05, 0.048, 0.045], 0.5, 0.7),
             "red": plain("red lacquer", [0.33, 0.028, 0.022], 0.28, paint="doors"), "velvet": {**cloth, "name": "red velvet", "tint": [0.30, 0.022, 0.028]}, "leaf": plain("dark leaves", [0.020, 0.052, 0.024], 0.55),
             "fresh": plain("green leaves", [0.045, 0.125, 0.040], 0.5), "poinsettia": plain("red leaves", [0.62, 0.030, 0.026], 0.6), "yellow": plain("yellow leaves", [0.50, 0.36, 0.045], 0.6)}

        self.ground(b, lib, m, paving, asphalt)
        self.awning(b, m)
        self.plants(b, m, r)
        self.walls(b, m, r)
        self.theatre(b, lib, m)
        self.microphone(b, m, 0.60, 1.33)
        self.ropes(b, m)
        self.lamp(b, m, 3.72, -1.02, (3.55, 3.35, -0.9), (-3.2, -1.75, 2.35), "arc")
        # The one that goes before them down the awning. It stands where no camera of the film looks.
        self.lamp(b, m, -2.36, 4.42, (-2.3, 2.55, 4.3), (2.2, -1.2, -9.7), "beam")
        self.searchlight(b, m, 5.6, -16.6)
        self.street(b, lib, m, r)
        self.car(b, m, -0.15, -15.9)
        self.people(b, lib, r)

    def ground(self, b, lib, m, paving, asphalt):
        """Large grey slabs, one of them with a name in it, then the kerb and the street."""
        kerb, e = -14.6, 5.2
        sx, sz = self.SLAB
        w, d = 1.16, 0.92
        x0, x1, z0, z1 = sx - w / 2, sx + w / 2, sz - d / 2, sz + d / 2
        b.quads(paving, [[(-e, 0, z0), (e, 0, z0), (e, 0, kerb), (-e, 0, kerb)], [(-e, 0, 6.2), (e, 0, 6.2), (e, 0, z1), (-e, 0, z1)], [(e, 0, 6.2), (11.2, 0, 6.2), (11.2, 0, -2.2), (e, 0, -2.2)], [(-e, 0, z1), (x0, 0, z1), (x0, 0, z0), (-e, 0, z0)], [(x1, 0, z1), (e, 0, z1), (e, 0, z0), (x1, 0, z0)]], item="ground", tile=2.4)
        b.quads(asphalt, [[(-30, 0, kerb), (30, 0, kerb), (30, 0, -26), (-30, 0, -26)]], item="ground", tile=2.8)
        pressed = lib.temporary / "painted_good_luck_nor.png"
        paintings.ALL["painted_good_luck_nor"]().save(pressed)
        wet = {**painting(lib, "painted_good_luck", roughness=0.8), "name": "painted good luck", "normal": lib.texture(pressed, "normal", 2048)}
        # Whoever comes from the street can read it.
        sheet(b, wet, [(x1, 0, z0), (x0, 0, z0), (x0, 0, z1), (x1, 0, z1)], "slab with footprints", casts=False)
        joint = plain("joints", [0.085, 0.082, 0.078], 0.95)
        rows = [z1 + 0.92 * k for k in range(0, 11)] + [z0 - 0.92 * k for k in range(0, 12)]
        lines = [[(-e, 0.002, z + 0.006), (e, 0.002, z + 0.006), (e, 0.002, z - 0.006), (-e, 0.002, z - 0.006)] for z in rows if kerb < z < 6.1]
        lines += [[(e, 0.002, z + 0.006), (11.2, 0.002, z + 0.006), (11.2, 0.002, z - 0.006), (e, 0.002, z - 0.006)] for z in rows if -2.0 < z < 6.1]
        lines += [[(x - 0.006, 0.002, 6.2), (x + 0.006, 0.002, 6.2), (x + 0.006, 0.002, -2.0), (x - 0.006, 0.002, -2.0)] for x in [x0 + 1.16 * k for k in range(4, 11)] if e < x < 11.2]
        lines += [[(x - 0.006, 0.002, 6.2), (x + 0.006, 0.002, 6.2), (x + 0.006, 0.002, kerb), (x - 0.006, 0.002, kerb)] for x in [x0 + 1.16 * k for k in range(-4, 6)] if -e < x < e]
        b.quads(joint, lines, item="joints", tile=0, casts=False, baked=False)
        b.boxes(m["concrete"], [((0, -0.03, kerb - 0.08), (60, 0.10, 0.17))], item="kerb", tile=1.4)

    def awning(self, b, m):
        """A roof of green cloth on green poles, with bulbs under its ridge."""
        half, eave, ridge, far, near = self.HALF, self.EAVE, self.RIDGE, self.FAR, self.NEAR
        poles = np.linspace(far, near, 8)
        tubes(b, m["green"], [([(s * half, 0, z), (s * half, eave, z)], 0.034) for s in (-1, 1) for z in poles] + [([(s * half, eave, far), (s * half, eave, near)], 0.026) for s in (-1, 1)]
              + [([(-half, eave, z), (0, ridge - 0.03, z), (half, eave, z)], 0.022) for z in poles] + [([(0, ridge - 0.03, far), (0, ridge - 0.03, near)], 0.022)], "awning", 12)
        for s in (-1, 1):
            for z in poles:
                b.turned(m["green"], (s * half, 0, z), [(0.085, 0), (0.085, 0.02), (0.05, 0.05), (0.036, 0.09)], sides=14, item="awning", baked=False)
        # The cloth hangs a little between the bars that carry it.
        columns, rows = 13, 64
        u, v = np.meshgrid(np.linspace(-1, 1, columns), np.linspace(0, 1, rows))
        z = far - 0.25 + v * (near - far + 0.5)
        between = ((z - far) / (near - far) * 7) % 1
        sag = 0.035 * np.sin(np.pi * np.clip(between, 0, 1)) * (1 - np.abs(np.abs(u) * 2 - 1))
        p = np.stack([u * (half + 0.06), ridge - (ridge - eave) * np.abs(u) - sag + 0.02, z], -1)
        self.net(b, m["cloth"], p, "awning cloth")
        for s in (-1, 1):  # the edge that hangs down, cut in waves
            t = np.linspace(far - 0.25, near + 0.25, 176)
            wave = np.abs(np.sin(np.pi * (t - far) / 0.30))
            p = np.stack([np.stack([np.full_like(t, s * (half + 0.06) + 0.008 * np.sin(t * 9) * k), eave + 0.02 - k * (0.17 + 0.075 * wave), t], -1) for k in np.linspace(0, 1, 5)])
            self.net(b, m["cloth"], p if s > 0 else p[:, ::-1], "awning cloth")
        t = np.linspace(-1, 1, 40)
        p = np.stack([np.stack([t * (half + 0.06), ridge + 0.02 - (ridge - eave) * np.abs(t) - k * (0.18 + 0.07 * np.abs(np.sin(np.pi * t * 5.5))), np.full_like(t, near + 0.25)], -1) for k in np.linspace(0, 1, 5)])
        self.net(b, m["cloth"], p, "awning cloth")
        bulbs = np.arange(far + 0.7, near, 0.98)
        for name, low, high in (("awning", -5.0, 9), ("awningB", -8.4, -5.0), ("awningC", -99, -8.4)):
            balls(b, glowing(f"{name} bulbs", [84, 43, 16], name), [(0, ridge - 0.16, q) for q in bulbs if low <= q < high], 0.042, "awning bulbs", 12, casts=False)
        tubes(b, m["brass"], [([(0, ridge - 0.03, q), (0, ridge - 0.11, q)], 0.014) for q in bulbs], "awning bulbs", 8, casts=False)

    @staticmethod
    def net(b, material, points, item, tile=0.8):
        """A cloth through a net of points."""
        rows, columns = points.shape[:2]
        along, down = np.gradient(points, axis=1), np.gradient(points, axis=0)
        n, t = kit.normalize(np.cross(along, down).reshape(-1, 3)), kit.normalize(along.reshape(-1, 3))
        if n[:, 1].mean() < 0 or (abs(n[:, 1].mean()) < 0.1 and (n * (points.reshape(-1, 3) * (1, 0, 1) - (0, 0, -7))).sum(1).mean() < 0):
            n, flip = -n, True
        else:
            flip = False
        uv = np.stack([np.cumsum(np.r_[0, np.linalg.norm(np.diff(points[0], axis=0), axis=1)])[None].repeat(rows, 0), np.cumsum(np.r_[0, np.linalg.norm(np.diff(points[:, 0], axis=0), axis=1)])[:, None].repeat(columns, 1)], -1).reshape(-1, 2) / tile
        i = (np.arange(rows - 1)[:, None] * columns + np.arange(columns - 1)).reshape(-1)
        f = np.concatenate([np.stack([i, i + 1, i + columns + 1], 1), np.stack([i, i + columns + 1, i + columns], 1)])
        shape(b, material, points.reshape(-1, 3), n, t, uv, f[:, ::-1] if flip else f, item)

    def plants(self, b, m, r):
        """Green boxes between the poles, full of poinsettias, and more of them at the foot of the wall."""
        poles, red, green, middles, boxes, earth = np.linspace(self.FAR, self.NEAR, 8), [], [], [], [], []
        for s in (-1, 1):
            for z0, z1 in zip(poles, poles[1:]):
                if s > 0 and z1 > -1.5:
                    continue  # here they come out to the microphone
                x, z, long = s * (self.HALF + 0.22), (z0 + z1) / 2, z1 - z0 - 0.34
                boxes += [((x, 0.23, z), (0.34, 0.40, long)), ((x, 0.43, z), (0.39, 0.045, long + 0.05)), ((x, 0.04, z), (0.39, 0.08, long + 0.05))]
                earth.append(((x, 0.435, z), (0.30, 0.04, long - 0.06)))
                spots = [(x + r.uniform(-0.12, 0.12), r.uniform(0.60, 0.78), z + long * ((k + 0.5) / 9 - 0.5) + r.uniform(-0.05, 0.05)) for k in range(9)]
                for part, more in zip((red, green, middles), star_flowers(r, spots)):
                    part += more
                for _ in range(26):
                    a, f = r.uniform(0, 6.28), np.array((x + r.uniform(-0.12, 0.12), r.uniform(0.44, 0.60), z + r.uniform(-long / 2, long / 2)))
                    green.append((f, f + np.array((math.cos(a) * 0.13, 0.05, math.sin(a) * 0.13)), 0.065))
        bed = [(-3.55 + r.uniform(-0.22, 0.30), r.uniform(0.34, 0.62), -0.9 + 0.20 * k + r.uniform(-0.07, 0.07)) for k in range(27)]
        for part, more in zip((red, green, middles), star_flowers(r, bed, 0.125)):
            part += more
        b.boxes(m["green"], boxes, item="planters", tile=1.0), b.boxes(plain("earth", [0.05, 0.035, 0.025], 0.95), earth, item="planters", baked=False)
        leaves(b, m["poinsettia"], red, "poinsettias"), leaves(b, m["fresh"], green, "poinsettias"), balls(b, m["yellow"], middles, 0.009, "poinsettias", 6, casts=False)
        # Dark bushes behind the one who speaks, with a few that bloom yellow.
        dark, bright = [], []
        hedge, low = ((-4.05, -0.55, 0.55, 2.3, 0.5), (-4.15, 0.55, 0.62, 2.9, 0.6), (-3.95, 1.62, 0.60, 2.1, 0.3), (-4.52, 1.08, 0.62, 2.7, 0.5), (-4.15, 2.72, 0.62, 2.8, 0.6), (-4.0, 3.75, 0.55, 2.2, 0.4)), ((-3.62, 0.05), (-3.58, 2.20), (-3.60, 3.30))
        for x, z, radius, high, point in hedge:
            dark += shrub(r, x, z, radius, high, int(430 * high * radius), 0.17, point=point)
        for x, z in low:
            bright += shrub(r, x, z, 0.34, 0.95, 170, 0.11)
        leaves(b, m["leaf"], dark, "bushes"), leaves(b, m["yellow"], bright, "bushes")
        cores = [((x, 0.1 + high * 0.46, z), (radius * 1.55, high * 0.86, radius * 1.55), 0.9) for x, z, radius, high, _ in hedge] + [((x, 0.1 + 0.95 * 0.46, z), (0.52, 0.82, 0.52), 0.9) for x, z in low]
        rounded(b, plain("inside of a bush", [0.010, 0.020, 0.011], 0.95), cores, "bushes", sides=12)

    def walls(self, b, m, r):
        """The high walls of the forecourt, which curve up to the front of the theatre, with a coping and a few posts. On the right it opens into a yard:
        no camera of the film looks there, and a crew has to stand somewhere."""
        for s in (-1, 1):
            side, x = ("x" if s < 0 else "-x"), s * 5.0
            end = 6.2 if s < 0 else -2.1
            middle, long = (end - 12.6) / 2, end + 12.6
            wall(b, m["stucco"], side, x, -12.6, end, 0, 4.6, (), "walls", 2.4)
            b.boxes(m["concrete"], [((x, 4.66, middle), (0.42, 0.16, long + 0.1)), ((x, 4.52, middle), (0.30, 0.12, long + 0.1)), ((x - s * 0.04, 0.22, middle), (0.16, 0.44, long))], item="coping", tile=1.6)
            for z in (-12.6, -8.6, -4.6, -0.6, 3.4) if s < 0 else (-12.6, -8.6, -4.6, -2.1):
                b.boxes(m["concrete"], [((x - s * 0.06, 2.3, z), (0.34, 4.6, 0.46)), ((x - s * 0.06, 4.86, z), (0.46, 0.24, 0.58)), ((x - s * 0.06, 0.26, z), (0.44, 0.52, 0.58))], item="wall posts", tile=1.2)
                b.turned(m["green"], (x - s * 0.06, 4.98, z), [(0.20, 0), (0.20, 0.05), (0.13, 0.09), (0.16, 0.16), (0.17, 0.26), (0.10, 0.38), (0.03, 0.47), (0.001, 0.50)], sides=18, item="wall posts", baked=False)
        wall(b, m["stucco"], "z", -2.1, 5.0, 11.2, 0, 4.6, (), "walls", 2.4), wall(b, m["stucco"], "-z", 5.6, 5.0, 11.2, 0, 7.6, (), "walls", 2.4)
        b.boxes(m["concrete"], [((8.1, 4.66, -2.1), (6.3, 0.16, 0.42)), ((8.1, 4.52, -2.1), (6.3, 0.12, 0.30)), ((8.1, 0.22, -2.06), (6.2, 0.44, 0.16)), ((8.1, 0.22, 5.56), (6.2, 0.44, 0.16))], item="coping", tile=1.6)
        # Lamps along the foot of the wall on the left, hidden behind the plants.
        b.boxes(m["iron"], [((-4.62, 0.10, z), (0.20, 0.14, 0.34)) for z in np.arange(-0.6, 3.6, 0.8)], item="foot lamps", baked=False)
        b.boxes(glowing("foot lamp glass", [20, 14, 8], "foot"), [((-4.62, 0.172, z), (0.15, 0.006, 0.28)) for z in np.arange(-0.6, 3.6, 0.8)], item="foot lamps", casts=False, baked=False)

    def theatre(self, b, lib, m):
        """The front of the theatre: three pairs of doors between red columns, under a roof with the sign. The film shows it from elsewhere, so this one is ours."""
        z, h = 5.6, 7.6
        wall(b, m["stucco"], "-z", z, -5.0, 5.0, 0, h, [(-2.55, 2.55, 0, 2.5)], "theatre front", 2.4)
        glass = {"name": "door glass", "model": "glass", "tint": [0.9, 0.92, 0.9], "roughness": 0.03, "metallic": 0, "opacity": 0.12}
        frames, panes, handles = [], [], []
        for k in range(6):
            x = -2.55 + 0.85 * (k + 0.5)
            frames += [((x - 0.37, 1.2, z + 0.02), (0.07, 2.4, 0.06)), ((x + 0.37, 1.2, z + 0.02), (0.07, 2.4, 0.06)), ((x, 0.16, z + 0.02), (0.80, 0.32, 0.055)), ((x, 2.36, z + 0.02), (0.80, 0.10, 0.055)), ((x, 1.05, z + 0.02), (0.72, 0.05, 0.05))]
            panes.append([(x + 0.335, 0.32, z + 0.02), (x - 0.335, 0.32, z + 0.02), (x - 0.335, 2.31, z + 0.02), (x + 0.335, 2.31, z + 0.02)])
            handles.append(([(x + (0.28 if k % 2 == 0 else -0.28), y, z - 0.035) for y in (0.95, 1.35)], 0.011))
        b.boxes(m["red"], frames, item="theatre doors", tile=1.0), b.quads(glass, panes, item="theatre doors", tile=0, casts=False, baked=False), tubes(b, m["brass"], handles, "theatre doors", 10)
        b.boxes(m["concrete"], [((0, 2.60, z - 0.05), (5.5, 0.20, 0.26)), ((-2.68, 1.25, z - 0.05), (0.26, 2.5, 0.26)), ((2.68, 1.25, z - 0.05), (0.26, 2.5, 0.26))], item="theatre front", tile=1.2)
        # The hall behind them is lit.
        b.quads(glowing("light of the hall", [3.4, 2.4, 1.3]), [[(2.9, 0, z + 1.6), (-2.9, 0, z + 1.6), (-2.9, 2.9, z + 1.6), (2.9, 2.9, z + 1.6)]], item="hall", casts=False, baked=True)
        b.quads(m["velvet"], [[(3.0, 0.004, z + 0.06), (3.0, 0.004, z + 1.6), (-3.0, 0.004, z + 1.6), (-3.0, 0.004, z + 0.06)][::-1]], item="hall", tile=1.0, baked=False)
        for x in (-3.55, 3.55):
            b.turned(m["red"], (x, 0, z - 0.55), [(0.34, 0), (0.34, 0.20), (0.27, 0.26), (0.235, 0.34), (0.22, 2.0), (0.205, 4.1), (0.23, 4.16), (0.29, 4.24)], sides=32, item="columns")
            b.boxes(m["concrete"], [((x, 4.32, z - 0.55), (0.72, 0.16, 0.72))], item="columns", tile=1.0)
        # The roof over the doors, with bulbs round its edge and the sign on it.
        y, deep = 3.75, 1.15
        b.boxes(m["green"], [((0, y, z - deep / 2), (7.9, 0.34, deep)), ((0, y + 0.95, z - 0.12), (7.3, 1.35, 0.16))], item="marquee", tile=1.0)
        b.boxes(m["brass"], [((0, y + 0.19, z - deep), (7.98, 0.04, 0.05)), ((0, y - 0.18, z - deep), (7.98, 0.04, 0.05)), ((0, y + 1.64, z - 0.12), (7.4, 0.05, 0.22)), ((0, y + 0.27, z - 0.12), (7.4, 0.05, 0.22))], item="marquee", baked=False)
        letters(b, glowing("sign", [16, 10.5, 4.6], "marquee"), "WORLD PREMIERE", (0, y + 0.95, z - 0.225), "-z", 0.72, 0.03, "sign", casts=False)
        balls(b, glowing("marquee bulbs", [72, 36, 13], "marquee"), [(x, y, z - deep - 0.045) for x in np.arange(-3.8, 3.81, 0.38)], 0.040, "marquee", 10, casts=False)

    @staticmethod
    def microphone(b, m, x, z):
        """A heavy ribbon microphone in a yoke, on a stand with a round foot. Its shape is ours: brown, full of holes, as long as a hand."""
        iron, brown, mesh = m["iron"], plain("brown crackle paint", [0.034, 0.020, 0.013], 0.5, 0.3), plain("brown mesh", [0.050, 0.032, 0.021], 0.42, 0.7)
        b.turned(iron, (x, 0, z), [(0.165, 0), (0.165, 0.018), (0.150, 0.030), (0.060, 0.042), (0.026, 0.060), (0.016, 0.085), (0.0135, 0.95), (0.019, 0.955), (0.019, 0.995), (0.010, 1.0), (0.0095, 1.225)], sides=32, item="microphone")
        y = 1.335
        rounded(b, mesh, [((x, y + 0.035, z), (0.060, 0.150, 0.088), 0.42)], "microphone", sides=30, baked=False)
        rounded(b, brown, [((x, y - 0.062, z), (0.070, 0.062, 0.094), 0.35), ((x, y + 0.115, z), (0.056, 0.022, 0.079), 0.5)], "microphone", sides=26, baked=False)
        # The bars that hold the mesh, and the yoke in which it turns.
        bars = []
        for k in range(7):
            q = -0.036 + 0.012 * k
            bars.append(([(x + 0.0325, y - 0.030, z + q), (x + 0.0335, y + 0.040, z + q), (x + 0.0285, y + 0.100, z + q * 0.9)], 0.0016)), bars.append(([(x - 0.0325, y - 0.030, z + q), (x - 0.0335, y + 0.040, z + q), (x - 0.0285, y + 0.100, z + q * 0.9)], 0.0016))
        tubes(b, brown, bars, "microphone", 6)
        tubes(b, iron, [([(x, y - 0.110, z), (x, y - 0.104, z - 0.034), (x, y - 0.085, z - 0.060), (x, y - 0.02, z - 0.064)], 0.0055), ([(x, y - 0.110, z), (x, y - 0.104, z + 0.034), (x, y - 0.085, z + 0.060), (x, y - 0.02, z + 0.064)], 0.0055)], "microphone", 8)
        disc(b, m["chrome"], (x, y - 0.02, z - 0.066), (0, 0, 1), 0.012, 0.010, "microphone", 16), disc(b, m["chrome"], (x, y - 0.02, z + 0.066), (0, 0, 1), 0.012, 0.010, "microphone", 16)
        way = [(x + 0.02, 1.20, z + 0.01), (x + 0.045, 1.0, z + 0.02), (x + 0.03, 0.5, z + 0.03), (x + 0.05, 0.08, z + 0.06), (x + 0.20, 0.008, z + 0.16), (x + 0.9, 0.008, z + 0.75), (x + 1.7, 0.008, z + 2.6), (x + 2.4, 0.008, z + 3.9)]
        tubes(b, plain("black rubber", [0.02, 0.02, 0.02], 0.7), [(way, 0.0055)], "cable", 8, baked=False)

    def ropes(self, b, m):
        """Brass posts with a red rope, and behind it everybody who has waited since noon."""
        posts, ropes = [], []
        for s in (-1, 1):
            x = s * 2.35
            zs = np.linspace(-13.4, -2.0 if s > 0 else -1.4, 7)
            for z in zs:
                b.turned(m["brass"], (x, 0, z), [(0.15, 0), (0.15, 0.015), (0.05, 0.035), (0.020, 0.06), (0.018, 0.90), (0.030, 0.91), (0.030, 0.94), (0.018, 0.95), (0.034, 0.975), (0.030, 1.01), (0.001, 1.025)], sides=18, item="rope posts", baked=False)
            for z0, z1 in zip(zs, zs[1:]):
                t = np.linspace(0, 1, 13)
                ropes.append((np.stack([np.full(13, x), 0.91 - 0.20 * np.sin(np.pi * t) ** 0.9, z0 + (z1 - z0) * t], 1), 0.019))
        tubes(b, {**m["velvet"], "doubleSided": False}, ropes, "ropes", 10)

    @staticmethod
    def lamp(b, m, x, z, at, way, name):
        """An arc lamp on a stand with three legs, as the newsreels brought them."""
        tubes(b, m["iron"], [([(x, 0.55, z), (x + math.sin(a) * 0.42, 0.02, z + math.cos(a) * 0.42)], 0.014) for a in (0.3, 2.4, 4.5)] + [([(x, 0.5, z), (x, at[1] - 0.40, z)], 0.020), ([(x, 1.5, z), (x, at[1] - 0.40, z)], 0.015)], "arc lamp", 10)
        way, at = np.array(way) / np.linalg.norm(way), np.array(at)
        tubes(b, m["iron"], [([at - way * 0.50, at - way * 0.46, at - way * 0.05, at + way * 0.02], [0.10, 0.20, 0.215, 0.22]), ([at - way * 0.30 + (0, 0.17, 0), at - way * 0.30 + (0, 0.34, 0)], 0.05), ([(x, at[1] - 0.40, z), at - way * 0.25], 0.018)], "arc lamp", 22)
        disc(b, glowing(f"{name} light", [150, 92, 45], name), at + way * 0.024, way, 0.185, 0.004, "arc lamp", 32, casts=False, baked=False)

    @staticmethod
    def searchlight(b, m, x, z):
        """One of the large ones that write on the clouds. Its drum is painted red."""
        b.boxes(m["iron"], [((x, 0.45, z), (1.7, 0.18, 1.2)), ((x - 0.72, 1.15, z), (0.10, 1.3, 0.34)), ((x + 0.72, 1.15, z), (0.10, 1.3, 0.34))], item="searchlight", tile=1.0)
        way = np.array((-0.25, 0.9, 0.35)) / np.linalg.norm((-0.25, 0.9, 0.35))
        at = np.array((x, 1.55, z))
        tubes(b, m["red"], [([at - way * 0.48, at - way * 0.40, at + way * 0.34], [0.30, 0.60, 0.62])], "searchlight", 32, baked=True)
        disc(b, glowing("searchlight glass", [60, 62, 66]), at + way * 0.352, way, 0.56, 0.01, "searchlight", 36, casts=False, baked=False)
        for s in (-1, 1):
            disc(b, m["black"], (x + s * 0.72, 0.36, z), (1, 0, 0), 0.34, 0.14, "searchlight", 28)

    @staticmethod
    def street(b, lib, m, r):
        """What stands across the street: houses with lit windows, signs, and a few palms against the sky."""
        brick, plaster = lib.surface("red_brick_03", tint=[0.6, 0.5, 0.45]), lib.surface("grey_plaster_03", tint=[0.8, 0.72, 0.6], metallic=0)
        lit, dark = glowing("lit windows", [2.6, 1.7, 0.8]), plain("dark glass", [0.012, 0.014, 0.018], 0.08)
        trim, paint = {**m["concrete"], "name": "dressed stone"}, plain("shop brown", [0.16, 0.085, 0.05], 0.45)
        front(b, plaster, trim, paint, lit, lit, -8.6, 3.2, -25.5, "z", 9.6, 5), front(b, brick, trim, paint, dark, lit, 3.2, 14.5, -25.5, "z", 8.2, 4), front(b, brick, trim, paint, lit, dark, -21, -8.6, -25.5, "z", 11.0, 5), front(b, plaster, trim, paint, dark, lit, 14.5, 27, -25.5, "z", 10.4, 5)
        letters(b, glowing("red neon", [22, 2.2, 1.2]), "HOTEL", (-4.4, 8.4, -25.2), "z", 1.5, 0.08, "signs", casts=False), letters(b, glowing("blue neon", [2.0, 7, 20]), "DANCING", (8.6, 5.6, -25.2), "z", 1.0, 0.08, "signs", casts=False)
        palms, fans = [], []
        for x, z, tall in ((-11.5, -23.2, 10.5), (-6.2, -23.0, 12.0), (6.0, -23.1, 11.2), (11.8, -23.3, 12.6), (-9.0, 8.5, 11.5), (9.5, 9.0, 12.5)):
            lean = r.uniform(-0.5, 0.5)
            palms.append(([(x, 0, z), (x + lean * 0.3, tall * 0.5, z), (x + lean, tall, z)], [0.20, 0.15, 0.12]))
            for k in range(22):
                a, up, long = k * 2.399, r.uniform(-0.55, 0.85), r.uniform(1.3, 1.8)
                foot = np.array((x + lean, tall, z))
                fans.append((foot, foot + np.array((math.cos(a) * long, up * long * 0.8 - 0.25, math.sin(a) * long)), 0.42))
        tubes(b, plain("palm trunks", [0.10, 0.08, 0.06], 0.9), palms, "palms", 8), leaves(b, m["leaf"], fans, "palms")

    @staticmethod
    def car(b, m, x, z):
        """A long black car of the thirties, in front of the awning. It stands across, as the film shows it, and its shape is nobody's brand."""
        k, c = m["black"], m["chrome"]
        rounded(b, k, [((x - 0.55, 0.86, z), (3.5, 0.78, 1.52), 0.35), ((x - 0.80, 1.42, z), (2.35, 0.72, 1.42), 0.42), ((x + 1.72, 0.92, z), (1.85, 0.66, 0.86), 0.45), ((x - 2.25, 0.84, z), (0.95, 0.80, 1.30), 0.75)], "car", sides=36)
        for wx in (-1.72, 1.72):
            for s in (-1, 1):
                at = (x + wx, 0.37, z + s * 0.74)
                disc(b, plain("tyre", [0.018, 0.018, 0.018], 0.8), at, (0, 0, 1), 0.37, 0.19, "car", 30), disc(b, plain("white wall", [0.62, 0.60, 0.55], 0.6), (at[0], at[1], at[2] + s * 0.092), (0, 0, 1), 0.285, 0.012, "car", 30), disc(b, c, (at[0], at[1], at[2] + s * 0.10), (0, 0, 1), 0.17, 0.03, "car", 24)
        rounded(b, k, [((x + wx, 0.62, z + s * 0.76), (1.18, 0.62, 0.36), 0.8) for wx in (-1.72, 1.72) for s in (-1, 1)], "car", sides=26)
        b.boxes(k, [((x, 0.36, z + s * 0.80), (2.3, 0.05, 0.28)) for s in (-1, 1)], item="car", tile=1.0)
        windows = [((x + a, 1.47, z + s * 0.705), (w, 0.36, 0.02)) for a, w in ((-1.45, 0.52), (-0.78, 0.66), (-0.05, 0.62)) for s in (-1, 1)]
        b.boxes(plain("car glass", [0.02, 0.022, 0.026], 0.04), windows, item="car", baked=False)
        b.boxes(c, [((x - 0.2, 1.02, z + s * 0.772), (3.4, 0.022, 0.012)) for s in (-1, 1)] + [((x + a, 1.10, z + s * 0.785), (0.14, 0.022, 0.03)) for a in (-1.0, -0.28) for s in (-1, 1)] + [((x + 2.66, 0.86, z), (0.03, 0.56, 0.36)), ((x + 2.80, 0.46, z), (0.05, 0.09, 1.66)), ((x - 2.82, 0.46, z), (0.05, 0.09, 1.6))], item="car", baked=False)
        rounded(b, c, [((x + 2.34, 0.98, z + s * 0.56), (0.34, 0.24, 0.24), 1.0) for s in (-1, 1)], "car", sides=20, baked=False)
        for s in (-1, 1):
            disc(b, glowing("headlamps", [34, 28, 19]), (x + 2.515, 0.98, z + s * 0.56), (1, 0, 0), 0.10, 0.006, "car", 20, casts=False, baked=False)

    def people(self, b, lib, r):
        """Two rows behind each rope. Those in front are never all looking the same way."""
        everyone, spots = Crowd(lib), []
        for s in (-1, 1):
            last = -2.3 if s > 0 else -1.7
            for row, (x, step, lift) in enumerate(((2.86, 0.74, 0.0), (3.62, 0.82, 0.10))):
                z, k = -13.0 + 0.37 * row, 0
                while z < last:
                    who = (k * 5 + row * 3 + (4 if s > 0 else 0)) % 14
                    spots.append((who, s * (x + r.uniform(-0.10, 0.12)), z + r.uniform(-0.08, 0.08), -s * 90 + r.uniform(-24, 24) - s * 10, r.uniform(0.95, 1.05), lift))
                    z, k = z + step * r.uniform(0.9, 1.15), k + 1
        # A few who take pictures for the newspapers, beside the doors. The film's own camera stands on the other side.
        spots += [(10, -2.95, 4.15, 128, 1.0, 0.0), (12, -2.15, 4.55, 142, 1.02, 0.0), (10, -3.55, 3.35, 118, 0.97, 0.0)]
        # And a guard, far behind the one who speaks: a dark coat and a face, and nobody knows them.
        spots.append((0, -3.10, 1.86, 128, 1.03, 0.14))
        everyone.stand_at(b, spots)


ALL = {"premiere": Premiere()}
