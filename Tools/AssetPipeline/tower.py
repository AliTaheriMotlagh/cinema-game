"""The laboratory in the old watchtower (Frankenstein, 1931), built after the pictures of the film.

Same rules as in places.py: game coordinates, metres, Y up, and the camera usually looks towards -Z.
"""
import math
import random

import numpy as np

from film_places import drape
from places import balls, painting, plain, shape, tubes, wall
from set_layouts import glowing, mark, practical
import stagekit as kit


def disc(b, material, centre, axis, radius, thick, item, sides=40, casts=True, baked=True):
    """A round plate that faces any way: the glass of a dial, a wheel, a lid."""
    way = np.asarray(axis, float) / np.linalg.norm(axis)
    c = np.asarray(centre, float)
    tubes(b, material, [([c - way * thick / 2, c + way * thick / 2], radius)], item, sides, casts, baked)


def ring(centre, axis, radius, steps=40):
    """The middle line of a hoop."""
    way = np.asarray(axis, float) / np.linalg.norm(axis)
    side = np.cross(way, (0, 1, 0) if abs(way[1]) < 0.9 else (1, 0, 0))
    side /= np.linalg.norm(side)
    other = np.cross(way, side)
    return [np.asarray(centre, float) + radius * (math.cos(t) * side + math.sin(t) * other) for t in np.linspace(0, 2 * math.pi, steps + 1)]


def chain(b, material, x, z, top, bottom, link=0.085, item="chains"):
    """Links of thick wire, each one turned against the one above it."""
    ways, y, k = [], top, 0
    while y > bottom:
        flat = (1, 0, 0) if k % 2 else (0, 0, 1)
        points = []
        for t in np.linspace(0, 2 * math.pi, 15):
            s, c = math.sin(t), math.cos(t)
            points.append((x + flat[0] * s * 0.022, y - link / 2 + c * (link / 2 + 0.006), z + flat[2] * s * 0.022))
        ways.append((points, 0.0065))
        y, k = y - link * 0.86, k + 1
    tubes(b, material, ways, item, 6)


class Watchtower:
    """Henry Frankenstein's laboratory: a table of steel that can be pulled up through the roof, and round it everything that makes sparks. In the film
    the machines are the work of Kenneth Strickfaden, who had put them together from old radio and X-ray parts. Ours are shapes of our own, and they
    stand where his stood. The wall behind the camera and the door are ours: the film shows them from elsewhere."""
    name, note, is_exterior = "Frankenstein’s watchtower, 1931", "A laboratory in an old tower: a steel table under a hole in the roof, and machines that wait for lightning.", False
    low, high, centre = [-3.5, 0.2, -2.9], [3.5, 5.4, 3.3], [0.2, 1.2, -0.3]
    facing = 180
    mirror = None
    probes = {"low": [-3.55, 0.3, -2.95], "high": [3.55, 5.2, 3.3], "spacing": 0.95, "rays": 144, "patch": 0.42}
    # The table: its middle, how high its top is, how long and how wide.
    TABLE, TOP, LONG, WIDE = (0.55, -0.35), 0.92, 2.36, 0.74
    marks = [mark("hand", "At the edge of the table, near the hand", -0.33, 0.39, 120), mark("table", "At the head of the table", -0.13, 0.47, 84), mark("chest", "Behind him, at the table", -0.62, 0.80, 121),
             mark("body", "On the table", 1.47, -0.35, 90, "lie", y=1.035), mark("behind", "Behind the table", 1.28, -1.22, -30), mark("desk", "At the sloping desk", -2.05, -0.35, -90), mark("board", "Before the switchboard", -0.35, -1.75, 180),
             mark("bench", "On the bench by the wall", -2.98, 1.35, 112, "sit"), mark("bench2", "On the bench, farther along", -2.98, 2.05, 118, "sit"), mark("door", "At the door", 3.0, 2.1, -112), mark("foot", "At the foot of the table", 2.15, 0.15, -110)]
    practicals = [practical("storm", "The night through the hole in the roof", [-1.7, 5.3, 2.3], [2.05, -4.2, -2.55], (0.42, 0.42), 15000, 6800, 42, shadow=True),
                  practical("tubes", "The glowing tubes", [1.05, 2.35, -2.2], [0, -0.1, 1], (0.3, 0.9), 800, 6200, 170, shadow=False, many=True),
                  practical("lamps", "The lamps on the switchboard", [-0.35, 1.25, -2.45], [0, -0.05, 1], (0.9, 0.35), 260, 2750, 170, shadow=False, many=True)]

    def build(self, b, lib):
        x0, x1, z0, z1, h, e = -3.7, 3.7, -3.1, 3.5, 5.7, 0.05
        rough = lib.surface("concrete_wall_008", metallic=0)
        stone = {**rough, **painting(lib, "painted_stone_blocks", roughness=0.95), "tint": [0.60, 0.60, 0.61], "paint": "walls"}
        flags = {**stone, "name": "tower floor", "tint": [0.42, 0.40, 0.38], "paint": "floor", "roughness": 0.9}
        trim = {**rough, "name": "dressed stone", "tint": [0.50, 0.49, 0.47], "paint": "trim"}
        wood = lib.surface("dark_wooden_planks", tint=[0.24, 0.17, 0.13], paint="wood", metallic=0, roughness=0.7)
        linen = lib.surface("cotton_jersey", tint=[0.80, 0.79, 0.75], metallic=0, model="fabric", doubleSided=True)
        iron, steel = plain("black iron", [0.045, 0.045, 0.048], 0.45, 0.7), plain("grey steel", [0.46, 0.47, 0.48], 0.36, 0.9)
        pale, bright = plain("pale enamel", [0.62, 0.62, 0.60], 0.42), plain("polished steel", [0.72, 0.73, 0.74], 0.16, 1.0)
        bakelite, copper = plain("bakelite", [0.022, 0.019, 0.018], 0.22), plain("copper", [0.56, 0.27, 0.16], 0.3, 1.0)
        clay = plain("glazed clay", [0.075, 0.035, 0.025], 0.10)
        glass = {"name": "lab glass", "model": "glass", "tint": [0.92, 0.96, 0.97], "roughness": 0.03, "metallic": 0, "opacity": 0.16}
        m = {"stone": stone, "trim": trim, "wood": wood, "linen": linen, "iron": iron, "steel": steel, "pale": pale, "bright": bright, "bakelite": bakelite, "copper": copper, "clay": clay, "glass": glass}

        b.quads(flags, [[(x0 - e, 0, z1 + e), (x1 + e, 0, z1 + e), (x1 + e, 0, z0 - e), (x0 - e, 0, z0 - e)]], item="floor", tile=2.6)
        wall(b, stone, "z", z0, x0 - e, x1 + e, -e, h + e, (), "walls", 2.7)
        wall(b, stone, "x", x0, z0 - e, z1 + e, -e, h + e, (), "walls", 2.7)
        wall(b, stone, "-x", x1, z0 - e, z1 + e, -e, h + e, [(1.35, 2.85, 0, 2.45)], "walls", 2.7)
        wall(b, stone, "-z", z1, x0 - e, x1 + e, -e, h + e, (), "wild wall", 2.7, casts=False)
        # Round corners: the room is a tower, and a pillar of rough stone stands in each of them.
        for cx, cz in ((x0 + 0.12, z0 + 0.12), (x1 - 0.12, z0 + 0.12), (x0 + 0.12, z1 - 0.12), (x1 - 0.12, z1 - 0.12)):
            b.turned(trim, (cx, 0, cz), [(0.56, 0), (0.56, 0.22), (0.47, 0.3), (0.46, h - 0.05)], sides=20, item="corner pillars")
        self.roof(b, m, x0, x1, z0, z1, h, e)
        self.door(b, m, x1)
        self.table(b, m)
        self.switchboard(b, m, -0.35, z0 + 0.06)
        self.coil(b, m, 1.05, -2.45)
        self.insulator(b, m, 2.25, -2.35)
        self.bulbs(b, m, -2.35, -2.30)
        self.mast(b, m, -1.42, -1.95, h)
        self.desk(b, m, -2.75, -0.35)
        self.spheres(b, m, h)
        self.bench(b, m, x0)
        self.trolley(b, m, 2.72, 1.02)
        chain(b, iron, -0.86, -1.12, h, 1.5)
        chain(b, iron, 2.12, -1.12, h, 1.3)

    @staticmethod
    def roof(b, m, x0, x1, z0, z1, h, e):
        """Heavy beams, and between them the hole through which the table goes up. Above it there is only the night."""
        dark = {**m["stone"], "name": "high dark", "tint": [0.13, 0.13, 0.14]}
        hx0, hx1, hz0, hz1 = -0.95, 2.05, -1.05, 0.95
        y = h
        for quad in ([(x0 - e, y, z0 - e), (x1 + e, y, z0 - e), (x1 + e, y, hz0), (x0 - e, y, hz0)], [(x0 - e, y, hz1), (x1 + e, y, hz1), (x1 + e, y, z1 + e), (x0 - e, y, z1 + e)],
                     [(x0 - e, y, hz0), (hx0, y, hz0), (hx0, y, hz1), (x0 - e, y, hz1)], [(hx1, y, hz0), (x1 + e, y, hz0), (x1 + e, y, hz1), (hx1, y, hz1)]):
            b.quads(dark, [quad], item="ceiling", tile=2.7)
        b.quads(glowing("stormy night", [26, 32, 42], "storm"), [[(hx0, y + 0.5, hz0), (hx1, y + 0.5, hz0), (hx1, y + 0.5, hz1), (hx0, y + 0.5, hz1)]], item="night above", casts=False, baked=False)
        edge = [(((hx0 + hx1) / 2, y + 0.22, hz0), (hx1 - hx0, 0.6, 0.08)), (((hx0 + hx1) / 2, y + 0.22, hz1), (hx1 - hx0, 0.6, 0.08)), ((hx0, y + 0.22, (hz0 + hz1) / 2), (0.08, 0.6, hz1 - hz0)), ((hx1, y + 0.22, (hz0 + hz1) / 2), (0.08, 0.6, hz1 - hz0))]
        b.boxes(m["wood"], edge, item="hatch", tile=1.0)
        b.boxes(m["wood"], [(((x0 + x1) / 2, h - 0.14, z), (x1 - x0, 0.28, 0.24)) for z in (-1.22, 1.14)] + [((x, h - 0.12, (z0 + z1) / 2), (0.2, 0.24, z1 - z0)) for x in (-2.5, 3.05)], item="beams", tile=1.2)

    @staticmethod
    def door(b, m, x1):
        """Planks and iron, in a deep opening. It is locked, and the key is in his pocket."""
        z, w = 2.1, 1.5
        b.boxes(m["trim"], [((x1 - 0.02, 1.25, z - w / 2 - 0.09), (0.26, 2.5, 0.2)), ((x1 - 0.02, 1.25, z + w / 2 + 0.09), (0.26, 2.5, 0.2)), ((x1 - 0.02, 2.57, z), (0.28, 0.26, w + 0.42))], item="door frame", tile=1.0)
        b.boxes(m["wood"], [((x1 + 0.06, 1.23, z - w / 2 + (k + 0.5) * w / 6), (0.07, 2.44, w / 6 - 0.006)) for k in range(6)], item="tower door", tile=0.9)
        b.boxes(m["iron"], [((x1 + 0.015, y, z), (0.02, 0.09, w - 0.06)) for y in (0.45, 1.25, 2.05)] + [((x1 - 0.01, 1.12, z - 0.5), (0.05, 0.16, 0.1))], item="tower door", tile=0.5)
        tubes(b, m["iron"], [(ring((x1 - 0.05, 1.0, z - 0.5), (1, 0, 0), 0.06, 20), 0.008)], "tower door", 8)

    def table(self, b, m):
        """A top of steel on two frames with curved braces and a wheel to tilt it, three bands over whoever lies there, and a white sheet over their face."""
        (x, z), top, long, wide = self.TABLE, self.TOP, self.LONG, self.WIDE
        left, right, near, far = x - long / 2, x + long / 2, z + wide / 2, z - wide / 2
        b.boxes(m["steel"], [((x, top - 0.018, z), (long, 0.036, wide))], item="operating table", tile=1.1)
        b.boxes(m["pale"], [((x, top - 0.035, s), (long + 0.02, 0.07, 0.022)) for s in (near, far)] + [((s, top - 0.035, z), (0.022, 0.07, wide)) for s in (left, right)], item="operating table", tile=0.8)
        ways = []
        for s in (near - 0.03, far + 0.03):
            for a, k in ((left + 0.16, 1), (right - 0.16, -1)):
                ways += [([(a, 0.03, s), (a, top - 0.05, s)], 0.022), ([(a + k * 0.62 * math.sin(t), top - 0.09 - 0.66 * (1 - math.cos(t)), s) for t in np.linspace(0, 1.45, 14)], 0.016)]
            ways += [([(left + 0.10, 0.10, s), (right - 0.10, 0.10, s)], 0.024), ([(left + 0.30, 0.12, s), (x - 0.06, top - 0.30, s), (x + 0.06, top - 0.30, s), (right - 0.30, 0.12, s)], 0.015)]
        for a in (left + 0.16, right - 0.16):
            ways += [([(a, y, near - 0.03), (a, y, far + 0.03)], 0.018) for y in (0.10, 0.5)]
        tubes(b, m["pale"], ways, "operating table", 10, baked=True)
        # The wheel, with five spokes, and the slot in which the frame slides.
        wx, wy, wz = x + 0.34, top - 0.27, near + 0.045
        spokes = [([(wx, wy, wz), (wx + 0.125 * math.cos(t), wy + 0.125 * math.sin(t), wz)], 0.008) for t in np.linspace(0.3, 0.3 + 2 * math.pi, 6)[:-1]]
        tubes(b, m["pale"], [(ring((wx, wy, wz), (0, 0, 1), 0.13, 32), 0.013), ([(wx, wy, wz - 0.06), (wx, wy, wz + 0.02)], 0.02), *spokes], "table wheel", 10)
        tubes(b, m["steel"], [([(wx - 0.02, wy - 0.15, near), (wx - 0.02, wy - 0.3, near), (wx + 0.02, wy - 0.3, near), (wx + 0.02, wy - 0.15, near)], 0.008)], "table wheel", 8)
        # Flat bands of metal that go up on one side and down on the other.
        for bx in (0.13, 0.66, 1.16):
            strip, half, high = [], 0.31, 0.37 if bx < 1 else 0.28
            for t in np.linspace(0, math.pi, 27):
                c, s = math.cos(t), math.sin(t)
                strip.append((math.copysign(abs(c) ** 0.55, c) * half, abs(s) ** 0.62 * high))
            points, normals, uv = [], [], []
            for side, off in ((1, 0.0), (-1, 0.006)):
                for i, (dz, dy) in enumerate(strip):
                    a, c = np.array(strip[max(0, i - 1)]), np.array(strip[min(len(strip) - 1, i + 1)])
                    out = np.array([-(c - a)[1], (c - a)[0]])
                    out = -out / np.linalg.norm(out)
                    for w in (-0.036, 0.036):
                        points.append((bx + w, top + dy + out[1] * -off, z + dz + out[0] * -off))
                        normals.append((0, side * out[1], side * out[0]))
                        uv.append((i / 26, (w + 0.036) * 4))
            triangles, n = [], len(strip)
            for face in (0, 1):
                for i in range(n - 1):
                    a = face * 2 * n + 2 * i
                    q = [a, a + 1, a + 3, a + 2]
                    triangles += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]] if face else [[q[0], q[2], q[1]], [q[0], q[3], q[2]]]
            points, normals, triangles = np.array(points), np.array(normals), np.array(triangles)
            # Whichever way round they came out, each side of the band faces its own way.
            wound = np.cross(points[triangles[:, 1]] - points[triangles[:, 0]], points[triangles[:, 2]] - points[triangles[:, 0]])
            wrong = (wound * normals[triangles[:, 0]]).sum(1) < 0
            triangles[wrong] = triangles[wrong][:, ::-1]
            shape(b, m["pale"], points, normals, np.tile((1.0, 0, 0), (len(points), 1)), np.array(uv), triangles, "straps")
        self.face_cloth(b, m, left, top, z)
        # Another sheet hangs over the brace below.
        drape(b, m["linen"], (1.28, top - 0.30, near + 0.03), (0.34, 0, 0), (0, -0.52, 0), 22, 10, lambda u, v: 0.014 * math.sin(u * 17) * (0.3 + v) + 0.008 * math.sin(u * 41), "hanging sheet", 0.5)

    @staticmethod
    def face_cloth(b, m, left, top, z):
        """The sheet over the face. Nobody sees who lies there, in the film not before he stands up, and in the game not at all."""
        r = random.Random(31)
        waves = [(r.uniform(6, 20), r.uniform(-14, 14), r.uniform(0, 6), r.uniform(0.002, 0.006)) for _ in range(9)]
        u, v = np.meshgrid(np.linspace(left - 0.02, 0.065, 49), np.linspace(-0.50, 0.50, 61))
        hx, hy = -0.17, top + 0.125
        # A head, a neck and the beginning of two shoulders, as a cloth lies over them.
        head = np.sqrt(np.clip(1 - ((u - hx) / 0.155) ** 2 - (v / 0.115) ** 2, 0, 1)) * 0.155 + hy
        nose = 0.018 * np.exp(-(((u - hx - 0.025) / 0.03) ** 2 + (v / 0.022) ** 2))
        chest = top + 0.21 * np.exp(-((np.clip(0.06 - u, 0, 1)) / 0.07) ** 2) * np.clip(1 - (np.abs(v) / 0.33) ** 4, 0, 1)
        high = np.maximum(np.maximum(np.where(head > hy, head, 0), chest), top + 0.008) + nose
        # Cloth does not follow every hollow: it hangs from one high place to the next.
        for _ in range(26):
            p = np.pad(high, 1, "edge")
            high = np.maximum(high, 0.25 * (p[2:, 1:-1] + p[:-2, 1:-1] + p[1:-1, 2:] + p[1:-1, :-2]) - 0.0016)
        for a, c, d, size in waves:
            high += size * np.sin(a * u * 3 + c * v + d)
        # Over the edge of the table it falls.
        half, over = 0.37, np.clip((np.abs(v) - 0.345) / 0.155, 0, 1)
        zz = np.sign(v) * np.minimum(np.abs(v), half + 0.026 + 0.007 * np.sin(u * 46))
        high = np.where(over > 0, high * (1 - over) + (top + 0.01) * over - 0.20 * over ** 1.5 * (1 + 0.18 * np.sin(u * 21)), high)
        points = np.stack([u, high, z + zz], -1)
        along, across = np.gradient(points, axis=1), np.gradient(points, axis=0)
        normal = kit.normalize(np.cross(across, along).reshape(-1, 3))
        if normal[:, 1].mean() < 0:
            normal = -normal
        rows, columns = u.shape
        i = np.arange(rows * columns).reshape(rows, columns)
        q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        triangles = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        p = points.reshape(-1, 3)
        wound = np.cross(p[triangles[:, 1]] - p[triangles[:, 0]], p[triangles[:, 2]] - p[triangles[:, 0]])
        wrong = (wound * normal[triangles[:, 0]]).sum(1) < 0
        triangles[wrong] = triangles[wrong][:, ::-1]
        shape(b, m["linen"], p, normal, kit.normalize(along.reshape(-1, 3)), np.stack([u / 0.5, v / 0.5], -1).reshape(-1, 2), triangles, "face cloth")

    @staticmethod
    def switchboard(b, m, x, z):
        """A cabinet of black bakelite: two dials like eyes, a row of knife switches on white marble, and lamps below."""
        b.boxes(m["bakelite"], [((x, 1.02, z + 0.22), (1.15, 2.04, 0.40)), ((x, 2.34, z + 0.20), (1.02, 0.52, 0.30))], item="switchboard", tile=0.9)
        b.boxes(m["iron"], [((x + s * 0.585, 1.06, z + 0.22), (0.03, 2.12, 0.44)) for s in (-1, 1)] + [((x, 2.07, z + 0.23), (1.2, 0.035, 0.46))], item="switchboard", tile=0.9)
        b.boxes(plain("white marble", [0.78, 0.77, 0.74], 0.25), [((x, 2.47, z + 0.365), (0.98, 0.19, 0.03))], item="switchboard", tile=0.9)
        for k in range(6):
            sx = x - 0.40 + k * 0.16
            b.boxes(m["copper"], [((sx, 2.47, z + 0.40), (0.018, 0.15, 0.022)), ((sx, 2.545, z + 0.405), (0.05, 0.02, 0.03)), ((sx, 2.40, z + 0.405), (0.05, 0.02, 0.03))], item="knife switches", tile=0.3)
            tubes(b, m["steel"], [([(sx + 0.016 * math.sin(t), 2.33 - 0.22 * t / 31, z + 0.395 + 0.016 * math.cos(t)) for t in np.linspace(0, 31, 62)], 0.0035)], "knife switches", 5)
            balls(b, m["bright"], [(sx, 2.095, z + 0.395)], 0.014, "knife switches", 10)
        for s in (-1, 1):
            dx = x + s * 0.19
            disc(b, m["bright"], (dx, 1.72, z + 0.43), (0, 0, 1), 0.125, 0.05, "dials")
            disc(b, glowing("dial glass", [13, 12, 9], "lamps"), (dx, 1.72, z + 0.458), (0, 0, 1), 0.104, 0.008, "dials", casts=False, baked=False)
            tubes(b, m["iron"], [([(dx - 0.01 * s, 1.67, z + 0.466), (dx + 0.045 * s, 1.80, z + 0.466)], 0.003)], "dials", 5)
            b.boxes(m["iron"], [((dx, 1.665, z + 0.465), (0.06, 0.02, 0.006))], item="dials", tile=0.3, baked=False)
        disc(b, m["bright"], (x + 0.44, 1.74, z + 0.43), (0, 0, 1), 0.06, 0.05, "dials")
        # A lever, and two rows of silvered lamps.
        tubes(b, m["steel"], [([(x, 1.42, z + 0.42), (x, 1.42, z + 0.50), (x, 1.56, z + 0.52)], 0.012)], "lever", 8)
        balls(b, m["bakelite"], [(x, 1.58, z + 0.52)], 0.026, "lever", 14)
        spots = [(x - 0.42 + k * 0.12, y, z + 0.45) for k in range(8) for y in (1.02, 1.24)]
        for sx, sy, sz in spots:
            disc(b, m["copper"], (sx, sy, sz - 0.02), (0, 0, 1), 0.024, 0.03, "lamp row", 16)
        balls(b, m["bright"], [(sx, sy, sz + 0.02) for sx, sy, sz in spots[::2]], 0.034, "lamp row", 16)
        balls(b, glowing("small lamps", [46, 27, 11], "lamps"), [(sx, sy, sz + 0.02) for sx, sy, sz in spots[1::2]], 0.030, "lamp row", 16, casts=False)

    @staticmethod
    def coil(b, m, x, z):
        """A pile of thin plates, a drum of steel on it, a crown of springs, and a tube of glass that goes up into the dark with a light inside."""
        ribs = [(0.20, 0.0)]
        for k in range(23):
            y = 0.05 + k * 0.055
            ribs += [(0.24, y), (0.36, y + 0.008), (0.36, y + 0.018), (0.24, y + 0.026)]
        b.turned(m["steel"], (x, 0, z), [*ribs, (0.24, 1.33), (0.02, 1.33)], sides=48, item="coil")
        b.turned(m["steel"], (x, 1.34, z), [(0.25, 0), (0.31, 0.01), (0.31, 0.05), (0.295, 0.06), (0.295, 0.28), (0.31, 0.29), (0.31, 0.33), (0.20, 0.335), (0.02, 0.335)], sides=48, item="coil")
        ways = [(ring((x, 2.02, z), (0, 1, 0), 0.40, 44), 0.012)]
        for t in np.linspace(0, 2 * math.pi, 9)[:-1]:
            cx, cz = x + 0.34 * math.cos(t), z + 0.34 * math.sin(t)
            ways += [([(cx + 0.024 * math.cos(s), 1.66 + 0.34 * s / 44, cz + 0.024 * math.sin(s)) for s in np.linspace(0, 44, 84)], 0.005)]
        tubes(b, m["bright"], ways, "springs", 6)
        b.turned(m["glass"], (x, 1.68, z), [(0.17, 0), (0.17, 1.55), (0.15, 1.62), (0.05, 1.66), (0.001, 1.66)], sides=36, item="glass tube", casts=False, baked=False)
        tubes(b, glowing("light in the tube", [150, 172, 205], "tubes"), [([(x, 1.74, z), (x, 3.22, z)], 0.014)], "glass tube", 10, casts=False)
        tubes(b, m["copper"], [(ring((x, y, z), (0, 1, 0), 0.172, 30), 0.006) for y in (1.72, 2.1, 2.9, 3.2)], "glass tube", 6)

    @staticmethod
    def insulator(b, m, x, z):
        """A stack of glazed bells, as on a pylon, under a lid of metal."""
        bells = [(0.10, 0.0), (0.24, 0.01), (0.24, 0.08), (0.14, 0.12)]
        for k in range(8):
            y = 0.16 + k * 0.215
            bells += [(0.115, y), (0.185, y + 0.05), (0.20, y + 0.10), (0.185, y + 0.15), (0.115, y + 0.19)]
        b.turned(m["clay"], (x, 0, z), [*bells, (0.10, 1.90), (0.02, 1.90)], sides=36, item="insulators")
        b.turned(m["bright"], (x, 1.90, z), [(0.06, 0), (0.07, 0.05), (0.28, 0.07), (0.29, 0.085), (0.16, 0.13), (0.07, 0.17), (0.05, 0.22), (0.02, 0.24), (0.001, 0.245)], sides=40, item="insulators")
        # Two small ones beside it, with a wire between them that nobody should touch.
        for dx, dz in ((0.62, 0.28), (0.68, -0.22)):
            b.turned(m["clay"], (x + dx, 0, z + dz), [(0.13, 0), (0.13, 0.05), (0.07, 0.08), (0.10, 0.16), (0.06, 0.24), (0.10, 0.34), (0.06, 0.42), (0.10, 0.52), (0.05, 0.6), (0.02, 0.62)], sides=28, item="insulators")
            balls(b, m["bright"], [(x + dx, 0.66, z + dz)], 0.055, "insulators", 20)

    @staticmethod
    def bulbs(b, m, x, z):
        """Two bulbs of glass as large as a head on a dark chest, each with a small one inside it, and a roof of metal over them."""
        b.boxes(m["bakelite"], [((x, 0.45, z), (1.25, 0.9, 0.7)), ((x, 0.915, z), (1.32, 0.03, 0.77))], item="lamp chest", tile=0.9)
        for k, s in enumerate((-0.33, 0.33)):
            cx, base = x + s, 0.93
            b.turned(m["clay"], (cx, base, z), [(0.10, 0), (0.10, 0.03), (0.06, 0.05), (0.085, 0.10), (0.055, 0.14), (0.08, 0.19), (0.05, 0.23), (0.03, 0.25)], sides=28, item="bulbs")
            b.turned(m["glass"], (cx, base + 0.22, z), [(0.035, 0), (0.05, 0.05), (0.12, 0.12), (0.20, 0.24), (0.235, 0.38), (0.21, 0.52), (0.13, 0.62), (0.055, 0.69), (0.045, 0.82), (0.001, 0.83)], sides=40, item="bulbs", casts=False, baked=False)
            b.turned(glowing("bulb inside", [30, 24, 15], "tubes"), (cx, base + 0.36, z), [(0.012, 0), (0.05, 0.05), (0.085, 0.13), (0.07, 0.21), (0.02, 0.27), (0.001, 0.28)], sides=24, item="bulbs", casts=False, baked=False)
            tubes(b, m["bright"], [([(cx - 0.06, base + 0.2, z), (cx - 0.075, base + 0.86, z), (cx + 0.04, base + 0.90, z), (cx + 0.05, base + 0.3, z)], 0.006)], "bulbs", 6)
            b.turned(m["pale"], (cx, base + 1.05, z), [(0.02, 0), (0.25, 0.01), (0.25, 0.03), (0.16, 0.10), (0.02, 0.19), (0.001, 0.195)], sides=6, item="bulbs")
            tubes(b, m["iron"], [([(cx, base + 1.2, z), (cx, 2.75, z), (cx, 2.9, z - 0.7)], 0.01)], "bulbs", 6)
        for dx in (-0.52, 0.0, 0.52):
            b.turned(m["clay"], (x + dx, 0.93, z + 0.26), [(0.05, 0), (0.05, 0.02), (0.03, 0.04), (0.045, 0.08), (0.03, 0.12), (0.045, 0.16), (0.025, 0.2), (0.012, 0.22)], sides=20, item="bulbs")
            tubes(b, m["copper"], [([(x + dx + 0.03 * math.sin(t * 9), 1.15 + 0.10 * math.sin(t * math.pi), z + 0.26 - 0.22 * t) for t in np.linspace(0, 1, 30)], 0.005)], "bulbs", 5)

    @staticmethod
    def mast(b, m, x, z, h):
        """The mast on which the table goes up: two rails with rungs between them, and a chain beside it."""
        b.boxes(m["steel"], [((x + s * 0.17, h / 2, z), (0.05, h, 0.07)) for s in (-1, 1)], item="mast", tile=1.1)
        b.boxes(m["pale"], [((x, y, z), (0.30, 0.035, 0.03)) for y in np.arange(0.28, h - 0.1, 0.27)], item="mast", tile=0.5)
        chain(b, m["iron"], x + 0.27, z + 0.05, h, 0.5)
        b.boxes(m["iron"], [((x, 0.03, z), (0.6, 0.06, 0.4))], item="mast", tile=0.8)

    @staticmethod
    def desk(b, m, x, z):
        """A sloping desk with lamps and a dial, for whoever watches over it all. It looks into the room."""
        tilt = math.radians(30)
        out = lambda along, up, off: (x + up * -math.cos(tilt) * 0 + (0.30 - up * math.cos(tilt)) + off * math.sin(tilt), 0.78 + up * math.sin(tilt) + off * math.cos(tilt), z + along)
        b.boxes(m["bakelite"], [((x - 0.08, 0.40, z), (0.72, 0.8, 1.15))], item="sloping desk", tile=0.9)
        corners = [(-0.575, 0), (0.575, 0), (0.575, 0.74), (-0.575, 0.74)]
        b.quads(m["bakelite"], [[out(a, u, 0) for a, u in corners[::-1]]], item="sloping desk", tile=0.9)
        for s in (-0.575, 0.575):
            p = [out(s, 0, 0), out(s, 0.74, 0), (out(s, 0.74, 0)[0], 0.78, z + s)]
            b.quads(m["bakelite"], [[p[0], p[1], p[2], p[2]] if s > 0 else [p[2], p[2], p[1], p[0]]], item="sloping desk", tile=0.9)
        back = out(0, 0.74, 0)
        b.quads(m["bakelite"], [[(back[0], 0.78, z + 0.575), (back[0], back[1], z + 0.575), (back[0], back[1], z - 0.575), (back[0], 0.78, z - 0.575)]], item="sloping desk", tile=0.9)
        balls(b, m["bright"], [out(-0.40 + k * 0.115, u, 0.022) for k in range(8) for u in (0.50, 0.62)], 0.030, "sloping desk", 14)
        face = np.array([math.sin(tilt), math.cos(tilt), 0])
        disc(b, m["bright"], out(-0.22, 0.25, 0.012), face, 0.105, 0.03, "sloping desk")
        disc(b, glowing("dial glass", [13, 12, 9], "lamps"), out(-0.22, 0.25, 0.029), face, 0.088, 0.006, "sloping desk", casts=False, baked=False)
        for a in (0.10, 0.30):
            disc(b, m["bakelite"], out(a, 0.22, 0.02), face, 0.055, 0.05, "sloping desk", 24)
            disc(b, m["bright"], out(a, 0.22, 0.047), face, 0.03, 0.01, "sloping desk", 20)

    @staticmethod
    def spheres(b, m, h):
        """Balls of steel on long rods, high over the table. Between them the sparks fly."""
        for (ax, ay, az), (cx, cy, cz), sizes in (((-0.75, 2.72, -1.55), (2.75, 3.02, -1.35), (0.15, 0.25, 0.19)), ((-0.1, 3.75, -0.9), (2.3, 3.6, -1.9), (0.12, 0.2, 0.15))):
            middle = ((ax + cx) / 2 + 0.25, (ay + cy) / 2, (az + cz) / 2)
            tubes(b, m["bright"], [([(ax, ay, az), (cx, cy, cz)], 0.016)], "spheres", 10)
            tubes(b, m["iron"], [([(middle[0], middle[1], middle[2]), (middle[0], h, middle[2])], 0.02)], "spheres", 10)
            balls(b, m["bright"], [(ax, ay, az), middle, (cx, cy, cz)], sizes, "spheres", 36)
            tubes(b, m["copper"], [(ring(middle, (0, 1, 0), sizes[1] + 0.006, 36), 0.018)], "spheres", 8)

    @staticmethod
    def bench(b, m, x0):
        """A bench of old wood against the wall, for those who came to see a madman."""
        x, z0, z1 = x0 + 0.62, 0.85, 2.55
        b.boxes(m["wood"], [((x, 0.43, (z0 + z1) / 2), (0.46, 0.06, z1 - z0)), ((x - 0.26, 0.78, (z0 + z1) / 2), (0.05, 0.34, z1 - z0))] + [((x + s * 0.17, 0.2, z), (0.07, 0.4, 0.09)) for s in (-1, 1) for z in (z0 + 0.12, z1 - 0.12)] +
                [((x - 0.25, 0.68, z), (0.06, 0.55, 0.07)) for z in (z0 + 0.12, z1 - 0.12)], item="wall bench", tile=0.9)

    @staticmethod
    def trolley(b, m, x, z):
        """What a surgeon needs, on a table with wheels: a bowl, a few tools on a cloth, and two bottles with glass stoppers."""
        top, wide, deep = 0.84, 0.90, 0.46
        corners = [(x + sx * (wide / 2 - 0.03), z + sz * (deep / 2 - 0.03)) for sx in (-1, 1) for sz in (-1, 1)]
        tubes(b, m["pale"], [([(cx, 0.09, cz), (cx, top + 0.02, cz)], 0.013) for cx, cz in corners] + [([(x - wide / 2, top + 0.045, s), (x + wide / 2, top + 0.045, s)], 0.008) for s in (z - deep / 2 + 0.01, z + deep / 2 - 0.01)], "trolley", 10)
        b.boxes(m["pale"], [((x, y, z), (wide, 0.022, deep)) for y in (0.30, top - 0.011)], item="trolley", tile=0.8)
        for cx, cz in corners:
            disc(b, m["bakelite"], (cx, 0.045, cz), (1, 0, 0), 0.045, 0.022, "trolley", 20)
        b.turned(m["bright"], (x - 0.31, top, z + 0.04), [(0.075, 0), (0.08, 0.006), (0.115, 0.055), (0.122, 0.06), (0.116, 0.058), (0.07, 0.012), (0.001, 0.008)], sides=36, item="instruments", baked=False)
        b.boxes(m["bright"], [((x - 0.14 + k * 0.035, top + 0.006, z + 0.08), (0.011, 0.006, 0.15 + 0.02 * (k % 2)), 4 * (k - 1.5)) for k in range(4)], item="instruments", tile=0.3, baked=False)
        for cx, size in ((x - 0.17, 1.0), (x - 0.07, 0.82)):
            b.turned(m["glass"], (cx, top, z - 0.13), [(0.03 * size, 0), (0.038 * size, 0.006), (0.038 * size, 0.10 * size), (0.014 * size, 0.125 * size), (0.016 * size, 0.15 * size), (0.001, 0.151 * size)], sides=24, item="bottles", casts=False, baked=False)
            b.turned(m["clay"], (cx, top + 0.004, z - 0.13), [(0.03 * size, 0), (0.034 * size, 0.004), (0.034 * size, 0.06 * size), (0.001, 0.061 * size)], sides=24, item="bottles", baked=False)


ALL = {"tower": Watchtower()}
