"""Rooms in which real films were shot, built after their own pictures.

Same rules as in places.py: game coordinates, metres, Y up, and the camera usually looks towards -Z.
"""
import json
import math
import random

import numpy as np

from places import RIGHT, along_walls, arcade, balls, hang_view, picture, place_on, plain, painting, pillow, pointed, rounded, shape, sheet, studio_room, tubes, wall  # noqa: F401
from set_layouts import BACKINGS, glowing, mark, practical
import stagekit as kit

BACKINGS |= {
    "bureau": {"name": "street", "item": "street", "glow": 26, "isCut": True, "replaces": [], "corners": [(9.0, -5.0, -11), (9.0, -5.0, 11), (9.0, 7.0, 11), (9.0, 7.0, -11)]},
    "parlour": {"name": "street", "item": "street", "glow": 26, "isCut": True, "replaces": [], "corners": [(-12.5, -5.0, -10.0), (10.0, -5.0, -10.0), (10.0, 7.0, -10.0), (-12.5, 7.0, -10.0)]},
}


def drape(b, material, corner, across, down, columns, rows, fold, item, tile=0.5, baked=True, casts=True):
    """A hanging or lying cloth as one bent sheet. `fold(u, v)` says how far it stands off its plane, u and v from 0 to 1.
    Without a `tile` the picture on it is stretched from corner to corner."""
    corner, across, down = (np.asarray(v, float) for v in (corner, across, down))
    out_by = np.cross(down, across)
    out_by /= np.linalg.norm(out_by)
    u, v = np.meshgrid(np.linspace(0, 1, columns + 1), np.linspace(0, 1, rows + 1))
    points = corner + u[..., None] * across + v[..., None] * down + np.vectorize(fold)(u, v)[..., None] * out_by
    along, below = np.gradient(points, axis=1), np.gradient(points, axis=0)
    normal = kit.normalize(np.cross(below, along).reshape(-1, 3))
    index = np.arange((rows + 1) * (columns + 1)).reshape(rows + 1, columns + 1)
    a, c, d, e = (index[:-1, :-1].ravel(), index[:-1, 1:].ravel(), index[1:, 1:].ravel(), index[1:, :-1].ravel())
    uv = np.stack([u * np.linalg.norm(across) / tile, v * np.linalg.norm(down) / tile] if tile else [u, v], -1).reshape(-1, 2)
    shape(b, material, points.reshape(-1, 3), normal, kit.normalize(along.reshape(-1, 3)), uv, np.concatenate([np.stack([a, e, d], 1), np.stack([a, d, c], 1)]), item, casts, baked)


def outer_walls(b, low, high, holes, away=0.14):
    """A second skin a hand's breadth behind the walls. A wall without thickness lets a hairline of the afternoon sun through wherever the next
    one, the floor or a rail touches it. Nobody ever sees this one: from inside the other stands before it, and from outside both vanish."""
    (x0, _, z0), (x1, h, z1) = low, high
    dark = plain("dark inside", [0.02, 0.018, 0.017], 0.95)
    for side, at, a0, a1 in (("z", z0 - away, x0, x1), ("x", x0 - away, z0, z1), ("-x", x1 + away, z0, z1)):
        wall(b, dark, side, at, a0 - away, a1 + away, -away, h + away, holes.get(side, ()), "outer walls", 2.0, baked=False)


def slat_chair(b, material, x, z, yaw, item="chairs", up=0.0):
    """A plain chair with a straight rail and slats that open like a fan, as offices had them about 1930."""
    a = math.radians(yaw)

    def at(dx, y, dz):
        return (x + dx * math.cos(a) + dz * math.sin(a), y + up, z - dx * math.sin(a) + dz * math.cos(a))

    boxes = [(at(0, 0.45, 0.0), (0.42, 0.028, 0.41), yaw), (at(0, 0.42, 0.18), (0.37, 0.05, 0.02), yaw), (at(0, 0.42, -0.18), (0.37, 0.05, 0.02), yaw)]
    boxes += [(at(dx, 0.42, 0), (0.02, 0.05, 0.36), yaw) for dx in (-0.185, 0.185)] + [(at(dx, 0.215, 0.18), (0.036, 0.43, 0.036), yaw) for dx in (-0.185, 0.185)]
    boxes += [(at(0, 0.965, -0.235), (0.45, 0.085, 0.024), yaw), (at(0, 0.60, -0.205), (0.36, 0.04, 0.02), yaw)] + [(at(dx, 0.2, 0), (0.018, 0.022, 0.34), yaw) for dx in (-0.185, 0.185)]
    b.boxes(material, boxes, item=item, tile=0.6)
    # The back legs go on as the posts of the back, and lean.
    tubes(b, material, [([at(dx, 0.0, -0.235), at(dx, 0.45, -0.19), at(dx * 1.06, 1.0, -0.24)], 0.019) for dx in (-0.19, 0.19)] +
          [([at(dx * 0.55, 0.60, -0.205), at(dx * 0.72, 0.78, -0.212), at(dx * 1.12, 0.93, -0.235)], 0.0125) for dx in (-0.15, -0.09, -0.03, 0.03, 0.09, 0.15)], item, 8, baked=True)


def typewriter(b, x, y, z, yaw, item="typewriter"):
    """An office machine of the twenties, with a sheet in it."""
    a = math.radians(yaw)

    def at(dx, dy, dz):
        return (x + dx * math.cos(a) + dz * math.sin(a), y + dy, z - dx * math.sin(a) + dz * math.cos(a))

    black, nickel, keys = plain("black enamel", [0.02, 0.02, 0.022], 0.22), plain("nickel", [0.66, 0.65, 0.62], 0.25, 1.0), plain("key tops", [0.78, 0.76, 0.7], 0.35)
    b.boxes(black, [(at(0, 0.025, 0.02), (0.30, 0.05, 0.32), yaw), (at(-0.14, 0.10, -0.05), (0.02, 0.13, 0.17), yaw), (at(0.14, 0.10, -0.05), (0.02, 0.13, 0.17), yaw), (at(0, 0.10, -0.12), (0.28, 0.13, 0.03), yaw),
                    (at(0, 0.145, -0.02), (0.2, 0.012, 0.07), yaw)], item=item, baked=False)
    tubes(b, black, [([at(-0.17, 0.185, -0.08), at(0.17, 0.185, -0.08)], 0.021)], item, 14)
    tubes(b, nickel, [([at(-0.21, 0.185, -0.08), at(0.21, 0.185, -0.08)], 0.006), ([at(-0.2, 0.185, -0.08), at(-0.235, 0.2, -0.02)], 0.005), ([at(-0.13, 0.215, -0.066), at(0.13, 0.215, -0.066)], 0.0035)], item, 8)
    balls(b, black, [at(-0.205, 0.185, -0.08), at(0.205, 0.185, -0.08)], 0.017, item, 12)
    rows = [at(-0.11 + 0.024 * k + 0.006 * r, 0.062 + 0.017 * (3 - r), 0.155 - 0.028 * (3 - r)) for r in range(4) for k in range(10)]
    balls(b, keys, rows, 0.0088, item, 10, squash=0.45), tubes(b, nickel, [([p, (p[0], p[1] - 0.03, p[2])], 0.0016) for p in rows], item, 5)
    paper = plain("typing paper", [0.86, 0.84, 0.78], 0.85, doubleSided=True)
    p, q = np.array(at(-0.105, 0.2, -0.098)), np.array(at(0.105, 0.2, -0.098))
    drape(b, paper, p + (0, 0.17, 0), q - p, (0, -0.17, 0), 4, 8, lambda u, v: 0.03 * (1 - v) ** 2, item, baked=False)


def loose_paper(b, material, x, y, z, yaw, width, height, seed, rise=0.02, item="papers"):
    """A sheet that somebody has crumpled and smoothed again."""
    a, r = math.radians(yaw), random.Random(seed)
    waves = [(r.uniform(3, 9), r.uniform(3, 9), r.uniform(0, 6), r.uniform(0.3, 1.0)) for _ in range(4)]
    across, up = np.array([math.cos(a), 0, -math.sin(a)]) * width, np.array([math.sin(a), 0, math.cos(a)]) * height
    corner = np.array([x, y, z]) - across / 2 - up / 2

    def fold(u, v):
        lift = sum(s * (math.sin(p * u + q * v + o) * 0.5 + 0.5) for p, q, o, s in waves) / sum(s for *_, s in waves)
        return 0.003 + rise * lift * (0.35 + 0.65 * max(abs(2 * u - 1), abs(2 * v - 1)) ** 2)

    drape(b, material, corner, across, up, 9, 9, fold, item, 0.3, baked=False)


class Bureau:
    """The room of the film director in Haji Agha, the Cinema Actor (Tehran, 1933): printed cotton on the wall, white chairs, a
    table under paper, a window with white panes on the right, and the dark corner on the left where somebody types."""
    name, note, is_exterior = "Director’s room, 1933", "Printed cotton on the wall, a table under paper, and somebody typing in the corner.", False
    low, high, centre = [-2.45, 0.2, -1.95], [1.16, 2.75, 4.6], [-0.4, 1.4, 0.2]
    facing = 180
    mirror = None
    probes = {"low": [-2.5, 0.2, -2.0], "high": [1.2, 2.8, 2.5], "spacing": 0.5, "rays": 144, "patch": 0.26}
    marks = [mark("desk", "Behind the table, on the left", -0.26, -1.22, 14, "sit"), mark("guest", "Behind the table, on the right", 0.30, -1.22, -14, "sit"), mark("wall", "At the wall behind the table", -0.42, -1.74, 176),
             mark("beside", "Beside the wall", 0.32, -1.8, -80), mark("door", "At the door", 0.86, 1.35, -140), mark("front", "In front of the table", 0.1, 0.45, 180), mark("window", "At the window", 0.86, 0.3, 140),
             mark("typist", "At the typewriter", -1.87, -0.72, 180, "sit"), mark("centre", "Centre of the room", -0.5, 0.95, 0),
             mark("pair.left", "Before the table, on the left", -0.52, 0.35, 38), mark("pair.right", "Before the table, on the right", 0.3, 0.35, -38), mark("third", "Before the table, further to the left", -1.15, 0.28, 62),
             mark("cloth.left", "At the cloth, on the left", -0.72, -1.72, 48), mark("cloth.right", "At the cloth, on the right", -0.2, -1.72, -48)]
    practicals = [practical("window", "Window", [1.28, 1.86, -1.22], [-1, 0, 0], (1.5, 1.5), 0, 6500, 170, window=True, shadow=True),
                  practical("lamp", "Lamp over the table", [0.05, 2.32, -0.45], [0, -1, 0], (0.24, 0.24), 1500, 2700, 160),
                  practical("typing", "Oil lamp of the typist", [-2.39, 1.08, -1.38], [0.2, 0.1, 1], (0.05, 0.07), 90, 2000, 360, shadow=False)]

    def build(self, b, lib):
        low, high = (-2.7, 0, -2.2), (1.35, 3.0, 2.6)
        pane = (-2.02, -0.42, 1.05, 2.62)
        plaster = lib.surface("plastered_wall_02", tint=[0.72, 0.69, 0.62], paint="walls", metallic=0)
        panel = lib.surface("dark_paneled_wood", tint=[0.42, 0.33, 0.27], metallic=0)
        studio_room(b, low, high, lib.surface("wood_floor_worn", tint=[0.62, 0.5, 0.42], paint="floor", metallic=0), plain("ceiling", [0.62, 0.59, 0.53], 0.95), plaster, panel, 0.98, {"-x": [pane]}, wall_tile=2.0, floor_tile=2.2)
        wood, white = lib.surface("dark_wooden_planks", tint=[0.42, 0.33, 0.28], paint="wood", metallic=0), plain("white paint", [0.7, 0.68, 0.61], 0.5, paint="trim")
        gaps = {"-x": [(0.88, 1.86)]}
        along_walls(b, wood, low, high, 0.08, 0.16, 0.03, gaps=gaps), along_walls(b, wood, low, high, 0.98, 0.07, 0.045, gaps=gaps)
        # Slats on the panelling, as behind the chairs in the film.
        b.boxes(wood, [((x, 0.55, -2.185), (0.045, 0.8, 0.03)) for x in np.arange(-2.6, 1.3, 0.19)] + [((-2.685, 0.55, z), (0.03, 0.8, 0.045)) for z in np.arange(-2.1, 2.6, 0.19)], item="panelling", tile=0.8)

        # The hanging: it covers the wall behind the table and ends on the right beside a dark post.
        cotton = painting(lib, "painted_printed_cotton", doubleSided=True)
        cotton |= {"model": "fabric", "roughness": 0.95}
        x0, x1, y0, y1 = -1.28, 0.98, 1.02, 2.72
        drape(b, cotton, (x0, y1, -2.165), (x1 - x0, 0, 0), (0, y0 - y1, 0), 44, 16, lambda u, v: 0.012 + 0.011 * math.sin(u * 21 + 0.6) * (0.35 + 0.65 * v) + 0.007 * math.sin(u * 47 + 2.0) * v, "hanging", tile=0)
        tubes(b, wood, [([(x0 - 0.05, y1 + 0.01, -2.14), (x1 + 0.05, y1 + 0.01, -2.14)], 0.014)], "hanging", baked=True)
        b.boxes(wood, [((1.1, 1.5, -2.14), (0.16, 3.0, 0.12)), ((-1.42, 1.5, -2.15), (0.14, 3.0, 0.1))], item="posts", tile=1.0)

        # The window with its white panes, and light curtains of dust on the glass.
        a0, a1, h0, h1 = pane
        m, w, x = (a0 + a1) / 2, a1 - a0, 1.35
        b.boxes(white, [((x - 0.02, h0 - 0.03, m), (0.16, 0.06, w + 0.24)), ((x, h1 + 0.05, m), (0.14, 0.1, w + 0.2)), ((x, (h0 + h1) / 2, a0 - 0.05), (0.14, h1 - h0 + 0.1, 0.1)), ((x, (h0 + h1) / 2, a1 + 0.05), (0.14, h1 - h0 + 0.1, 0.1))], item="window frame")
        bars = [((x + 0.02, (h0 + h1) / 2, a0 + w * i / 4), (0.05, h1 - h0, 0.05 if i % 2 else 0.08)) for i in range(1, 4)] + [((x + 0.02, h0 + (h1 - h0) * i / 4, m), (0.05, 0.045, w)) for i in range(1, 4)]
        b.boxes(plain("dark window bars", [0.12, 0.09, 0.07], 0.5), bars, item="window frame")
        hang_view(b, "bureau")

        # The door on the right, nearer to the camera.
        d0, d1 = 0.92, 1.82
        b.boxes(white, [((1.325, 1.04, (d0 + d1) / 2), (0.05, 2.08, d1 - d0))], item="door")
        b.boxes(wood, [((1.315, 1.07, d0 - 0.02), (0.1, 2.16, 0.09)), ((1.315, 1.07, d1 + 0.02), (0.1, 2.16, 0.09)), ((1.315, 2.15, (d0 + d1) / 2), (0.1, 0.09, d1 - d0 + 0.13))], item="door", tile=0.8)
        b.boxes(plain("door panels", [0.6, 0.58, 0.52], 0.5), [((1.296, h, (d0 + d1) / 2 + dz), (0.012, tall, 0.3)) for dz in (-0.2, 0.2) for h, tall in ((0.52, 0.66), (1.42, 0.92))], item="door", baked=False)
        tubes(b, plain("brass", [0.66, 0.46, 0.18], 0.26, 1.0), [([(1.3, 1.0, d0 + 0.1), (1.24, 1.0, d0 + 0.1), (1.24, 1.0, d0 + 0.21)], 0.011)], "door")

        # The table: a white cloth that hangs over the front edge, and paper everywhere.
        t0, t1, top, back, front = -0.84, 0.55, 0.765, -0.93, -0.12
        b.boxes(wood, [(((t0 + t1) / 2, top - 0.022, (back + front) / 2), (t1 - t0, 0.04, front - back))] + [((sx, 0.36, sz), (0.07, 0.72, 0.07)) for sx in (t0 + 0.09, t1 - 0.09) for sz in (back + 0.08, front - 0.08)], item="table", tile=0.9)
        cloth = lib.surface("cotton_jersey", tint=[0.95, 0.93, 0.87], model="fabric", metallic=0, doubleSided=True)
        drape(b, cloth, (t0 - 0.012, top + 0.002, back - 0.012), (t1 - t0 + 0.024, 0, 0), (0, 0, front - back + 0.024), 24, 10, lambda u, v: 0.002 + 0.0015 * math.sin(u * 23) * math.sin(v * 9), "tablecloth", 0.7)
        drape(b, cloth, (t0 - 0.012, top + 0.002, front + 0.014), (t1 - t0 + 0.024, 0, 0), (0, -0.44, 0), 60, 6, lambda u, v: 0.004 + v * (0.018 + 0.016 * math.sin(u * 44) + 0.008 * math.sin(u * 91 + 1)), "tablecloth", 0.7)
        for side, sign in ((t0 - 0.014, -1), (t1 + 0.014, 1)):
            a, c = (front + 0.012, back - 0.012) if sign > 0 else (back - 0.012, front + 0.012)
            drape(b, cloth, (side, top + 0.002, a), (0, 0, c - a), (0, -0.44, 0), 20, 6, lambda u, v: 0.004 + v * (0.016 + 0.013 * math.sin(u * 19)), "tablecloth", 0.7)
        paper, old = plain("writing paper", [0.88, 0.86, 0.8], 0.85, doubleSided=True), plain("newspaper", [0.66, 0.63, 0.55], 0.9, doubleSided=True)
        for i, (px, pz, yaw, pw, ph, rise) in enumerate([(-0.56, -0.42, 18, 0.42, 0.3, 0.05), (-0.2, -0.36, -12, 0.36, 0.27, 0.035), (0.22, -0.33, 9, 0.4, 0.3, 0.055), (0.29, -0.5, -20, 0.4, 0.3, 0.045), (-0.42, -0.62, 40, 0.21, 0.3, 0.012), (-0.1, -0.7, 4, 0.21, 0.297, 0.006),
                                                         (0.33, -0.66, -8, 0.21, 0.297, 0.008), (0.39, -0.74, 32, 0.24, 0.2, 0.03), (-0.66, -0.7, -30, 0.26, 0.21, 0.035), (0.04, -0.52, 60, 0.21, 0.297, 0.02)]):
            loose_paper(b, old if i in (0, 3, 7) else paper, px, top + 0.004 + 0.0025 * i, pz, yaw, pw, ph, i + 3, rise)
        ink = plain("ink", [0.012, 0.014, 0.03], 0.1)
        b.turned(plain("inkwell", [0.3, 0.36, 0.34], 0.08), (-0.56, top + 0.012, -0.78), [(0.032, 0), (0.033, 0.03), (0.02, 0.042), (0.018, 0.05), (0.014, 0.05), (0.014, 0.034), (0.001, 0.033)], sides=26, item="inkwell", baked=False)
        b.turned(ink, (-0.56, top + 0.046, -0.78), [(0.014, 0), (0.001, 0.0004)], sides=18, item="inkwell", casts=False, baked=False)
        tubes(b, plain("pen holder", [0.28, 0.1, 0.05], 0.4), [([(-0.17, top + 0.024, -0.73), (-0.02, top + 0.03, -0.66)], [0.0022, 0.0042])], "pen", 8)
        b.place("book_encyclopedia_set_01", 0.22, -0.29, y=top + 0.004, yaw=-14, item="books", budget=2600, scale=0.85)

        chair = plain("white chair", [0.74, 0.71, 0.63], 0.45)
        slat_chair(b, chair, -0.26, -1.25, 0), slat_chair(b, chair, 0.32, -1.25, 0)

        # The corner of the typist: a small table against the wall, a shelf, clothes on hooks and a small barred window.
        b.boxes(wood, [((-2.10, 0.72, -1.38), (1.0, 0.035, 0.6))] + [((sx, 0.35, sz), (0.05, 0.7, 0.05)) for sx in (-2.55, -1.65) for sz in (-1.63, -1.13)] + [((-2.10, 0.66, -1.12), (0.9, 0.08, 0.02))], item="typing table", tile=0.8)
        typewriter(b, -1.93, 0.738, -1.36, 0)
        for i, (px, pz, yaw) in enumerate([(-2.43, -1.22, 14), (-2.39, -1.26, -7), (-2.35, -1.2, 25)]):
            loose_paper(b, paper, px, 0.742 + 0.004 * i, pz, yaw, 0.21, 0.297, 40 + i, 0.01)
        b.place("vintage_oil_lamp", -2.39, -1.4, y=0.738, item="oil lamp", budget=4500, scale=0.9)
        balls(b, glowing("typing flame", [2600, 1300, 420], "typing"), [(-2.39, 1.02, -1.4)], 0.011, "oil lamp", 10, casts=False, squash=1.9)
        slat_chair(b, chair, -1.87, -0.68, 180)
        b.boxes(wood, [((-2.0, 1.98, -2.02), (1.12, 0.03, 0.3)), ((-2.45, 1.88, -2.06), (0.03, 0.18, 0.2)), ((-1.55, 1.88, -2.06), (0.03, 0.18, 0.2))], item="shelf", tile=0.7)
        for i, (px, yaw) in enumerate([(-2.3, 8), (-1.95, -5), (-1.68, 12)]):
            loose_paper(b, paper, px, 2.0, -2.0, yaw, 0.34, 0.26, 60 + i, 0.03)
        cloth_white, cloth_dark = plain("hung linen", [0.78, 0.76, 0.7], 0.9, doubleSided=True), plain("hung wool", [0.16, 0.14, 0.13], 0.95, doubleSided=True)
        tubes(b, wood, [([(-2.68, 1.72, z), (-2.6, 1.70, z), (-2.59, 1.74, z)], 0.007) for z in (-1.62, -1.28, -0.94)], "clothes")
        for z, material, long in ((-1.62, cloth_white, 0.72), (-1.28, cloth_dark, 0.9), (-0.94, cloth_white, 0.55)):
            drape(b, material, (-2.62, 1.72, z + 0.13), (0, 0, -0.26), (0, -long, 0), 16, 8, lambda u, v: 0.02 + 0.02 * math.sin(u * 17) * (0.3 + v) - 0.03 * (2 * u - 1) ** 2, "clothes", baked=False)
        # A small window with crossed bars, high in the left wall.
        glass = {"name": "white glass", "model": "standard", "tint": [0.86, 0.86, 0.82], "roughness": 0.6, "metallic": 0}
        picture(b, glass, "x", -2.688, -0.3, 1.95, 0.5, 0.66, "small window", casts=False)
        b.boxes(wood, [((-2.67, 1.95 + sy * 0.35, -0.3), (0.05, 0.05, 0.58)) for sy in (-1, 1)] + [((-2.67, 1.95, -0.3 + sz * 0.27), (0.05, 0.72, 0.05)) for sz in (-1, 1)], item="small window", tile=0.6)
        tubes(b, wood, [([(-2.67, 1.62, -0.55), (-2.67, 2.28, -0.05)], 0.011), ([(-2.67, 1.62, -0.05), (-2.67, 2.28, -0.55)], 0.011), ([(-2.67, 1.95, -0.55), (-2.67, 1.95, -0.05)], 0.011)], "small window")

        # A lamp on a flex for the evening, and a clock.
        tubes(b, plain("flex", [0.03, 0.03, 0.03], 0.6), [([(0.05, 3.0, -0.45), (0.05, 2.5, -0.45)], 0.005)], "lamp", 6)
        b.turned(plain("white shade", [0.8, 0.78, 0.72], 0.35, doubleSided=True), (0.05, 2.34, -0.45), [(0.17, 0), (0.172, 0.004), (0.13, 0.05), (0.05, 0.085), (0.035, 0.1), (0.03, 0.16), (0.001, 0.162)], sides=40, item="lamp", casts=False, baked=False)
        balls(b, glowing("table bulb", [1500, 900, 420], "lamp"), [(0.05, 2.36, -0.45)], 0.034, "lamp", casts=False)
        b.place("wall_clock", -1.86, -2.14, y=2.5, item="clock", budget=3000, scale=0.95)



class Cinema:
    """The picture house at the end of Haji Agha, the Cinema Actor (Tehran, 1933), after the pictures of that scene: boxes with
    white walls one behind the other, white half columns with teeth, dark curtains in round arches, and opposite all of it the screen.
    The audience looks to +X, so that the camera sees the boxes from the screen and, from the side, a row of faces in its light."""
    name, note, is_exterior = "Picture house, 1933", "Boxes with white walls, a piano below the screen, and an audience that knows somebody up there.", False
    low, high, centre = [-4.1, 0.2, -3.05], [4.0, 4.2, 5.0], [0.9, 1.5, -0.4]
    facing = 180
    mirror = None
    probes = {"low": [-4.25, 0.2, -3.2], "high": [4.25, 4.25, 2.6], "spacing": 0.75, "rays": 144, "patch": 0.34}
    ROWS = ((-0.45, 0.0, (1.22, 0.5, -0.22, -0.94, -1.66, -2.34, -2.98)), (-1.78, 0.24, (0.86, 0.14, -0.58, -1.30, -2.0, -2.68)), (-3.16, 0.48, (1.22, 0.5, -0.22, -0.94, -1.66, -2.34)))
    marks = [mark("box", "In the front box", -0.45, 0.5, 90, "sit"), mark("beside", "In the front box, beside him", -0.45, -0.22, 90, "sit"), mark("flowers", "In the front box, the third seat", -0.45, -0.94, 90, "sit"),
             mark("behind", "In the second row", -1.78, 0.14, 90, "sit", y=0.24), mark("second", "In the second row, further in", -1.78, -0.58, 90, "sit", y=0.24), mark("left", "In the second row, at the aisle", -1.78, 0.86, 90, "sit", y=0.24),
             mark("last", "In the last row", -3.16, -0.94, 90, "sit", y=0.48), mark("rail", "At the front wall of the box", 0.08, 0.5, 90), mark("aisle", "In the aisle", -0.3, 2.1, 90), mark("door", "At the door", -3.7, 2.1, 90),
             mark("screen", "Before the screen", 3.1, -0.4, -90), mark("centre", "Between the boxes and the screen", 1.8, 0.4, -90)]
    practicals = [practical("screen", "Light of the screen", [4.2, 2.4, -0.6], [-1, -0.12, 0], (3.9, 2.9), 1500, 5300, 172, shadow=True),
                  practical("projector", "Beam of the projector", [-4.2, 3.72, -0.6], [8.5, -1.32, 0], (0.1, 0.1), 900, 5300, 27, shadow=True),
                  practical("sconces", "Lamps on the walls", [-1.0, 2.5, -3.1], [0, -0.15, 1], (4.8, 0.25), 420, 2200, 174, shadow=False, many=True),
                  practical("piano", "Lamp on the piano", [3.28, 1.52, 1.72], [0, -1, 0], (0.1, 0.1), 130, 2250, 170, shadow=False)]

    def build(self, b, lib):
        x0, x1, z0, z1, h, e = -4.35, 4.35, -3.3, 2.7, 4.4, 0.05
        plaster = lib.surface("plastered_wall_02", tint=[1.08, 1.06, 1.0], paint="walls", metallic=0)
        boards = lib.surface("wood_floor_worn", tint=[0.5, 0.4, 0.33], paint="floor", metallic=0)
        wood = lib.surface("dark_wooden_planks", tint=[0.4, 0.3, 0.25], paint="wood", metallic=0)
        white, dark = plain("white paint", [0.74, 0.73, 0.69], 0.55, paint="trim"), plain("dark inside", [0.02, 0.018, 0.017], 0.95)
        brass = plain("brass", [0.66, 0.46, 0.18], 0.26, 1.0)
        red = lib.surface("velour_velvet", tint=[0.5, 0.06, 0.055], model="fabric", metallic=0, doubleSided=True)
        green = lib.surface("velour_velvet", tint=[0.1, 0.13, 0.11], model="fabric", metallic=0, doubleSided=True)

        b.quads(boards, [[(x0 - e, 0, z1 + e), (x1 + e, 0, z1 + e), (x1 + e, 0, z0 - e), (x0 - e, 0, z0 - e)]], item="floor", tile=2.2)
        b.quads(plain("ceiling", [0.6, 0.58, 0.53], 0.95), [[(x0 - e, h, z0 - e), (x1 + e, h, z0 - e), (x1 + e, h, z1 + e), (x0 - e, h, z1 + e)]], item="ceiling", tile=2.0)
        wall(b, plaster, "z", z0, x0 - e, x1 + e, -e, h + e), wall(b, plaster, "-x", x1, z0 - e, z1 + e, -e, h + e), wall(b, plaster, "-z", z1, x0 - e, x1 + e, -e, h + e, item="wild wall", casts=False)
        # The wall behind the audience: the door of the boxes, the door of the aisle, and white half columns with teeth.
        doors = [(0.62, 1.2, 2.72, 0.6, 0.3, dark), (2.05, 0.86, 2.0, 0.43, 0.3, dark)]
        arcade(b, plaster, plaster, "x", x0, z0 - e, z1 + e, h + e, doors, tile=2.0, base=-e, bow=rounded)
        for middle, width, spring, rise, _, _ in doors:
            tubes(b, white, [([(x0 + 0.01, 0, middle + s * (width / 2 + 0.05)) for s in (1,)] + [(x0 + 0.01, y, middle + d * (1 + 0.1 / width)) for d, y in rounded(width, spring, rise)] +
                              [(x0 + 0.01, y, middle - d * (1 + 0.1 / width)) for d, y in rounded(width, spring, rise)[::-1][1:]] + [(x0 + 0.01, 0, middle - width / 2 - 0.05)], 0.035)], "arches", 8, baked=True)
            drape(b, green, (x0 - 0.1, spring, middle + width / 2), (0, 0, -width), (0, 0.02 - spring, 0), 40, 10, lambda u, v: 0.03 * math.sin(u * 46) * (0.5 + 0.5 * v) + 0.012 * math.sin(u * 19 + 1), "door curtains", 0.8)
            tubes(b, brass, [([(x0 - 0.06, spring + 0.01, middle - width / 2), (x0 - 0.06, spring + 0.01, middle + width / 2)], 0.012)], "door curtains")
        m, width, spring, rise, *_ = doors[0]
        b.quads(glowing("fanlight", [1.7, 1.15, 0.62]), [[(x0 - 0.2, spring + 0.03, m + 0.6), (x0 - 0.2, spring + 0.03, m - 0.6), (x0 - 0.2, spring + 0.62, m - 0.6), (x0 - 0.2, spring + 0.62, m + 0.6)]], item="fanlight", tile=0, casts=False, baked=False)
        tubes(b, wood, [([(x0 - 0.14, spring + 0.02, m), (x0 - 0.14, spring + 0.6 * math.sin(a), m + 0.6 * math.cos(a))], 0.014) for a in np.linspace(math.pi / 5, 4 * math.pi / 5, 4)] +
              [([(x0 - 0.14, spring + r * math.sin(a), m + r * math.cos(a)) for a in np.linspace(0, math.pi, 17)], 0.012) for r in (0.2, 0.58)] + [([(x0 - 0.14, spring, m - 0.6), (x0 - 0.14, spring, m + 0.6)], 0.022)], "fanlight", 6)
        teeth = [(0.001, 0.0), (0.15, 0.0), (0.15, 0.1), (0.08, 0.13)] + [(r, 0.15 + i * 0.17 + up) for i in range(21) for r, up in ((0.075, 0.0), (0.13, 0.12))] + [(0.08, 3.74), (0.16, 3.82), (0.17, 3.95), (0.001, 3.95)]
        for z in (2.58, 1.44, -0.18):
            b.turned(white, (x0 + 0.02, 0, z), teeth, sides=18, item="half columns")
        b.boxes(wood, [((x0 + 0.03, 1.62, z), (0.07, 2.3, 0.08)) for z in (-3.14, -2.06)] + [((x0 + 0.03, 2.78, -2.6), (0.07, 0.09, 1.16))], item="side door", tile=0.8)
        drape(b, green, (x0 + 0.02, 2.74, -2.1), (0, 0, -1.0), (0, -2.26, 0), 36, 8, lambda u, v: 0.03 + 0.024 * math.sin(u * 40), "side door", 0.8)

        # The boxes: three rows, each a step higher, with a white wall before each of them.
        end, middle = 1.62, (1.62 + z0) / 2
        long = end - z0
        # Between a seat and the wall before it there is room for somebody who walks past the knees of the others.
        b.boxes(boards, [((-1.7, 0.12, middle), (1.5, 0.24, long)), (((x0 - 2.3) / 2, 0.24, middle), (-2.3 - x0, 0.48, long)), ((-1.65, 0.06, end + 0.15), (1.1, 0.12, 0.3)), ((-3.1, 0.06, end + 0.45), (1.2, 0.12, 0.3)), ((-3.1, 0.14, end + 0.15), (1.2, 0.28, 0.3))], item="tiers", tile=1.3)
        walls = [(0.42, 0.86), (-0.95, 1.06), (-2.3, 1.30)]
        # Each wall is a thing of its own: whoever asks whether one of them stands before a face gets an answer about that one.
        dividers = [((-0.26, 0.44, -1.30), (1.34, 0.88, 0.05)), ((-1.62, 0.66, -0.94), (1.32, 0.84, 0.05)), ((-2.96, 0.9, -1.30), (1.3, 0.84, 0.05))]
        for (x, top), (place, size) in zip(walls, dividers):
            b.boxes(plaster, [((x, top / 2, middle), (0.07, top, long))], item="boxes", tile=1.6), b.boxes(plaster, [(place, size)], item="boxes", tile=1.6)
            b.boxes(white, [((place[0], place[1] + size[1] / 2 + 0.02, place[2]), (size[0], 0.04, 0.1))], item="boxes", tile=0.9)
            # Panels on the side that the screen sees.
            trim, y0, y1 = [((x, top + 0.02, middle), (0.16, 0.045, long + 0.06)), ((x, top / 2 + 0.03, end), (0.13, top + 0.06, 0.13))], (0.24 if x < -2 else 0.0) + 0.14, top - 0.12
            for i in range(4):
                a, c = z0 + 0.14 + i * long / 4, z0 - 0.1 + (i + 1) * long / 4
                trim += [((x + 0.04, (y0 + y1) / 2, z), (0.016, y1 - y0, 0.035)) for z in (a, c)] + [((x + 0.04, y, (a + c) / 2), (0.016, 0.035, c - a)) for y in (y0, y1)]
            b.boxes(white, trim, item="boxes", tile=0.9)
            balls(b, white, [(x, top + 0.11, end)], 0.062, "boxes", 18, baked=True)
        seat = plain("white chair", [0.74, 0.71, 0.63], 0.45)
        for x, up, places in self.ROWS:
            for z in places:
                slat_chair(b, seat, x - 0.03, z, 90, up=up)
        # Salted seeds in a cone of newspaper. Somebody asks what the difference is.
        news, r = plain("newspaper", [0.66, 0.63, 0.55], 0.9, doubleSided=True), random.Random(6)
        for z in (-0.05, -1.5):
            b.turned(news, (0.42, 0.905, z), [(0.018, 0), (0.05, 0.11), (0.049, 0.11), (0.002, 0.07)], sides=20, item="seeds", baked=False)
            balls(b, plain("seeds", [0.55, 0.47, 0.34], 0.6), [(0.42 + r.uniform(-0.03, 0.03), 1.0 + r.uniform(0, 0.02), z + r.uniform(-0.03, 0.03)) for _ in range(26)], 0.0075, "seeds", 8, squash=0.5)
        runner = lib.surface("cotton_jersey", tint=[0.34, 0.06, 0.055], metallic=0, model="fabric")
        b.quads(runner, [[(x0 + 0.05, 0.006, 2.5), (2.6, 0.006, 2.5), (2.6, 0.006, 2.02), (x0 + 0.05, 0.006, 2.02)]], item="runner", tile=0.5, casts=False)

        # The screen: painted cloth in a white frame, between curtains, over a low stage.
        zc, yc, wide, tall = -0.6, 2.4, 3.9, 2.9
        picture(b, plain("black border", [0.012, 0.012, 0.012], 0.9), "-x", x1 - 0.05, zc, yc, wide + 0.3, tall + 0.3, "screen")
        film = {**painting(lib, "painted_on_the_screen"), "name": "on the screen", "model": "emissive", "emissive": [46, 46, 44], "practical": "screen"}
        picture(b, film, "-x", x1 - 0.06, zc, yc, wide, tall, "screen", casts=False, baked=False)
        half, rise = wide / 2 + 0.24, tall / 2 + 0.24
        b.boxes(white, [((x1 - 0.05, yc, zc + s * half), (0.14, 2 * rise + 0.18, 0.18)) for s in (-1, 1)] + [((x1 - 0.05, yc + s * rise, zc), (0.14, 0.18, 2 * half)) for s in (-1, 1)] +
                [((x1 - 0.13, yc, zc + s * half), (0.04, 2 * rise, 0.05)) for s in (-1, 1)] + [((x1 - 0.13, yc + s * rise, zc), (0.04, 0.05, 2 * half)) for s in (-1, 1)], item="screen frame", tile=0.9)
        for a, c in ((1.5, 2.45), (-3.27, -2.72)):
            drape(b, red, (x1 - 0.3, 4.15, a), (0, 0, c - a), (0, -3.74, 0), int(60 * (c - a)), 12, lambda u, v, w=c - a: 0.055 * math.sin(u * w * 46) * (0.55 + 0.45 * v) + 0.02 * math.sin(u * w * 17 + 2), "screen curtains", 0.9)
        drape(b, red, (x1 - 0.36, 4.3, -3.27), (0, 0, 5.72), (0, -0.42, 0), 190, 4, lambda u, v: 0.035 * math.sin(u * 230) * (0.3 + 0.7 * v) + 0.02 * math.sin(u * 60), "screen curtains", 0.9)
        b.boxes(plain("gold braid", [0.6, 0.42, 0.16], 0.4, 0.7), [((x1 - 0.37, 3.885, -0.41), (0.03, 0.035, 5.7))], item="screen curtains", baked=False)
        b.boxes(wood, [((x1 - 0.35, 0.2, -0.41), (0.7, 0.4, 5.72)), ((x1 - 0.7, 0.4, -0.41), (0.06, 0.05, 5.76))], item="low stage", tile=1.0)
        self.piano(b, lib, wood, brass, 3.3, 1.98)

        # High up behind the audience, the window of the man who turns the film.
        b.boxes(white, [((x0 + 0.02, 3.72 + s * 0.17, -0.6), (0.08, 0.05, 0.5)) for s in (-1, 1)] + [((x0 + 0.02, 3.72, -0.6 + s * 0.23), (0.08, 0.38, 0.05)) for s in (-1, 1)], item="projection window")
        picture(b, dark, "x", x0 + 0.01, -0.6, 3.72, 0.42, 0.3, "projection window", casts=False)
        b.turned(glowing("lens of the projector", [900, 880, 820], "projector"), (x0 + 0.02, 3.69, -0.6), [(0.001, 0), (0.03, 0.01), (0.036, 0.03), (0.03, 0.05), (0.001, 0.06)], sides=20, item="projection window", casts=False, baked=False)

        # Lamps on the walls. They are turned down while the film runs.
        glass = glowing("globes", [120, 66, 24], "sconces")
        spots = [((x, 2.5, z0 + 0.17), (x, 2.38, z0), (x, 2.36, z0 + 0.15)) for x in (-3.3, -1.0, 1.3)] + [((x0 + 0.17, 2.62, -1.2), (x0, 2.5, -1.2), (x0 + 0.15, 2.48, -1.2))]
        balls(b, glass, [s[0] for s in spots], 0.085, "wall lamps", 20, casts=False)
        tubes(b, brass, [([foot, knee, (top[0], top[1] - 0.07, top[2])], 0.011) for top, foot, knee in spots], "wall lamps")
        b.boxes(brass, [((foot[0] + (0.01 if foot[0] == x0 else 0), foot[1], foot[2] + (0.01 if foot[0] != x0 else 0)), (0.02, 0.2, 0.07) if foot[0] == x0 else (0.07, 0.2, 0.02)) for _, foot, _ in spots], item="wall lamps", baked=False)
        # Beams, a skirting and a rail for pictures.
        b.boxes(white, [((x, h - 0.1, -0.3), (0.2, 0.2, 6.1)) for x in (-2.3, 0.42)] + [((0, 3.5, z0 + 0.02), (8.7, 0.06, 0.05)), ((0, 0.09, z0 + 0.015), (8.7, 0.18, 0.03)), ((0, h - 0.06, z0 + 0.06), (8.7, 0.12, 0.12))], item="trim", tile=0.9)

    @staticmethod
    def piano(b, lib, wood, brass, x, z):
        """An upright for whoever plays to the film, with its back to the wall of the screen: one reads the notes and sees the picture over them."""
        black = plain("piano black", [0.022, 0.018, 0.016], 0.16)
        b.boxes(black, [((x + 0.2, 0.62, z), (0.36, 1.2, 1.36)), ((x + 0.17, 1.235, z), (0.46, 0.03, 1.42)), ((x - 0.11, 0.66, z), (0.34, 0.08, 1.36)), ((x - 0.13, 0.33, z - 0.62), (0.08, 0.6, 0.08)), ((x - 0.13, 0.33, z + 0.62), (0.08, 0.6, 0.08)),
                        ((x + 0.03, 0.05, z), (0.56, 0.1, 1.36)), ((x - 0.11, 0.71, z - 0.65), (0.34, 0.06, 0.06)), ((x - 0.11, 0.71, z + 0.65), (0.34, 0.06, 0.06)), ((x + 0.0, 0.8, z), (0.03, 0.16, 1.24), 0, 0)], item="piano")
        b.boxes(plain("piano keys", [0.78, 0.76, 0.69], 0.25), [((x - 0.18, 0.715, z - 0.6 + 0.0236 * (i + 0.5)), (0.14, 0.02, 0.0222)) for i in range(51)], item="piano", baked=False)
        b.boxes(plain("black keys", [0.02, 0.02, 0.02], 0.25), [((x - 0.15, 0.73, z - 0.6 + 0.0236 * (i + 1)), (0.09, 0.022, 0.011)) for i in range(50) if i % 7 in (0, 1, 3, 4, 5)], item="piano", baked=False)
        paper = plain("sheet music", [0.8, 0.77, 0.68], 0.9, doubleSided=True)
        for s in (-1, 1):
            drape(b, paper, (x + 0.0, 1.2, z + s * 0.11 - 0.1), (0, 0, 0.2), (-0.05, -0.29, 0), 6, 3, lambda u, v, s=s: 0.01 * (u if s < 0 else 1 - u), "piano", baked=False)
        b.turned(brass, (x + 0.02, 1.25, z - 0.26), [(0.05, 0), (0.052, 0.012), (0.012, 0.02), (0.01, 0.2), (0.014, 0.21)], sides=20, item="piano lamp", baked=False)
        b.turned(plain("green shade", [0.05, 0.16, 0.1], 0.3, doubleSided=True), (x - 0.02, 1.5, z - 0.26), [(0.085, 0), (0.07, 0.06), (0.03, 0.09), (0.001, 0.095)], sides=26, item="piano lamp", casts=False, baked=False)
        balls(b, glowing("piano bulb", [1300, 700, 260], "piano"), [(x - 0.02, 1.52, z - 0.26)], 0.022, "piano lamp", casts=False)
        b.turned(black, (x - 0.62, 0, z), [(0.17, 0), (0.17, 0.03), (0.03, 0.06), (0.028, 0.44), (0.16, 0.46), (0.175, 0.475), (0.175, 0.5), (0.15, 0.52), (0.001, 0.52)], sides=30, item="piano stool")



class Parlour:
    """A room in Haji Agha's house (Tehran, 1933), as far as the film shows one: dark walls, one window that is too bright for the
    film of that time, a small table for two, and a stair at the back. In the film the stair is outside. What stands in the room has been carried over from other places."""
    name, note, is_exterior = "Haji Agha’s house, 1933", "Dark walls, one bright window, a table for two, and a stair on which somebody may be listening.", False
    low, high, centre = [-2.4, 0.2, -2.3], [2.4, 3.3, 5.4], [-0.1, 1.5, 0.4]
    facing = 180
    mirror = None
    probes = {"low": [-2.45, 0.2, -2.35], "high": [2.45, 3.3, 2.85], "spacing": 0.6, "rays": 144, "patch": 0.28}
    marks = [mark("left", "At the table, on the left", -0.86, -0.28, 78, "sit"), mark("right", "At the table, on the right", 0.34, -0.28, -78, "sit"), mark("window", "At the window", -1.1, -1.75, 180),
             mark("stair", "At the foot of the stair", 0.15, -1.55, 60), mark("divan", "On the divan", -2.05, 0.75, 90, "sit"), mark("table", "Beside the table", 0.62, 0.55, -140), mark("gramophone", "At the gramophone", 1.45, -0.12, 90),
             mark("door", "At the door", 2.05, 1.75, -110), mark("centre", "Centre of the room", -0.2, 1.1, 0), mark("mirror", "At the mirror", 1.95, -1.05, 90)]
    practicals = [practical("window", "Window", [-1.1, 1.75, -2.42], [0, 0, 1], (1.0, 1.7), 0, 6500, 170, window=True, shadow=True),
                  practical("lamp", "Oil lamp over the table", [-0.26, 1.98, -0.3], [0, -1, 0], (0.3, 0.3), 900, 2250, 165),
                  practical("night", "Oil lamp on the chest", [2.3, 1.22, 0.86], [-1, 0.1, 0], (0.06, 0.08), 160, 2050, 360, shadow=False)]

    def build(self, b, lib):
        low, high = (-2.6, 0, -2.5), (2.6, 3.5, 3.0)
        pane = (-1.6, -0.6, 0.9, 2.6)
        paper = lib.surface("plastered_wall_02", tint=[0.5, 0.44, 0.33], paint="walls", metallic=0)
        panel = lib.surface("dark_paneled_wood", tint=[0.4, 0.3, 0.24], metallic=0)
        studio_room(b, low, high, lib.surface("wood_floor_worn", tint=[0.52, 0.4, 0.32], paint="floor", metallic=0), plain("ceiling", [0.5, 0.46, 0.39], 0.95), paper, panel, 1.02, {"z": [pane]}, wall_tile=2.0, floor_tile=2.2)
        outer_walls(b, low, high, {"z": [(pane[0] - 0.12, pane[1] + 0.12, pane[2] - 0.12, pane[3] + 0.12)]})
        wood, white = lib.surface("dark_wooden_planks", tint=[0.4, 0.3, 0.24], paint="wood", metallic=0), plain("white paint", [0.66, 0.63, 0.55], 0.5, paint="trim")
        brass = plain("brass", [0.66, 0.46, 0.18], 0.26, 1.0)
        gaps = {"z": [(-1.66, -0.54)], "-x": [(1.28, 2.22)]}
        along_walls(b, wood, low, high, 0.08, 0.16, 0.03, gaps={"-x": gaps["-x"]}), along_walls(b, wood, low, high, 1.02, 0.07, 0.045, gaps=gaps), along_walls(b, wood, low, high, 3.1, 0.05, 0.05)
        b.boxes(wood, [((x, 3.42, 0.25), (0.16, 0.16, 5.5)) for x in (-1.75, -0.6, 0.6, 1.75)], item="beams", tile=1.2)

        # The window: two wings with small panes, deep in the wall, and a curtain of lace that is drawn halfway.
        a0, a1, h0, h1 = pane
        m, w, z = (a0 + a1) / 2, a1 - a0, -2.5
        b.boxes(white, [((m, h0 - 0.03, z + 0.04), (w + 0.26, 0.06, 0.24)), ((m, h1 + 0.05, z), (w + 0.2, 0.1, 0.16))] + [((x, (h0 + h1) / 2, z), (0.1, h1 - h0 + 0.1, 0.16)) for x in (a0 - 0.05, a1 + 0.05)], item="window frame", tile=0.9)
        b.boxes(white, [((m + dx, (h0 + h1) / 2, z - 0.03), (wide, h1 - h0, 0.05)) for dx, wide in ((0, 0.1), (-0.25, 0.028), (0.25, 0.028), (-w / 2 + 0.03, 0.06), (w / 2 - 0.03, 0.06))] + [((m, h0 + (h1 - h0) * i / 4, z - 0.03), (w, 0.028 if i % 4 else 0.07, 0.045)) for i in range(5)], item="window frame", tile=0.9)
        hang_view(b, "parlour")
        lace = {"name": "lace", "model": "fabric", "tint": [0.8, 0.78, 0.7], "roughness": 0.95, "metallic": 0, "doubleSided": True}
        for x, way in ((a0 - 0.16, 1), (a1 + 0.16, -1)):
            drape(b, lace, (x if way > 0 else x - 0.34, h1 + 0.16, z + 0.16), (0.34, 0, 0), (0, h0 - h1 - 0.5, 0), 26, 12, lambda u, v: 0.026 * math.sin(u * 27 + 0.4) * (0.5 + 0.5 * v) + 0.01 * math.sin(u * 61), "curtains", 0.5)
        tubes(b, brass, [([(a0 - 0.28, h1 + 0.17, z + 0.16), (a1 + 0.28, h1 + 0.17, z + 0.16)], 0.012)], "curtains"), balls(b, brass, [(x, h1 + 0.17, z + 0.16) for x in (a0 - 0.29, a1 + 0.29)], 0.024, "curtains")

        # The stair along the back wall, up to a landing with a curtain before the rooms of the family.
        rise, run, steps, sx, front = 0.19, 0.215, 8, 0.42, -1.68
        for i in range(steps):
            top = rise * (i + 1)
            x = sx + run * i
            right = x + run if i < steps - 1 else 2.6
            b.boxes(wood, [(((x + right) / 2, top / 2, (front + low[2]) / 2), (right - x, top, front - low[2])), (((x + right) / 2 - 0.012, top - 0.012, (front + low[2]) / 2 + 0.014), (right - x + 0.03, 0.026, front - low[2] + 0.03))], item="stair", tile=0.9)
        red = painting(lib, "painted_rug", model="fabric", roughness=0.95)
        for i in range(steps - 1):
            x, top = sx + run * i, rise * (i + 1)
            y0, part = top - rise + (0.003 if i else 0.003), (0.1, i / 8, 0.9, i / 8 + 1 / 16)
            sheet(b, red, [(x - 0.03, y0, -2.36), (x - 0.03, y0, -1.84), (x - 0.03, top + 0.004, -1.84), (x - 0.03, top + 0.004, -2.36)][::1], "stair carpet", part)
            sheet(b, red, [(x - 0.03, top + 0.004, -2.36), (x - 0.03, top + 0.004, -1.84), (x + run - 0.02, top + 0.004, -1.84), (x + run - 0.02, top + 0.004, -2.36)], "stair carpet", (0.1, i / 8 + 1 / 16, 0.9, i / 8 + 1 / 8))
        post = [(0.03, 0), (0.034, 0.02), (0.022, 0.05), (0.016, 0.1), (0.027, 0.24), (0.03, 0.3), (0.018, 0.42), (0.014, 0.6), (0.022, 0.7), (0.026, 0.74), (0.001, 0.74)]
        for i in range(steps + 2):
            x = sx + run * (i + 0.45)
            b.turned(wood, (x, rise * min(i + 1, steps), front + 0.045 - 0.05), post, sides=14, item="banister")
        b.turned(wood, (sx - 0.09, 0, front - 0.005), [(0.07, 0), (0.07, 0.16), (0.05, 0.2), (0.045, 0.3), (0.06, 0.62), (0.045, 0.9), (0.066, 0.98), (0.066, 1.06), (0.03, 1.08), (0.058, 1.13), (0.062, 1.18), (0.04, 1.23), (0.001, 1.245)], sides=26, item="banister")
        tubes(b, wood, [([(sx - 0.09, 1.0, front - 0.005), (sx + run * 0.45, rise + 0.76, front - 0.005), (sx + run * (steps - 0.55), rise * steps + 0.76, front - 0.005), (2.58, rise * steps + 0.76, front - 0.005)], 0.032)], "banister", 12, baked=True)
        up = rise * steps
        cloth = lib.surface("velour_velvet", tint=[0.3, 0.05, 0.045], model="fabric", metallic=0, doubleSided=True)
        picture(b, plain("dark inside", [0.02, 0.018, 0.017], 0.95), "-x", 2.595, -2.08, up + 0.92, 0.7, 1.84, "landing curtain", casts=False)
        b.boxes(wood, [((2.57, up + 0.92, -2.08 + s * 0.39), (0.06, 1.9, 0.08)) for s in (-1, 1)] + [((2.57, up + 1.88, -2.08), (0.06, 0.08, 0.86))], item="landing curtain", tile=0.8)
        drape(b, cloth, (2.55, up + 1.82, -2.44), (0, 0, 0.44), (0, -1.78, 0), 22, 9, lambda u, v: 0.03 * math.sin(u * 26) * (0.5 + 0.5 * v), "landing curtain", 0.8)

        # The table for two, with a cloth on it, tea, pomegranates and a few flowers.
        tx, tz, top, half = -0.26, -0.3, 0.74, 0.34
        b.boxes(wood, [((tx, top - 0.02, tz), (2 * half, 0.035, 2 * half))] + [((tx + s * (half - 0.05), 0.36, tz + t * (half - 0.05)), (0.045, 0.72, 0.045)) for s in (-1, 1) for t in (-1, 1)], item="table", tile=0.9)
        linen = lib.surface("cotton_jersey", tint=[0.9, 0.87, 0.78], model="fabric", metallic=0, doubleSided=True)
        e = half + 0.012
        drape(b, linen, (tx - e, top, tz - e), (2 * e, 0, 0), (0, 0, 2 * e), 10, 10, lambda u, v: 0.002, "tablecloth", 0.7)
        for corner, across in (((tx - e, top, tz + e), (2 * e, 0, 0)), ((tx + e, top, tz - e), (-2 * e, 0, 0)), ((tx + e, top, tz + e), (0, 0, -2 * e)), ((tx - e, top, tz - e), (0, 0, 2 * e))):
            drape(b, linen, corner, across, (0, -0.3, 0), 30, 6, lambda u, v: 0.003 + v * (0.014 + 0.014 * math.sin(u * 17 + 1)), "tablecloth", 0.7)
        b.borrow("yard", "tea", tx, tz + 0.22, y=top + 0.004, yaw=-16, item="tea")
        b.borrow("yard", "pomegranates", tx - 0.17, tz - 0.21, y=top + 0.004, yaw=35, scale=0.66, only=self.near("yard", "pomegranates", (2.6, 0.5, -2.67), lib), item="pomegranates")
        b.borrow("living", "vase", tx + 0.16, tz - 0.23, y=top + 0.004, item="vase", scale=0.72)
        r = random.Random(12)
        stems, heads = [], []
        for i in range(11):
            a, out, high_up = i * 2.4, r.uniform(0.03, 0.11), r.uniform(0.33, 0.43)
            foot, head = (tx + 0.16, top + 0.2, tz - 0.23), (tx + 0.16 + out * math.cos(a), top + high_up, tz - 0.23 + out * math.sin(a))
            stems.append(([foot, ((foot[0] * 0.6 + head[0] * 0.4), (foot[1] + head[1]) / 2 + 0.02, (foot[2] * 0.6 + head[2] * 0.4)), head], 0.0016)), heads.append(head)
        tubes(b, plain("stems", [0.1, 0.17, 0.06], 0.7), stems, "flowers", 6)
        for i, tint in enumerate(([0.82, 0.8, 0.72], [0.62, 0.16, 0.14])):
            balls(b, plain(f"petals {i}", tint, 0.8), [(h[0] + d * 0.011 * math.cos(k * 1.05), h[1] + 0.004 * d, h[2] + d * 0.011 * math.sin(k * 1.05)) for h in heads[i::2] for d, ks in ((0, 1), (1, 6), (1.8, 6)) for k in range(ks)], 0.0095, "flowers", 8, squash=0.6)
        b.borrow("living", "dining chairs", -0.9, -0.28, yaw=self.turn(0, 78), only=[0], item="chairs"), b.borrow("living", "dining chairs", 0.38, -0.28, yaw=self.turn(1, -78), only=[1], item="chairs")

        # The lamp over the table: oil, in white glass, on a chain.
        glass = glowing("lamp globe", [34, 21, 9], "lamp")
        b.turned(glass, (tx, 1.9, tz), [(0.05, 0), (0.09, 0.02), (0.115, 0.07), (0.115, 0.11), (0.09, 0.16), (0.045, 0.19), (0.036, 0.21)], sides=36, item="hanging lamp", casts=False, baked=False)
        b.turned(brass, (tx, 1.8, tz), [(0.001, 0), (0.012, 0.005), (0.03, 0.03), (0.075, 0.06), (0.082, 0.085), (0.06, 0.1), (0.052, 0.11)], sides=36, item="hanging lamp", baked=False)
        b.turned(brass, (tx, 2.17, tz), [(0.17, 0), (0.12, 0.05), (0.03, 0.09), (0.012, 0.1), (0.012, 0.13), (0.001, 0.135)], sides=36, item="hanging lamp", baked=False)
        tubes(b, brass, [([(tx + 0.08 * math.cos(a), 1.88, tz + 0.08 * math.sin(a)), (tx + 0.165 * math.cos(a), 2.04, tz + 0.165 * math.sin(a)), (tx + 0.165 * math.cos(a), 2.17, tz + 0.165 * math.sin(a))], 0.004) for a in (0.5, 2.6, 4.7)] + [([(tx, 2.29, tz), (tx, 3.5, tz)], 0.005)], "hanging lamp", 8)

        # The divan under the left wall: a carpet over it, and cushions.
        b.boxes(wood, [((-2.18, 0.2, 0.75), (0.78, 0.34, 2.0)), ((-2.18, 0.38, 0.75), (0.84, 0.04, 2.06))], item="divan", tile=0.9)
        sheet(b, red, [(-1.752, 0.406, 1.76), (-1.752, 0.406, -0.26), (-2.58, 0.406, -0.26), (-2.58, 0.406, 1.76)], "divan", (0, 0, 1, 1)), sheet(b, red, [(-1.752, 0.14, 1.76), (-1.752, 0.14, -0.26), (-1.752, 0.406, -0.26), (-1.752, 0.406, 1.76)], "divan", (0, 0.0, 1, 0.2))
        dark_red, blue = lib.surface("velour_velvet", tint=[0.46, 0.07, 0.055], model="fabric", metallic=0), lib.surface("velour_velvet", tint=[0.07, 0.18, 0.2], model="fabric", metallic=0)
        for z_, cloth_, turn in ((0.06, blue, 88), (0.74, dark_red, 92), (1.42, blue, 90)):
            pillow(b, cloth_, (-2.45, 0.63, z_), (0.62, 0.45, 0.2), turn, -13)

        # Along the walls: the clock, the chest with a lamp, the mirror, the gramophone, pictures and a carpet.
        b.borrow("living", "grandfather clock", -2.33, -1.35, yaw=90, item="grandfather clock")
        chest = 0.925
        b.borrow("office", "drawers", 2.2, 0.3, scale=0.85, item="chest")
        b.borrow("yard", "oil lamp", 2.3, 0.86, y=chest, item="oil lamp", lamps="night")
        b.borrow("yard", "samovar", 2.28, 0.44, y=chest, yaw=-90, item="samovar", scale=0.85)
        self.gramophone(b, wood, brass, 2.27, -0.12, chest)
        b.borrow("living", "mirror", 2.575, -1.0, y=1.3, yaw=-90, item="mirror")
        b.borrow("living", "pictures", -2.56, 0.75, y=1.5, yaw=90, item="pictures")
        b.borrow("office", "suitcase", -2.28, 2.35, yaw=8, only=self.near("office", "suitcase", (-2.5, 0.7, -0.1), lib), item="suitcase")
        sheet(b, red, [(-1.55, 0.008, 1.5), (1.35, 0.008, 1.5), (1.35, 0.008, -1.25), (-1.55, 0.008, -1.25)], "rug", (0, 0, 1, 1), casts=False)

        # The door to the street.
        d0, d1 = 1.3, 2.2
        b.boxes(wood, [((2.585, 1.04, (d0 + d1) / 2), (0.05, 2.08, d1 - d0))] + [((2.555, 1.07, d), (0.1, 2.16, 0.09)) for d in (d0 - 0.02, d1 + 0.02)] + [((2.555, 2.15, (d0 + d1) / 2), (0.1, 0.09, d1 - d0 + 0.13))], item="door", tile=0.8)
        b.boxes(panel, [((2.552, h, (d0 + d1) / 2 + dz), (0.014, tall, 0.3)) for dz in (-0.2, 0.2) for h, tall in ((0.52, 0.66), (1.42, 0.92))], item="door", baked=False)
        b.turned(brass, (2.5, 0.99, d0 + 0.1), [(0.001, 0), (0.02, 0.006), (0.028, 0.025), (0.02, 0.045), (0.001, 0.05)], sides=20, item="door", baked=False)

    @staticmethod
    def near(place, piece, point, lib, reach=0.45):
        """The numbers of the pieces of this name that stand round a point of their old place."""
        there = json.loads((lib.out / f"sets/{place}.json").read_text())
        out = []
        for n, entry in enumerate(i for i in there["instances"] if i["item"] == piece):
            m, t = there["meshes"][entry["mesh"]], np.array(entry["transform"], float).reshape(4, 4).T
            middle = t[:3, :3] @ ((np.array(m["low"]) + m["high"]) / 2) + t[:3, 3]
            if np.hypot(middle[0] - point[0], middle[2] - point[2]) < reach:
                out.append(n)
        return out

    @staticmethod
    def turn(n, yaw):
        """The two dining chairs looked elsewhere where they come from."""
        return yaw - (120, -80)[n]

    @staticmethod
    def gramophone(b, wood, brass, x, z, y):
        """A box that is wound up, a disc, and a horn that looks into the room."""
        black = plain("shellac", [0.02, 0.018, 0.018], 0.2)
        b.boxes(wood, [((x, y + 0.085, z), (0.36, 0.15, 0.36)), ((x, y + 0.012, z), (0.4, 0.024, 0.4)), ((x, y + 0.166, z), (0.38, 0.016, 0.38))], item="gramophone", tile=0.6)
        b.turned(black, (x - 0.02, y + 0.176, z), [(0.125, 0), (0.125, 0.006), (0.04, 0.007), (0.001, 0.007)], sides=48, item="gramophone", baked=False)
        b.turned(plain("label", [0.5, 0.1, 0.07], 0.6), (x - 0.02, y + 0.183, z), [(0.04, 0), (0.04, 0.001), (0.005, 0.001), (0.004, 0.01), (0.001, 0.011)], sides=30, item="gramophone", baked=False)
        # The horn is a tube that opens, and its inside is seen as well.
        ts = np.linspace(0, 1, 26)
        way = [(x + 0.13 - 0.04 * math.sin(t * math.pi) - 0.42 * t ** 2.2, y + 0.3 + 0.36 * math.sin(t * math.pi * 0.62), z + 0.02) for t in ts]
        radii = [0.014 + 0.012 * t + 0.19 * t ** 4.2 for t in ts]
        horn = {**brass, "name": "horn", "doubleSided": True}
        position, normal, tangent, uv, triangles = [], [], [], [], []
        sides, p = 40, np.array(way)
        forward = kit.normalize(np.gradient(p, axis=0))
        for i in range(len(p)):
            side = np.array((0.0, 0.0, 1.0))
            other = np.cross(forward[i], side)
            a = np.linspace(0, 2 * math.pi, sides + 1)
            petals = 1 + 0.05 * np.abs(np.sin(a * 4)) * ts[i] ** 4
            out = np.cos(a)[:, None] * side + np.sin(a)[:, None] * other
            position.append(p[i] + out * (radii[i] * petals)[:, None]), normal.append(out - forward[i] * min(1.2, 3.2 * ts[i] ** 4)), tangent.append(np.repeat(forward[i][None], sides + 1, 0)), uv.append(np.stack([a / 6.28, np.full(sides + 1, ts[i])], 1))
            if i:
                c = (i - 1) * (sides + 1) + np.arange(sides)
                d = c + sides + 1
                triangles += [np.stack([c, c + 1, d + 1], 1), np.stack([c, d + 1, d], 1)]
        shape(b, horn, np.concatenate(position), kit.normalize(np.concatenate(normal)), np.concatenate(tangent), np.concatenate(uv), np.concatenate(triangles), "gramophone", baked=False)
        tubes(b, brass, [([(x + 0.13, y + 0.17, z + 0.02), (x + 0.13, y + 0.31, z + 0.02)], 0.014), ([(x + 0.13, y + 0.235, z + 0.02), (x + 0.08, y + 0.24, z + 0.06), (x + 0.02, y + 0.215, z + 0.075)], 0.007), ([(x, y + 0.09, z + 0.18), (x, y + 0.09, z + 0.25), (x + 0.06, y + 0.06, z + 0.25), (x + 0.06, y + 0.06, z + 0.3)], 0.006)], "gramophone", 10)
        balls(b, brass, [(x + 0.01, y + 0.208, z + 0.078)], 0.022, "gramophone", 14, squash=0.5)


def slab(b, material, outline, z, thick, item, tile=0.8, baked=True):
    """A board with a bent outline, given as (x, y) counter-clockwise from the front, that stands across the view."""
    flat = np.asarray(outline, float)
    middle, n = flat.mean(axis=0), len(flat)
    out = [[] for _ in range(5)]
    for side in (1, -1):
        points = np.concatenate([[middle], flat])
        fan = np.array([[0, 1 + k, 1 + (k + 1) % n] for k in range(n)]) + (0 if side > 0 else n + 1)
        out[0].append(np.c_[points, np.full(n + 1, z + side * thick / 2)]), out[1].append(np.tile((0.0, 0, side), (n + 1, 1))), out[2].append(np.tile((float(side), 0, 0), (n + 1, 1)))
        out[3].append(points * (side, -1) / tile), out[4].append(fan if side > 0 else fan[:, ::-1])
    edge = np.roll(flat, -1, 0) - flat
    way, run = edge / np.maximum(np.linalg.norm(edge, axis=1, keepdims=True), 1e-9), np.r_[0, np.cumsum(np.linalg.norm(edge, axis=1))]
    facet = np.c_[way[:, 1], -way[:, 0], np.zeros(n)]
    both = facet + np.roll(facet, 1, 0)
    soft = np.where((np.sum(facet * np.roll(facet, 1, 0), axis=1) > 0.8)[:, None], kit.normalize(both), 0)
    for k in range(n):
        m, a, c = 2 * (n + 1) + 4 * k, flat[k], flat[(k + 1) % n]
        first, last = (soft[j] if soft[j].any() else facet[k] for j in (k, (k + 1) % n))
        out[0].append([(*a, z + thick / 2), (*a, z - thick / 2), (*c, z - thick / 2), (*c, z + thick / 2)]), out[1].append([first, first, last, last]), out[2].append(np.tile((*way[k], 0.0), (4, 1)))
        out[3].append(np.array([(run[k], 0), (run[k], thick), (run[k + 1], thick), (run[k + 1], 0)]) / tile), out[4].append(np.array([[m, m + 1, m + 2], [m, m + 2, m + 3]]))
    shape(b, material, *(np.concatenate(v) for v in out[:4]), np.concatenate(out[4]), item, True, baked)


class Vault:
    """The rooms of the Phantom far below the opera house (The Phantom of the Opera, 1925), after the pictures of the unmasking: large
    stones, a door with a heavy curtain that hangs over its rod, a music stand with a violin on it, and the organ, seen from the side, at which he
    sits with his back to whoever comes in. Two broad steps go down to the front, with a carpet over them. The pipes, the ribs of the vault and what
    lies behind the door are ours: the film leaves them in the dark."""
    name, note, is_exterior = "Below the opera, 1925", "A vault of large stones, a curtain over a rod, and an organ at which nobody has to show their face.", False
    low, high, centre = [-3.0, 0.2, -2.4], [3.0, 3.5, 5.6], [0.2, 1.7, -0.6]
    facing = 180
    mirror = None
    probes = {"low": [-3.05, 0.3, -2.5], "high": [3.05, 3.6, 3.0], "spacing": 0.7, "rays": 144, "patch": 0.3}
    UP, DEEP = 0.26, -1.3
    marks = [mark("organ", "At the organ", 0.5, -1.3, 90, "sit", y=0.26), mark("behind", "Behind the bench", -0.02, -1.33, 88, y=0.26), mark("listening", "A step behind the bench", -0.5, -1.3, 88, y=0.26),
             mark("door", "In the door", -2.0, -2.2, 42, y=0.26), mark("curtain", "Before the curtain", -0.98, -1.0, 6, y=0.26), mark("stand", "Beside the music stand", -0.72, -1.8, 20, y=0.26),
             mark("before", "Before the organ", 0.0, -0.62, -24, y=0.26), mark("edge", "At the edge of the steps", -0.5, -0.2, 160, y=0.26), mark("steps", "Over the carpet", -0.36, 0.36, -32, y=0.13),
             mark("rug", "On the carpet below the steps", -0.75, 1.0, 158), mark("pillar", "At the pillar", 1.98, 0.84, 148), mark("candles", "Near the candles", 1.12, 1.18, 78), mark("centre", "Below the steps", 0.3, 1.6, 180)]
    practicals = [practical("lamp", "Pierced lamp under the vault", [-0.62, 2.62, -1.5], [0, -1, 0], (0.2, 0.2), 420, 2150, 175, shadow=False),
                  practical("candles", "Candles on the chest", [2.5, 1.95, 0.76], [-1, -0.1, -0.5], (0.35, 0.25), 520, 1950, 178, many=True),
                  practical("organ", "Candle at the organ", [1.5, 1.86, -0.86], [-1, -0.45, -0.35], (0.05, 0.08), 260, 1950, 176, shadow=False),
                  practical("passage", "Light behind the door", [-2.0, 2.3, -3.02], [0, -0.55, -1], (0.6, 0.3), 900, 2350, 170, shadow=False)]

    def build(self, b, lib):
        x0, x1, z0, z1, e, up = -3.2, 3.2, -2.6, 3.2, 0.05, self.UP
        spring, rise = 2.95, 0.95
        rough = lib.surface("concrete_wall_008", metallic=0)
        stone = {**rough, **painting(lib, "painted_stone_blocks", roughness=0.95), "tint": [0.78, 0.76, 0.74], "paint": "walls"}
        flags = {**stone, "name": "flagstones", "tint": [0.62, 0.60, 0.57], "paint": "floor", "roughness": 0.8}
        trim = {**rough, "name": "dressed stone", "tint": [0.62, 0.57, 0.48], "paint": "trim"}
        wood = lib.surface("dark_wooden_planks", tint=[0.3, 0.2, 0.15], paint="wood", metallic=0, roughness=0.6)
        iron, brass, dark = plain("wrought iron", [0.035, 0.032, 0.03], 0.5, 0.6), plain("old brass", [0.5, 0.33, 0.13], 0.36, 1.0), plain("dark inside", [0.02, 0.018, 0.017], 0.95)
        heavy = lib.surface("velour_velvet", tint=[0.12, 0.035, 0.04], model="fabric", metallic=0, doubleSided=True)
        satin = {"name": "satin", "model": "fabric", "tint": [0.62, 0.5, 0.4], "roughness": 0.42, "metallic": 0, "doubleSided": True}

        # The room: a floor below, a floor above, two steps between them, walls up to where the vault springs, and the vault.
        arch = lambda x: spring + rise * math.sqrt(max(0.0, 1 - (x / 3.2) ** 2))
        # The floor lies under the upper one as well: whoever builds the studio round this room goes by it.
        b.quads(flags, [[(x0 - e, 0, z1 + e), (x1 + e, 0, z1 + e), (x1 + e, 0, 0.3), (x0 - e, 0, 0.3)], [(x0 - e, 0, 0.3), (x1 + e, 0, 0.3), (x1 + e, 0, z0 - e), (x0 - e, 0, z0 - e)]], item="floor", tile=2.4)
        b.boxes(flags, [(((x0 + x1) / 2, up / 2, (z0 - 1.0 + 0.1) / 2), (x1 - x0 + 2 * e, up, 0.1 - z0 + 1.0)), (((x0 + x1) / 2, up / 4, 0.325), (x1 - x0 + 2 * e, up / 2, 0.47))], item="tiers", tile=2.4)
        b.boxes(trim, [(((x0 + x1) / 2, up - 0.02, 0.09), (x1 - x0, 0.045, 0.07)), (((x0 + x1) / 2, up / 2 - 0.02, 0.55), (x1 - x0, 0.045, 0.07))], item="tiers", tile=1.2)
        door = (-2.5, -1.5, up - 0.1, 2.32)
        for side, at, a0, a1, item in (("z", z0, x0, x1, "walls"), ("x", x0, z0, z1, "walls"), ("-x", x1, z0, z1, "walls")):
            wall(b, stone, side, at, a0 - e, a1 + e, -e, spring, [door] if side == "z" else (), item, 3.0)
        wall(b, stone, "-z", z1, x0 - e, x1 + e, -e, spring, (), "wild wall", 3.0, casts=False)
        xs = np.linspace(x0, x1, 33)
        for z, face, item in ((z0, 1, "walls"), (z1, -1, "wild wall")):
            pairs = list(zip(xs, xs[1:]))
            b.quads(stone, [[(a, spring, z), (c, spring, z), (c, max(arch(c), spring + 1e-4), z), (a, max(arch(a), spring + 1e-4), z)] if face > 0 else [(c, spring, z), (a, spring, z), (a, max(arch(a), spring + 1e-4), z), (c, max(arch(c), spring + 1e-4), z)] for a, c in pairs], item=item, tile=3.0, casts=face > 0)
        down = lambda p: kit.normalize(np.stack([-p[:, 0] / 3.2 ** 2, -(p[:, 1] - spring) / rise ** 2 - 1e-3, np.zeros(len(p))], 1))
        b.quads({**stone, "tint": [0.55, 0.53, 0.5]}, [[(a, arch(a), z0 - e), (c, arch(c), z0 - e), (c, arch(c), z1 + e), (a, arch(a), z1 + e)] for a, c in zip(xs, xs[1:])], item="ceiling", tile=3.0, smooth=down)
        # Ribs, which come out of the walls and meet over the room.
        for z in (-2.42, -0.45, 1.75):
            inner = [(x * 0.955, spring - 0.06 + (arch(x) - spring) * 0.93) for x in np.linspace(x1, x0, 25)]
            outline = [(x0 - e, 0.0), (x0 + 0.16, 0.0)] + inner[::-1] + [(x1 - 0.16, 0.0), (x1 + e, 0.0)] + [(x, arch(x) + 0.06) for x in np.linspace(x1, x0, 25)]
            self.rib(b, trim, outline, z, 0.26 if z > -2 else 0.3)

        self.door(b, lib, trim, stone, heavy, satin, iron, door, z0)
        self.music_stand(b, wood, iron, -0.16, -2.12)
        self.bench(b, lib, wood, 0.47, self.DEEP)
        self.organ(b, lib, wood, brass, self.DEEP)
        self.lamp(b, brass, -0.62, 2.62, -1.5, arch(-0.62))

        # The carpet over the steps.
        rug, part = painting(lib, "painted_rug", model="fabric", roughness=0.95), 0.0
        way = [(up + 0.006, -0.75), (up + 0.006, 0.135), (up / 2 + 0.008, 0.14), (up / 2 + 0.008, 0.595), (0.008, 0.6), (0.008, 1.75)]
        long = sum(math.dist(p, q) for p, q in zip(way, way[1:]))
        for (y, z), (y2, z2) in zip(way, way[1:]):
            step = math.dist((y, z), (y2, z2)) / long
            sheet(b, rug, [(-1.55, y2, z2), (0.15, y2, z2), (0.15, y, z), (-1.55, y, z)], "rug", (0, part, 1, part + step), casts=False)
            part += step

        # On the right, a dark chest with books on it and a stand with many candles.
        self.cabinet(b, lib, wood, brass, 2.66, 0.97, out=-1, wide=0.84, item="chest", floor=0.0)
        # Behind it a pillar at the end of the steps: he leans his forehead on it when he cannot look at her any more.
        b.boxes(stone, [((2.5, 1.84, 0.215), (0.6, 3.72, 0.47))], item="pillar", tile=3.0)
        b.boxes(trim, [((2.5, 0.09, 0.215), (0.68, 0.18, 0.55)), ((2.5, 2.86, 0.215), (0.68, 0.14, 0.55))], item="pillar", tile=1.2)
        # On the upper floor, left of the door, a dark cabinet with a painted urn on it.
        self.cabinet(b, lib, wood, brass, -2.94, -1.62), self.urn(b, -2.94, self.UP + 1.003, -1.62)
        self.candles(b, iron, 2.5, 1.003, 0.76)
        r = random.Random(3)
        y = 1.005
        for i in range(5):
            size = (r.uniform(0.15, 0.2), r.uniform(0.028, 0.05), r.uniform(0.2, 0.26))
            b.boxes(plain(f"old book {i}", [(0.16, 0.05, 0.04), (0.07, 0.09, 0.07), (0.2, 0.13, 0.07), (0.05, 0.05, 0.08), (0.14, 0.09, 0.05)][i], 0.7), [((2.64 + r.uniform(-0.02, 0.02), y + size[1] / 2, 1.21), size, r.uniform(-22, 22))], item="old books", tile=0.4)
            y += size[1]

    @staticmethod
    def rib(b, material, outline, z, thick):
        """A rib is no board: its outline has a hole where the room is. So it is laid as one strip along the inside, and two faces."""
        n = (len(outline) - 4) // 2
        inner = np.array([outline[1]] + outline[2:2 + n] + [outline[2 + n]], float)
        outer = np.array([outline[0]] + outline[-n:][::-1] + [outline[3 + n]], float)
        quads = []
        for k in range(len(inner) - 1):
            a, c, d, f = inner[k], inner[k + 1], outer[k + 1], outer[k]
            quads += [[(*a, z - thick / 2), (*c, z - thick / 2), (*c, z + thick / 2), (*a, z + thick / 2)]]
            quads += [[(*f, z + thick / 2), (*a, z + thick / 2), (*c, z + thick / 2), (*d, z + thick / 2)], [(*a, z - thick / 2), (*f, z - thick / 2), (*d, z - thick / 2), (*c, z - thick / 2)]]
        # Two legs and the arch in pieces, so that what stands in the way of a lens or a lamp is the stone and not the air below it.
        last = len(inner) - 2
        for low, high in [(0, 1), *((k, min(k + 4, last)) for k in range(1, last, 4)), (last, last + 1)]:
            b.quads(material, quads[low * 3:high * 3], item="ribs", tile=1.4)

    @staticmethod
    def door(b, lib, trim, stone, heavy, satin, iron, door, z0):
        """The way in, and the curtain that somebody has thrown over the left end of its rod."""
        a0, a1, _, top = door
        up = Vault.UP
        # A jamb of light stone, block by block.
        heights = np.linspace(up, top, 6)
        for n, (y, y2) in enumerate(zip(heights, heights[1:])):
            for x, way in ((a0, -1), (a1, 1)):
                wide = 0.19 if n % 2 else 0.24
                b.boxes(trim, [((x + way * wide / 2, (y + y2) / 2, z0 - 0.02), (wide, y2 - y - 0.006, 0.16))], item="door frame", tile=1.1)
        b.boxes(trim, [(((a0 + a1) / 2, top + 0.13, z0 - 0.02), (a1 - a0 + 0.56, 0.26, 0.17))], item="door frame", tile=1.1)
        deep = z0 - 0.95
        b.quads(stone, [[(a0 - 0.02, up, deep), (a0 - 0.02, up, z0), (a0 - 0.02, top, z0), (a0 - 0.02, top, deep)][::-1], [(a1 + 0.02, up, z0), (a1 + 0.02, up, deep), (a1 + 0.02, top, deep), (a1 + 0.02, top, z0)][::-1], [(a0 - 0.02, top, deep), (a1 + 0.02, top, deep), (a1 + 0.02, top, z0), (a0 - 0.02, top, z0)]], item="passage", tile=3.0)
        b.quads(plain("dark inside", [0.02, 0.018, 0.017], 0.95), [[(a0 - 0.1, up - 0.1, deep), (a1 + 0.1, up - 0.1, deep), (a1 + 0.1, top + 0.1, deep), (a0 - 0.1, top + 0.1, deep)]], item="passage", tile=0)
        # Satin, which comes together at the top of the door and falls apart below.
        m, wide = (a0 + a1) / 2, a1 - a0 + 0.1

        def hang(material, item, xs, tops, feet, z, folds, deep_folds, rows=14, shift=0.0):
            """A cloth with a top and a foot of its own for every thread."""
            u = np.linspace(0, 1, len(xs))
            v = np.linspace(0, 1, rows + 1)[:, None]
            x = np.array(xs)[None, :] if np.ndim(xs[0]) == 0 else (np.array(xs)[:, 0] * (1 - v) + np.array(xs)[:, 1] * v)
            x = np.broadcast_to(x, (rows + 1, len(xs)))
            y = np.array(tops) * (1 - v) + np.array(feet) * v
            wave = np.sin(u * folds + shift) + 0.45 * np.sin(u * folds * 2.37 + 1.3)
            p = np.stack([x, y, z + deep_folds * wave * (0.45 + 0.55 * v)], -1)
            along, below = np.gradient(p, axis=1), np.gradient(p, axis=0)
            normal = kit.normalize(np.cross(below, along).reshape(-1, 3))
            index = np.arange(p.shape[0] * p.shape[1]).reshape(p.shape[:2])
            a, c, d, f = index[:-1, :-1].ravel(), index[:-1, 1:].ravel(), index[1:, 1:].ravel(), index[1:, :-1].ravel()
            shape(b, material, p.reshape(-1, 3), normal, kit.normalize(along.reshape(-1, 3)), np.stack([x / 0.8, -y / 0.8], -1).reshape(-1, 2), np.concatenate([np.stack([a, f, d], 1), np.stack([a, d, c], 1)]), item, True, True)

        t = np.linspace(0, 1, 52)
        hang(satin, "satin", [(m - 0.03 + (k - 1) * 0.42, m - wide / 2 + k * 0.36) for k in t], [top - 0.02] * 52, [up + 0.01] * 52, z0 - 0.62, 41, 0.035)
        hang(satin, "satin", [(m - 0.03 + k * 0.5, m + wide / 2 - (1 - k) * 0.42) for k in t], [top - 0.02] * 52, [up + 0.01] * 52, z0 - 0.60, 46, 0.035, shift=2.0)
        # The rod, and the heavy cloth: thrown up on the left, and on the right down to the floor.
        rod, h, z = (a0 - 0.28, -0.72), top + 0.5, z0 + 0.19
        tubes(b, iron, [([(rod[0], h, z), (rod[1], h, z)], 0.022), ([(rod[0] + 0.12, h, z0), (rod[0] + 0.12, h, z + 0.02)], 0.016), ([(rod[1] - 0.1, h, z0), (rod[1] - 0.1, h, z + 0.02)], 0.016)], "curtain rod"), balls(b, iron, [(x, h, z) for x in rod], 0.04, "curtain rod")
        n = 110
        u = np.linspace(0, 1, n)
        x_top = rod[0] + 0.14 + u * (rod[1] - rod[0] - 0.24)
        swag = h - 0.10 - 0.80 * np.sin(np.clip(u / 0.62, 0, 1) * math.pi / 2) ** 1.5
        fall = np.clip((u - 0.57) / 0.06, 0, 1)
        fall = fall * fall * (3 - 2 * fall)
        foot = swag * (1 - fall) + (up + 0.012) * fall
        x_foot = x_top * (1 - 0.5 * fall) + 0.5 * fall * (-1.50 + (u - 0.57) / 0.43 * 0.98) + 0.03
        hang(heavy, "curtain", list(zip(x_top, x_foot)), [h + 0.02] * n, foot, z, 62, 0.042, 18)
        hang(heavy, "curtain", list(zip(x_top, x_top)), [h + 0.02] * n, [h - 0.22 - 0.05 * math.sin(t * 17) for t in u], z + 0.055, 58, 0.02, 5, 0.7)

    @staticmethod
    def cabinet(b, lib, wood, brass, x, z, out=1, wide=0.66, item="cabinet", floor=None):
        """A narrow cabinet of ebony with fittings of brass: a drawer, and below it a door. `out` is the side to which it opens, along X."""
        y, deep, tall = Vault.UP if floor is None else floor, 0.42, 1.02
        front = x + out * deep / 2
        b.boxes(wood, [((x, y + tall / 2, z), (deep, tall - 0.1, wide)), ((x, y + 0.03, z), (deep + 0.05, 0.06, wide + 0.05)), ((x, y + tall - 0.035, z), (deep + 0.07, 0.035, wide + 0.08)), ((x, y + tall - 0.075, z), (deep + 0.03, 0.045, wide + 0.04))], item=item, tile=0.8)
        b.boxes(wood, [((front + out * 0.006, y + 0.40, z), (0.014, 0.58, wide - 0.2)), ((front + out * 0.012, y + 0.40, z), (0.014, 0.50, wide - 0.28)), ((front + out * 0.008, y + 0.81, z), (0.016, 0.16, wide - 0.14))], item=item, tile=0.6)
        frame = [(front + out * 0.021, y + 0.40 + a * 0.25, z + c * (wide / 2 - 0.14)) for a, c in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
        tubes(b, brass, [(frame + frame[:1], 0.006)], item, 6), balls(b, brass, [(front + out * 0.022, y + 0.46, z + wide / 2 - 0.17)] + [(front + out * 0.03, y + 0.81, z + s * wide * 0.2) for s in (-1, 1)], 0.014, item)
        tubes(b, brass, [([(front + out * 0.012, y + 0.14, z + s * (wide / 2 - 0.035)), (front + out * 0.022, y + 0.5, z + s * (wide / 2 - 0.035)), (front + out * 0.012, y + 0.9, z + s * (wide / 2 - 0.035))], 0.011) for s in (-1, 1)], item, 8)

    @staticmethod
    def urn(b, x, y, z):
        """Painted china on a gilded foot, with two handles."""
        glaze, gold = plain("painted china", [0.10, 0.13, 0.2], 0.22), plain("gilded", [0.62, 0.43, 0.17], 0.3, 1.0)
        b.turned(gold, (x, y, z), [(0.07, 0), (0.072, 0.012), (0.05, 0.024), (0.026, 0.05), (0.022, 0.075), (0.034, 0.09)], sides=34, item="urn", baked=False)
        b.turned(glaze, (x, y + 0.09, z), [(0.034, 0), (0.07, 0.03), (0.094, 0.09), (0.098, 0.13), (0.085, 0.175), (0.052, 0.21), (0.04, 0.235), (0.041, 0.255)], sides=34, item="urn", baked=False)
        b.turned(gold, (x, y + 0.343, z), [(0.041, 0), (0.046, 0.012), (0.066, 0.03), (0.07, 0.036), (0.058, 0.037), (0.04, 0.02)], sides=34, item="urn", baked=False)
        b.turned(gold, (x, y + 0.175, z), [(0.0955, 0), (0.1005, 0.008), (0.1005, 0.03), (0.0975, 0.04)], sides=34, item="urn", baked=False)
        tubes(b, gold, [([(x, y + 0.35, z + s * 0.045), (x, y + 0.375, z + s * 0.085), (x, y + 0.34, z + s * 0.118), (x, y + 0.28, z + s * 0.115), (x, y + 0.235, z + s * 0.094)], 0.0075) for s in (-1, 1)], "urn", 8)

    @staticmethod
    def music_stand(b, wood, iron, x, z):
        """A stand of wrought iron with a lyre in its board, and a violin that hangs on its column."""
        y0 = Vault.UP
        tubes(b, iron, [([(x, y0 + 0.16, z), (x, y0 + 1.06, z)], 0.017)] + [([(x, y0 + 0.2, z), (x + 0.1 * math.cos(a), y0 + 0.13, z + 0.1 * math.sin(a)), (x + 0.24 * math.cos(a), y0 + 0.1, z + 0.24 * math.sin(a)), (x + 0.3 * math.cos(a), y0 + 0.012, z + 0.3 * math.sin(a))], 0.013) for a in (0.5, 2.6, 4.7)], "music stand", 10, baked=True)
        b.turned(iron, (x, y0 + 0.5, z), [(0.017, 0), (0.035, 0.02), (0.035, 0.035), (0.017, 0.055)], sides=18, item="music stand", baked=False)
        # The board leans back a little. Everything on it is given from its own lower middle.
        lean = 0.26
        at = lambda a, c, out=0.0: (x + a, y0 + 1.04 + c * math.cos(lean) + out * math.sin(lean), z + 0.02 - c * math.sin(lean) + out * math.cos(lean))
        spiral = lambda cx, cy, r, start, turn, n=22: [at(cx + r * (1 - 0.72 * i / n) * math.cos(start + turn * i / n), cy + r * (1 - 0.72 * i / n) * math.sin(start + turn * i / n)) for i in range(n + 1)]
        frame = [([at(-0.27, 0), at(0.27, 0), at(0.27, 0.36), at(-0.27, 0.36), at(-0.27, 0)], 0.013), ([at(-0.235, 0.035), at(0.235, 0.035), at(0.235, 0.325), at(-0.235, 0.325), at(-0.235, 0.035)], 0.007)]
        lyre = [(spiral(-0.105, 0.255, 0.055, 0.0, 7.4), 0.008), (spiral(0.105, 0.255, 0.055, math.pi, -7.4), 0.008), (spiral(-0.12, 0.1, 0.05, 1.4, -7.0), 0.008), (spiral(0.12, 0.1, 0.05, math.pi - 1.4, 7.0), 0.008),
                ([at(-0.05, 0.255), at(-0.10, 0.19), at(-0.115, 0.15)], 0.008), ([at(0.05, 0.255), at(0.10, 0.19), at(0.115, 0.15)], 0.008)] + [([at(d, 0.045), at(d, 0.315)], 0.004) for d in (-0.028, -0.01, 0.01, 0.028)]
        tubes(b, iron, frame + lyre, "music stand", 8, baked=True)
        quads = [[at(-0.3, 0.0, 0.0), at(0.3, 0.0, 0.0), at(0.3, 0.0, 0.055), at(-0.3, 0.0, 0.055)][::-1]]
        b.quads({**wood, "doubleSided": True}, quads, item="music stand", tile=0.6), tubes(b, iron, [([at(-0.3, 0.006, 0.055), at(0.3, 0.006, 0.055)], 0.008)], "music stand", 8)

        # The violin, scroll upwards. `w` is half of its width on the way from its foot to its neck.
        red, black, string = plain("varnish", [0.33, 0.115, 0.035], 0.22), plain("ebony", [0.02, 0.018, 0.017], 0.35), plain("gut", [0.7, 0.64, 0.5], 0.5)
        keys = ((0, 0.0), (0.02, 0.045), (0.07, 0.082), (0.17, 0.103), (0.27, 0.1), (0.36, 0.078), (0.43, 0.058), (0.53, 0.054), (0.62, 0.064), (0.7, 0.079), (0.8, 0.084), (0.9, 0.075), (0.96, 0.05), (1.0, 0.016))
        s = np.linspace(0, 1, 41)
        w = np.interp(s, *zip(*keys))
        low, zv = y0 + 0.50, z + 0.055
        for front in (1, -1):
            c = np.linspace(-1, 1, 15)
            px, py = x + 0.02 + np.outer(w, c), np.repeat((low + s * 0.355)[:, None], 15, 1)
            pz = zv + 0.018 + front * (0.016 + 0.013 * (1 - np.abs(c)[None, :] ** 2.2) * np.minimum(1, w / 0.08)[:, None])
            p = np.stack([px, py, pz], -1)
            normal = kit.normalize((np.cross(np.gradient(p, axis=1), np.gradient(p, axis=0)) * front).reshape(-1, 3) + (0, 0, 1e-9))
            index = np.arange(p.shape[0] * 15).reshape(-1, 15)
            a, d, f, g = index[:-1, :-1].ravel(), index[:-1, 1:].ravel(), index[1:, 1:].ravel(), index[1:, :-1].ravel()
            faces = np.concatenate([np.stack([a, d, f], 1), np.stack([a, f, g], 1)])
            shape(b, red, p.reshape(-1, 3), normal, np.tile((1.0, 0, 0), (len(normal), 1)), np.stack([px, py], -1).reshape(-1, 2) * 3, faces if front > 0 else faces[:, ::-1], "violin")
        rim = [(x + 0.02 + k * ww, low + ss * 0.355, zv + 0.018) for k, order in ((1, 1), (-1, -1)) for ss, ww in list(zip(s, w))[::order]]
        tubes(b, red, [(rim + rim[:1], 0.0165)], "violin", 8)
        neck, scroll = low + 0.355, low + 0.355 + 0.235
        b.boxes(red, [((x + 0.02, (neck + scroll) / 2 - 0.02, zv + 0.022), (0.024, 0.23, 0.022))], item="violin", baked=False)
        b.boxes(black, [((x + 0.02, neck - 0.0, zv + 0.052), (0.032, 0.27, 0.008)), ((x + 0.02, low + 0.045, zv + 0.052), (0.036, 0.1, 0.008))], item="violin", baked=False)
        tubes(b, red, [([(x + 0.02, scroll + 0.02 + r * math.sin(a), zv + 0.012 + r * math.cos(a)) for a, r in zip(np.linspace(-1.5, 7.4, 24), np.linspace(0.024, 0.006, 24))], 0.0085)], "violin", 8)
        tubes(b, black, [([(x + 0.02 + d * 0.016, scroll - h, zv + 0.02), (x + 0.02 + d * 0.05, scroll - h, zv + 0.02)], 0.004) for d, h in ((1, 0.01), (-1, 0.025), (1, 0.045), (-1, 0.06))], "violin", 8)
        tubes(b, string, [([(x + 0.02 + d, low + 0.08, zv + 0.06), (x + 0.02 + d, low + 0.15, zv + 0.072), (x + 0.02 + d * 0.6, scroll - 0.02, zv + 0.05)], 0.0009) for d in (-0.012, -0.004, 0.004, 0.012)], "violin", 5)
        b.boxes(plain("bridge", [0.6, 0.46, 0.27], 0.6), [((x + 0.02, low + 0.15, zv + 0.058), (0.042, 0.005, 0.028))], item="violin", baked=False)
        for side in (-1, 1):
            tubes(b, black, [([(x + 0.02 + side * (0.036 + 0.008 * math.sin(t * 2 * math.pi)), low + 0.11 + 0.07 * t, zv + 0.0435) for t in np.linspace(0, 1, 12)], 0.0022)], "violin", 6)

    @staticmethod
    def bench(b, lib, wood, x, z):
        """A long bench with a carpet over its cushion, and a fringe round it."""
        y0, top, half, long = Vault.UP, 0.445, 0.20, 0.47
        b.boxes(wood, [((x, y0 + 0.17, z + s * (long - 0.07)), (2 * half - 0.06, 0.34, 0.05)) for s in (-1, 1)] + [((x, y0 + 0.12, z), (0.04, 0.16, 2 * long - 0.16)), ((x, y0 + 0.345, z), (2 * half - 0.01, 0.03, 2 * long - 0.02))], item="bench", tile=0.8)
        cover = painting(lib, "painted_printed_cotton", model="fabric", roughness=0.95, tint=[0.62, 0.5, 0.42])
        n, m = 13, 25
        u, v = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, m))
        bulge = ((1 - np.abs(u) ** 5) * (1 - np.abs(v) ** 9)) ** 0.5
        p = np.stack([x + u * (half + 0.012), y0 + top - 0.055 + 0.055 * bulge, z + v * (long + 0.012)], -1)
        normal = kit.normalize(np.cross(np.gradient(p, axis=0), np.gradient(p, axis=1)).reshape(-1, 3) + (0, 1e-9, 0))
        index = np.arange(n * m).reshape(m, n)
        a, c, d, f = index[:-1, :-1].ravel(), index[:-1, 1:].ravel(), index[1:, 1:].ravel(), index[1:, :-1].ravel()
        shape(b, cover, p.reshape(-1, 3), normal, np.tile((1.0, 0, 0), (n * m, 1)), np.stack([0.5 + u * 0.16, 0.5 + v * 0.3], -1).reshape(-1, 2), np.concatenate([np.stack([a, f, d], 1), np.stack([a, d, c], 1)]), "bench")
        ring = [(x - half - 0.012, z - long - 0.012), (x + half + 0.012, z - long - 0.012), (x + half + 0.012, z + long + 0.012), (x - half - 0.012, z + long + 0.012)]
        r, threads, edge = random.Random(2), [], y0 + top - 0.055
        for (ax, az), (cx, cz) in zip(ring, ring[1:] + ring[:1]):
            count = int(math.dist((ax, az), (cx, cz)) / 0.0105)
            for k in range(count):
                t = (k + r.uniform(0.2, 0.8)) / count
                px, pz, sway = ax + (cx - ax) * t, az + (cz - az) * t, (r.uniform(-0.006, 0.006), r.uniform(-0.006, 0.006))
                threads.append(([(px, edge, pz), (px + sway[0], edge - 0.05, pz + sway[1]), (px + 1.7 * sway[0], edge - r.uniform(0.085, 0.105), pz + 1.7 * sway[1])], 0.0024))
        tubes(b, plain("fringe", [0.5, 0.38, 0.22], 0.85), threads, "bench", 4)
        tubes(b, plain("fringe", [0.5, 0.38, 0.22], 0.85), [([(px, edge, pz) for px, pz in ring + ring[:1]], 0.009)], "bench", 8)

    @staticmethod
    def organ(b, lib, wood, brass, zc):
        """The console of an organ with two manuals, seen from its end, and the pipes at the wall behind it. He sits at x = 0.5 and plays to +X."""
        y0 = Vault.UP
        ivory, ebony, pale = plain("ivory", [0.74, 0.69, 0.56], 0.28), plain("ebony", [0.02, 0.018, 0.017], 0.28), plain("pale wood", [0.55, 0.45, 0.31], 0.4)
        half = 0.635
        # The body, the slab with the keys on it, and a knee space under it.
        b.boxes(wood, [((1.56, y0 + 0.56, zc), (0.5, 1.12, 2 * half)), ((1.05, y0 + 0.685, zc), (0.42, 0.04, 2 * half)), ((1.14, y0 + 0.75, zc), (0.2, 0.09, 2 * half)), ((1.52, y0 + 1.135, zc), (0.72, 0.035, 2 * half + 0.16))], item="organ", tile=0.9)
        # Both cheeks: straight in front, and then a large bow up to the lid.
        bow = [(1.16 + 0.34 * math.cos(a), y0 + 0.78 + 0.34 * math.sin(a)) for a in np.linspace(math.pi, math.pi / 2, 14)]
        cheek = [(0.95, y0), (1.82, y0), (1.82, y0 + 1.12)] + bow[::-1] + [(0.82, y0 + 0.64), (0.95, y0 + 0.58)]
        for s in (-1, 1):
            slab(b, wood, cheek, zc + s * (half + 0.03), 0.055, "organ")
            b.boxes(pale, [((0.945, y0 + 0.775, zc + s * (half - 0.055)), (0.2, 0.15, 0.1)), ((1.12, y0 + 0.86, zc + s * (half - 0.055)), (0.16, 0.13, 0.1))], item="organ", baked=False)
        # Two rows of keys.
        wide, n = 1.03, 45
        pitch = wide / n
        whites, blacks = [], []
        for x, y in ((0.93, 0.727), (1.095, 0.812)):
            for k in range(n):
                z = zc - wide / 2 + pitch * (k + 0.5)
                whites.append(((x, y0 + y, z), (0.15, 0.024, pitch - 0.0014)))
                if k < n - 1 and k % 7 in (0, 1, 3, 4, 5):
                    blacks.append(((x + 0.028, y0 + y + 0.016, z + pitch / 2), (0.092, 0.018, 0.0115)))
        b.boxes(ivory, whites, item="organ", baked=False), b.boxes(ebony, blacks, item="organ", baked=False)
        # The stops: round knobs on a dark board that is bent like a horseshoe.
        knobs, stems, board = [], [], []
        for row, high in enumerate((0.915, 0.985)):
            for k in range(17):
                t = -1 + 2 * k / 16
                place = (1.245 - 0.075 * t * t, y0 + high + 0.012 * row, zc + t * 0.53)
                knobs.append(place), stems.append(([place, (place[0] + 0.07, place[1], place[2])], 0.006))
        for k in range(20):
            t, t2 = -1 + k / 10, -1 + (k + 1) / 10
            x, x2 = 1.275 - 0.075 * t * t, 1.275 - 0.075 * t2 * t2
            board.append([(x, y0 + 0.855, zc + t * half), (x2, y0 + 0.855, zc + t2 * half), (x2 + 0.03, y0 + 1.06, zc + t2 * half), (x + 0.03, y0 + 1.06, zc + t * half)])
        b.quads({**ebony, "doubleSided": True}, board, item="organ", tile=0.5)
        balls(b, ivory, knobs, 0.0155, "organ", 14, squash=1.0), tubes(b, brass, stems, "organ", 8)
        # The music: a desk that leans back, two sheets in his hand, and a pen with its ink.
        foot, lean, tall = (1.36, y0 + 1.158), 0.34, 0.46
        on = lambda c, out: (foot[0] + c * math.sin(lean) - out * math.cos(lean), foot[1] + c * math.cos(lean) + out * math.sin(lean))
        (ax, ay), (cx, cy) = on(0, 0), on(tall, 0)
        b.quads({**wood, "doubleSided": True}, [[(ax, ay, zc - 0.40), (ax, ay, zc + 0.40), (cx, cy, zc + 0.40), (cx, cy, zc - 0.40)]], item="music desk", tile=0.7)
        tubes(b, wood, [([(*on(0, 0), zc - 0.40), (*on(tall, 0), zc - 0.40), (*on(tall, 0), zc + 0.40), (*on(0, 0), zc + 0.40)], 0.012), ([(*on(0.01, 0.03), zc - 0.40), (*on(0.01, 0.03), zc + 0.40)], 0.012)], "music desk", 8)
        paper = painting(lib, "painted_score", roughness=0.9, doubleSided=True)
        for k, (z, turn) in enumerate(((zc - 0.15, 0.02), (zc + 0.15, -0.03))):
            high, across = 0.385, 0.385 * 0.75
            corners = [(*on(0.02 + d * turn, 0.014 + 0.004 * k), z + s * across / 2) for s, d in ((-1, 1), (1, -1))]
            tops = [(*on(0.02 + high + d * turn, 0.010 + 0.004 * k), z + s * across / 2 + turn * high) for s, d in ((1, -1), (-1, 1))]
            sheet(b, paper, corners + tops, "score", (0, 0, 1, 1) if k == 0 else (0.0, 0.2, 1, 1), casts=False)
        b.turned(plain("ink pot", [0.03, 0.04, 0.05], 0.12), (1.33, y0 + 1.152, zc + 0.52), [(0.03, 0), (0.033, 0.01), (0.03, 0.035), (0.014, 0.045), (0.016, 0.055), (0.011, 0.056), (0.001, 0.045)], sides=22, item="pen", baked=False)
        quill = [(1.33 - 0.20 * t + 0.03 * math.sin(t * 3), y0 + 1.19 + 0.27 * t, zc + 0.52 - 0.03 * t) for t in np.linspace(0, 1, 12)]
        tubes(b, ivory, [(quill, list(np.linspace(0.0028, 0.0012, 12)))], "pen", 7)
        feather = plain("feather", [0.72, 0.69, 0.62], 0.85, doubleSided=True)
        b.quads(feather, [[(quill[k][0], quill[k][1], quill[k][2]), (quill[k + 1][0], quill[k + 1][1], quill[k + 1][2]), (quill[k + 1][0] + s * 0.024 * math.sin((k + 1 - 3) / 8 * math.pi * 0.86 + 0.2), quill[k + 1][1] + 0.022, quill[k + 1][2] + 0.005), (quill[k][0] + s * 0.024 * math.sin((k - 3) / 8 * math.pi * 0.86 + 0.2), quill[k][1] + 0.022, quill[k][2] + 0.005)] for k in range(3, 11) for s in (-1, 1)], item="pen", tile=0.1, baked=False)
        # A candle on the lid, on the side of the camera: the film has its light on his face from here.
        cx, cz = 1.5, zc + 0.44
        b.turned(brass, (cx, y0 + 1.152, cz), [(0.06, 0), (0.062, 0.006), (0.045, 0.012), (0.012, 0.02), (0.01, 0.12), (0.02, 0.13), (0.026, 0.15), (0.012, 0.152)], sides=26, item="organ candle", baked=False)
        b.turned(plain("wax", [0.78, 0.7, 0.54], 0.5), (cx, y0 + 1.30, cz), [(0.011, 0), (0.0115, 0.2), (0.009, 0.208), (0.001, 0.204)], sides=18, item="organ candle", casts=False, baked=False)
        balls(b, glowing("organ flame", [2600, 1150, 300], "organ"), [(cx, y0 + 1.545, cz)], 0.0105, "organ candle", 12, casts=False, squash=2.3)
        # Pedals.
        b.boxes(pale, [((0.98, y0 + 0.07, zc - 0.48 + 0.053 * k), (0.52, 0.03, 0.022)) for k in range(19)], item="organ", baked=False)
        b.boxes(ebony, [((1.06, y0 + 0.1, zc - 0.48 + 0.053 * (k + 0.5)), (0.2, 0.05, 0.02)) for k in range(18) if k % 7 in (0, 1, 3, 4, 5)], item="organ", baked=False)
        b.boxes(wood, [((0.98, y0 + 0.03, zc), (0.56, 0.06, 1.1))], item="organ", tile=0.9)

        # Pipes at the right wall, the tall ones in the middle, on a chest of their own.
        b.boxes(wood, [((2.82, y0 + 0.42, zc), (0.62, 0.84, 2.1)), ((2.82, y0 + 0.86, zc), (0.68, 0.05, 2.16))] + [((2.82, y0 + 1.72, zc + s * 1.0), (0.14, 1.7, 0.1)) for s in (-1, 1)], item="pipes", tile=0.9)
        tin = plain("tin", [0.42, 0.40, 0.37], 0.33, 1.0)
        for row, (x, shorter) in enumerate(((2.68, 0.0), (2.88, 0.18))):
            for k in range(13):
                t = abs(k - 6) / 6
                r, tall = 0.066 - 0.026 * t, 2.18 - 0.95 * t ** 1.3 - shorter * 0.2
                z = zc + (k - 6) * 0.149 + (0.07 if row else 0)
                if abs(z - zc) < 0.95:
                    b.turned(tin, (x, y0 + 0.885, z), [(0.012, 0), (r, 0.2), (r, 0.215), (r * 0.9, 0.222), (r * 0.9, 0.25), (r, 0.262), (r, tall - 0.01), (r * 1.05, tall), (r * 0.9, tall), (r * 0.88, tall - 0.06)], sides=22, item="pipes", baked=False)
        b.boxes(wood, [((2.6, y0 + 1.62, zc), (0.03, 0.06, 2.05))], item="pipes", tile=0.9)

    @staticmethod
    def lamp(b, brass, x, y, z, top):
        """A lamp of pierced metal on a chain."""
        profile = [(0.001, -0.20), (0.012, -0.19), (0.02, -0.165), (0.01, -0.15), (0.05, -0.12), (0.105, -0.05), (0.118, 0.0), (0.105, 0.05), (0.07, 0.085), (0.05, 0.1), (0.055, 0.115), (0.02, 0.15), (0.001, 0.155)]
        b.turned(brass, (x, y, z), profile, sides=36, item="hanging lamp", casts=False, baked=False)
        light = [(x + (r + 0.001) * math.cos(a + 0.13 * k), y + h, z + (r + 0.001) * math.sin(a + 0.13 * k)) for k, (r, h) in enumerate(((0.072, -0.095), (0.093, -0.066), (0.108, -0.04), (0.1155, -0.013), (0.1155, 0.014), (0.108, 0.041), (0.09, 0.063))) for a in np.linspace(0, 2 * math.pi, 25)[:-1]]
        balls(b, glowing("pierced light", [420, 190, 60], "lamp"), light, 0.0068, "hanging lamp", 8, casts=False)
        links = [(x, y + 0.155 + 0.03 * i, z) for i in range(int((top - y - 0.155) / 0.03) + 1)]
        tubes(b, brass, [([p, (p[0], p[1] + 0.03, p[2])], 0.006 if i % 2 else 0.0035) for i, p in enumerate(links)], "hanging lamp", 6)

    @staticmethod
    def candles(b, iron, x, y, z):
        """A stand with seven arms on the chest. Each has a candle, and the candles have burned for different times."""
        r = random.Random(5)
        b.turned(iron, (x, y, z), [(0.11, 0), (0.11, 0.012), (0.05, 0.03), (0.016, 0.06), (0.014, 0.3), (0.03, 0.32), (0.014, 0.35), (0.012, 0.62), (0.024, 0.64), (0.001, 0.66)], sides=26, item="candles")
        cups, arms = [(x, y + 0.66, z)], []
        for k in range(6):
            a, far, high = k * math.pi / 3 + 0.3, 0.2 if k % 2 else 0.26, 0.56 if k % 2 else 0.46
            tip = (x + far * math.cos(a), y + high, z + far * math.sin(a))
            arms.append(([(x + 0.01 * math.cos(a), y + 0.34, z + 0.01 * math.sin(a)), (x + far * 0.45 * math.cos(a), y + 0.30, z + far * 0.45 * math.sin(a)), (x + far * 0.9 * math.cos(a), y + 0.36, z + far * 0.9 * math.sin(a)), tip], 0.0075))
            cups.append(tip)
        tubes(b, iron, arms, "candles", 8, baked=True)
        flames = []
        for cx, cy, cz in cups:
            tall = r.uniform(0.08, 0.19)
            b.turned(iron, (cx, cy, cz), [(0.006, -0.01), (0.03, 0.0), (0.032, 0.008), (0.014, 0.01), (0.014, 0.03), (0.001, 0.03)], sides=18, item="candles", baked=False)
            b.turned(plain("wax", [0.78, 0.7, 0.54], 0.5), (cx, cy + 0.02, cz), [(0.0125, 0), (0.0125, tall), (0.0095, tall + 0.006), (0.001, tall + 0.002)], sides=16, item="candles", casts=False, baked=False)
            flames.append((cx, cy + 0.02 + tall + 0.032, cz))
        balls(b, glowing("candle flames", [2600, 1150, 300], "candles"), flames, 0.0105, "candles", 12, casts=False, squash=2.3)


def sheared(b, material, x, wide, start, end, tall, item, tile=1.0, drop=0.0, jag=None):
    """A beam that climbs: its lower edge runs from one (z, y) to another, and it stands `tall` above that. `jag` breaks its upper end off."""
    (z0, y0), (z1, y1) = start, end
    a, c = x - wide / 2, x + wide / 2
    low, high = ((y0 - drop, z0), (y1 - drop, z1)), ((y0 + tall, z0), (y1 + tall, z1 + (jag or 0.0)))
    p = lambda side, k: [(side, *low[0]), (side, *low[1]), (side, *high[1]), (side, *high[0])][k]
    b.quads(material, [[p(a, 1), p(a, 0), p(a, 3), p(a, 2)], [p(c, 0), p(c, 1), p(c, 2), p(c, 3)], [p(a, 3), p(c, 3), p(c, 2), p(a, 2)], [p(a, 0), p(c, 0), p(c, 3), p(a, 3)], [p(c, 1), p(a, 1), p(a, 2), p(c, 2)]], item=item, tile=tile)


class Castle:
    """The hall of Count Dracula's castle (Dracula, 1931), after the pictures of Renfield's arrival: a broad stair with worn steps between round
    pillars, a web above it as large as a sail, a tall window of leaded glass with bare branches behind it, and the moonlight that it lays in
    stripes on the floor. The side with the door and what lies above six metres are ours: the film shows them painted on glass."""
    name, note, is_exterior = "Castle Dracula, 1931", "A broad stair, a web as large as a sail, and moonlight that comes through a window in stripes.", False
    low, high, centre = [-4.2, 0.2, -5.0], [4.2, 5.2, 5.8], [0.3, 1.6, -0.9]
    facing = 180
    mirror = None
    probes = {"low": [-4.25, 0.3, -5.1], "high": [4.25, 5.1, 3.2], "spacing": 0.95, "rays": 144, "patch": 0.42}
    RISE, RUN, FOOT, COUNT = 0.155, 0.31, -0.55, 9
    TOP = RISE * COUNT
    LEFT, RIGHT = -1.35, 1.95
    step = lambda k, rise=RISE, run=RUN, foot=FOOT: (foot - run * (k + 0.5), rise * (k + 1))  # the middle of a step, counted from 0: z and height
    marks = [mark("moonlight", "At the foot of the stairs, in the moonlight", 0.95, 0.72, 196), mark("foot", "On the lowest step", 0.72, step(0)[0], 190, y=step(0)[1]), mark("stairs", "Half way up the stairs", 0.05, step(4)[0], 16, y=step(4)[1]),
             mark("landing", "Above, before the web", 0.10, -3.72, 10, y=TOP), mark("web", "Behind the web", -0.45, -4.72, 20, y=TOP), mark("climb", "On the stairs, near the top", 0.85, step(6)[0], 196, y=step(6)[1]),
             mark("flight", "On the second stairs, behind the pillar", -2.49, -4.58, 72, y=TOP + 3 * RISE), mark("window", "Below the window", 3.3, -0.5, -100), mark("door", "In the door", -3.55, 0.9, 92), mark("piano", "Beside the broken piano", -1.15, 2.35, 150), mark("middle", "In the middle of the hall", 0.3, 1.9, 180),
             mark("pillar", "Beside the pillar", -2.6, -1.15, 120), mark("chair", "On the high chair", 3.35, 1.25, -118, "sit")]
    # What lies higher than the floor, for feet: the steps, the landing, and the flight behind the pillar.
    treads = ([{"low": [-1.35, round(-0.55 - 0.31 * (k + 1), 3)], "high": [1.95, round(-0.55 - 0.31 * k, 3)], "height": round(0.155 * (k + 1), 3)} for k in range(9)] +
              [{"low": [-4.4, -5.3], "high": [4.4, -3.34], "height": 1.395}] +
              [{"low": [round(-2.04 - 0.30 * k, 3), -5.3], "high": [round(-1.74 - 0.30 * k, 3), -3.86], "height": round(1.395 + 0.155 * (k + 1), 3)} for k in range(8)])
    practicals = [practical("moon", "Moonlight through the window", [8.2, 6.6, -3.1], [-7.3, -6.3, 4.0], (0.16, 0.16), 9500, 7000, 38, shadow=True),
                  practical("sky", "The night behind the glass", [4.1, 3.0, -1.35], [-1, -0.25, 0.1], (2.7, 2.6), 800, 8200, 168, shadow=False),
                  practical("torch", "Candles behind the landing", [-2.9, 3.3, -4.6], [0.5, -0.6, 0.8], (0.3, 0.2), 320, 1950, 176, shadow=False, many=True)]

    def build(self, b, lib):
        x0, x1, z0, z1, h, e = -4.4, 4.4, -5.3, 3.4, 5.6, 0.05
        r = random.Random(1931)
        rough = lib.surface("concrete_wall_008", metallic=0)
        stone = {**rough, **painting(lib, "painted_stone_blocks", roughness=0.95), "tint": [0.66, 0.65, 0.65], "paint": "walls"}
        flags = {**stone, "name": "castle floor", "tint": [0.46, 0.43, 0.40], "paint": "floor", "roughness": 0.9}
        worn = {**rough, "name": "worn steps", "tint": [0.60, 0.57, 0.53], "paint": "trim"}
        trim = {**rough, "name": "dressed stone", "tint": [0.52, 0.50, 0.47], "paint": "trim"}
        wood = lib.surface("dark_wooden_planks", tint=[0.24, 0.17, 0.13], paint="wood", metallic=0, roughness=0.7)
        iron, dark = plain("wrought iron", [0.035, 0.032, 0.03], 0.5, 0.6), plain("dark inside", [0.02, 0.018, 0.017], 0.95)
        rags = lib.surface("velour_velvet", tint=[0.07, 0.065, 0.065], model="fabric", metallic=0, doubleSided=True)
        linen = lib.surface("cotton_jersey", tint=[0.30, 0.28, 0.25], metallic=0, model="fabric", doubleSided=True)
        top, left, right = self.TOP, self.LEFT, self.RIGHT

        # The floor lies under the stairs as well: whoever builds the studio round this hall goes by it.
        b.quads(flags, [[(x0 - e, 0, z1 + e), (x1 + e, 0, z1 + e), (x1 + e, 0, z0 - e), (x0 - e, 0, z0 - e)]], item="floor", tile=2.8)
        wall(b, stone, "z", z0, x0 - e, x1 + e, -e, h + e, (), "walls", 3.0)
        b.quads({**stone, "name": "high dark", "tint": [0.16, 0.16, 0.17]}, [[(x0 - e, h, z0 - e), (x1 + e, h, z0 - e), (x1 + e, h, z1 + e), (x0 - e, h, z1 + e)]], item="ceiling", tile=3.0)
        wall(b, stone, "-z", z1, x0 - e, x1 + e, -e, h + e, (), "wild wall", 3.0, casts=False)

        # Steps, one thing each. Hundreds of years have worn them down, and none of them is quite straight.
        for k in range(self.COUNT):
            z, y = self.FOOT - self.RUN * k, self.RISE * (k + 1)
            deep = (z - (self.FOOT - self.RUN * self.COUNT)) if k < 1 else self.RUN + 0.12
            b.boxes(worn, [(((left + right) / 2, y / 2 - 0.006, z - deep / 2), (right - left, y - 0.012, deep))], item="stairs", tile=1.3)
            nose, cut = [], sorted(r.uniform(left + 0.3, right - 0.3) for _ in range(3))
            for a, c in zip([left, *cut], [*cut, right]):
                nose.append((((a + c) / 2, y - 0.022 + r.uniform(-0.006, 0.0), z + 0.012 + r.uniform(-0.012, 0.008) - 0.16), (c - a - 0.006, 0.044, 0.36), r.uniform(-0.5, 0.5)))
            b.boxes(worn, nose, item="stairs", tile=1.1)
        # The landing goes through behind the pillars to both walls.
        end = self.FOOT - self.RUN * self.COUNT
        b.boxes(worn, [(((x0 + x1) / 2, top / 2, (end + z0 - 0.05) / 2), (x1 - x0 + 2 * e, top, end - z0 + 0.05))], item="landing", tile=1.6)
        for a, c in ((x0, left), (right, x1)):
            wall(b, stone, "z", end + 0.012, a - e, c, -e, top, (), "landing", 3.0)
        # A second flight, which goes up to the left behind the pillar and ends in the dark.
        for k in range(8):
            x = -1.75 - 0.30 * k
            b.boxes(worn, [((x - 0.16, top + self.RISE * (k + 1) / 2, z0 + 0.72), (0.34, self.RISE * (k + 1), 1.44))], item="second stairs", tile=1.2)

        # Round pillars of large drums, with a foot and a neck. The moon draws the lead of the window on them.
        drum = [(0.0, 0.0)]
        for px, pz, foot, radius in ((-1.95, -3.02, 0.0, 0.40), (2.62, -3.05, 0.0, 0.40), (-1.95, -5.15, top, 0.34), (2.62, -5.15, top, 0.34)):
            tall = h - foot
            shaft = [(radius + 0.16, 0.0), (radius + 0.16, 0.16), (radius + 0.10, 0.20), (radius + 0.09, 0.27), (radius + 0.02, 0.33)]
            y = 0.33
            while y < tall - 1.2:
                shaft += [(radius, y + 0.012), (radius, min(y + 0.62, tall - 0.95) - 0.008), (radius - 0.008, min(y + 0.62, tall - 0.95))]
                y += 0.62
            shaft += [(radius, tall - 0.90), (radius + 0.05, tall - 0.86), (radius + 0.05, tall - 0.80), (radius, tall - 0.76), (radius + 0.03, tall - 0.62), (radius + 0.16, tall - 0.34), (radius + 0.20, tall - 0.32), (radius + 0.20, tall - 0.02)]
            b.turned({**stone, "name": "pillar", "tint": [0.74, 0.72, 0.69]}, (px, foot, pz), shaft, sides=44, item="pillars")
        # Pointed arches from pillar to pillar, high up.
        for m, wide in ((0.335, 3.75), (-3.45, 2.2), (3.72, 1.6)):
            curve = [(d, y) for d, y in pointed(wide, 4.1, 1.15)]
            line = [(m - d, y, -3.02) for d, y in curve] + [(m + d, y, -3.02) for d, y in curve[::-1][1:]]
            tubes(b, trim, [(line, 0.13)], "arches", 10, baked=True)
        # Bundles of thin columns along the walls.
        for x, z in ((x0 + 0.06, -1.9), (x0 + 0.06, 2.6), (x1 - 0.06, -3.05), (x1 - 0.06, 0.62), (x1 - 0.06, 2.75)):
            b.turned(trim, (x, 0, z), [(0.24, 0), (0.24, 0.3), (0.17, 0.4), (0.17, h - 0.1)], sides=26, item="half columns")
            for s in (-1, 1):
                b.turned(trim, (x, 0, z + s * 0.24), [(0.15, 0), (0.15, 0.26), (0.085, 0.36), (0.085, h - 0.1)], sides=18, item="half columns")

        # The broken parapets. On the left there are still balusters under it, on the right only the slope is left.
        up = lambda z: (self.FOOT - z) / self.RUN * self.RISE
        for z_a, z_b in ((-0.62, -1.62), (-2.25, -3.30)):
            sheared(b, trim, left - 0.16, 0.30, (z_a, up(z_a) + 0.66), (z_b, up(z_b) + 0.66), 0.15, "parapet", 1.1)
            sheared(b, trim, left - 0.16, 0.26, (z_a, up(z_a)), (z_b, up(z_b)), 0.10, "parapet", 1.1, drop=0.3)
            for z in np.linspace(z_a - 0.16, z_b + 0.16, 4):
                b.turned(trim, (left - 0.16, up(z) + 0.08, z), [(0.075, 0), (0.075, 0.05), (0.045, 0.09), (0.085, 0.22), (0.06, 0.36), (0.04, 0.45), (0.07, 0.53), (0.075, 0.62)], sides=16, item="balusters")
        b.boxes(trim, [((left - 0.16, 0.56, -0.48), (0.42, 1.12, 0.36)), ((left - 0.16, 1.16, -0.48), (0.50, 0.09, 0.44))], item="parapet", tile=1.1)
        sheared(b, trim, right + 0.19, 0.38, (-0.50, 0.10), (end, top + 0.10), 0.34, "parapet", 1.1, drop=0.45)
        # What has fallen from it lies at its foot.
        for k, (x, z, size) in enumerate(((-1.95, -0.05, 0.42), (-1.62, 0.18, 0.28), (-2.25, 0.25, 0.24), (-1.98, 0.42, 0.16), (-1.38, 0.08, 0.17), (-2.45, -0.25, 0.30), (2.55, 0.0, 0.26), (2.75, 0.3, 0.17), (2.35, 0.25, 0.12))):
            b.boxes(trim, [((x, size * 0.28, z), (size, size * 0.66, size * 0.8), r.uniform(0, 90), r.uniform(-22, 22))], item="rubble", tile=0.7)
        for _ in range(26):
            x, z = r.uniform(-3.9, 3.9), r.uniform(0.9, 3.0)
            size = r.uniform(0.035, 0.10)
            if abs(x - 0.6) > 0.75 or z > 2.5:
                b.boxes(trim, [((x, size * 0.18, z), (size, size * 0.5, size * 0.8), r.uniform(0, 90), r.uniform(-9, 9))], item="pebbles", tile=0.5)

        self.window(b, stone, trim, iron, x1, z0, z1, h)
        self.door(b, lib, stone, trim, wood, iron, x0, z0, z1, h)
        self.web(b, top)
        self.furniture(b, lib, wood, iron, linen)
        # Cloth that hangs in rags behind the second flight and beside the window.
        drape(b, rags, (-4.3, h - 0.1, z0 + 0.1), (2.2, 0, 0), (0, -2.2, 0), 60, 12, lambda u, v: 0.06 * math.sin(u * 62) * (0.4 + 0.6 * v) + 0.03 * math.sin(u * 23), "rags", 0.9)
        drape(b, rags, (2.95, h - 0.1, z0 + 0.1), (1.3, 0, 0), (0, -3.9, 0), 40, 14, lambda u, v: 0.06 * math.sin(u * 40) * (0.4 + 0.6 * v) + 0.03 * math.sin(u * 13), "rags", 0.9)
        # The candles behind the pillar, on a bracket of iron.
        place, flames = (-2.9, 3.18, z0 + 0.30), []
        tubes(b, iron, [([(place[0], place[1] - 0.05, z0), (place[0], place[1] - 0.05, place[2])], 0.016), ([(place[0] - 0.2, place[1], place[2]), (place[0] + 0.2, place[1], place[2])], 0.013)], "candles", 8)
        for dx, tall in ((-0.19, 0.17), (0.0, 0.21), (0.19, 0.12)):
            b.turned(iron, (place[0] + dx, place[1], place[2]), [(0.006, 0), (0.03, 0.012), (0.032, 0.016), (0.014, 0.018)], sides=16, item="candles", baked=False)
            b.turned(plain("tallow", [0.72, 0.66, 0.52], 0.5), (place[0] + dx, place[1] + 0.014, place[2]), [(0.0125, 0), (0.0125, tall), (0.006, tall + 0.002), (0.001, tall)], sides=14, item="candles", baked=False)
            flames.append((place[0] + dx, place[1] + tall + 0.04, place[2]))
        balls(b, glowing("candle flames", [2600, 1150, 300], "torch"), flames, 0.0105, "candles", 12, casts=False, squash=2.3)

    @staticmethod
    def window(b, stone, trim, iron, x1, z0, z1, h):
        """Three tall lights of leaded glass side by side, the night behind them, and the branches of a dead tree."""
        e, sill, spring, rise = 0.05, 1.42, 3.75, 0.72
        lights = [(-2.32, 0.78), (-1.38, 0.78), (-0.44, 0.78)]
        wall(b, stone, "-x", x1, z0 - e, z1 + e, -e, sill, (), "walls", 3.0)
        arcade(b, stone, trim, "-x", x1, z0 - e, z1 + e, h + e, [(m, w, spring, rise, 0.34, None) for m, w in lights], tile=3.0, base=sill)
        b.boxes(trim, [((x1 - 0.07, sill - 0.05, -1.38), (0.26, 0.10, 3.1))], item="window sill", tile=1.0)
        lead, glass = [], []
        for m, w in lights:
            half = pointed(w, spring, rise)
            curve = [(m - d, y) for d, y in half] + [(m + d, y) for d, y in half[::-1][1:]]
            # Mouldings round every light.
            tubes(b, trim, [([(x1 - 0.01, sill, m - w / 2 - 0.03)] + [(x1 - 0.01, y, m + (a - m) * (1 + 0.06 / w)) for a, y in curve] + [(x1 - 0.01, sill, m + w / 2 + 0.03)], 0.045)], "window frame", 8, baked=True)
            x = x1 + 0.16
            b.boxes(trim, [((x, (sill + spring + 0.5) / 2, m), (0.075, spring + 0.5 - sill, 0.065))], item="window frame", tile=0.8)
            for k in range(6):
                y = sill + 0.44 * (k + 1)
                wide = w if y < spring else 2 * np.interp(y, [q for _, q in half], [d for d, _ in half])
                lead.append(([(x, y, m - wide / 2), (x, y, m + wide / 2)], 0.017))
            for s in (-0.25, 0.25):
                d = abs(s) * w
                lead.append(([(x, sill, m + s * w), (x, float(np.interp(-d, [-q for q, _ in half], [y for _, y in half])), m + s * w)], 0.011))
        tubes(b, iron, lead, "window frame", 6, baked=False)
        # The night, lit a little, as the lamp behind a painted sky does it. The moonlight comes through it.
        night = {**glowing("night sky", [1.5, 2.0, 2.9], "sky")}
        b.quads(night, [[(x1 + 1.0, 0.9, 1.0), (x1 + 1.0, 0.9, -4.2), (x1 + 1.0, h, -4.2), (x1 + 1.0, h, 1.0)][::-1]], item="night", tile=0, casts=False, baked=False)
        r, branches = random.Random(12), []

        def grow(at, way, long, thick, level):
            points = [at]
            for _ in range(4):
                way = way + np.array((r.uniform(-0.10, 0.10), r.uniform(-0.28, 0.28), r.uniform(-0.28, 0.28)))
                way /= np.linalg.norm(way)
                points.append(points[-1] + way * long / 4)
            branches.append(([tuple(q) for q in points], [thick * (1 - 0.14 * k) for k in range(5)]))
            if level:
                for k in range(3):
                    grow(points[2 + k % 3], way + np.array((0, r.uniform(-0.9, 0.9), r.uniform(-0.9, 0.9))), long * r.uniform(0.5, 0.72), thick * 0.5, level - 1)

        grow(np.array((x1 + 0.55, 0.6, 0.6)), np.array((0.0, 0.85, -0.55)), 2.3, 0.055, 3)
        grow(np.array((x1 + 0.62, 0.8, -3.6)), np.array((0.0, 0.8, 0.6)), 2.1, 0.045, 3)
        tubes(b, plain("dead wood", [0.05, 0.045, 0.04], 0.9), branches, "branches", 6)

    @staticmethod
    def door(b, lib, stone, trim, wood, iron, x0, z0, z1, h):
        """The way in, on the left: a pointed arch with two leaves of oak."""
        e, m, wide, spring, rise = 0.05, 0.9, 1.5, 1.75, 0.85
        arcade(b, stone, trim, "x", x0, z0 - e, z1 + e, h + e, [(m, wide, spring, rise, 0.45, plain("dark inside", [0.02, 0.018, 0.017], 0.95))], tile=3.0, base=-e)
        half = pointed(wide, spring, rise)
        curve = [(m - d, y) for d, y in half] + [(m + d, y) for d, y in half[::-1][1:]]
        tubes(b, trim, [([(x0 + 0.01, 0, m - wide / 2 - 0.06)] + [(x0 + 0.01, y, m + (a - m) * (1 + 0.12 / wide)) for a, y in curve] + [(x0 + 0.01, 0, m + wide / 2 + 0.06)], 0.085)], "door arch", 10, baked=True)
        x = x0 - 0.30
        planks, bands = [], []
        for k in range(8):
            z = m - wide / 2 + wide / 8 * (k + 0.5)
            tall = float(np.interp(-min(abs(z - m) + wide / 16, wide / 2), [-d for d, _ in half], [y for _, y in half]))
            planks.append(((x, tall / 2, z), (0.06, tall, wide / 8 - 0.008)))
        b.boxes(wood, planks, item="door", tile=0.9)
        for y in (0.45, 1.25, 1.85):
            bands += [((x + 0.036, y, m + s * wide / 4), (0.012, 0.055, wide / 2 - 0.08)) for s in (-1, 1)]
        b.boxes(iron, bands, item="door", baked=False), balls(b, iron, [(x + 0.05, 1.12, m + s * 0.09) for s in (-1, 1)], 0.032, "door", 14)
        tubes(b, iron, [([(x + 0.06, 1.12 + 0.075 * math.cos(a) - 0.075, m + s * 0.09 + 0.075 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)], 0.008) for s in (-1, 1)], "door", 6)

    @staticmethod
    def web(b, top):
        """A web between the pillars, as large as a sail. It hangs across the landing, and the Count is suddenly on the other side of it."""
        r, threads = random.Random(8), []
        z, hub = -4.28, np.array((0.25, top + 1.95))
        corners = [(-1.55, top + 0.06), (-1.60, top + 0.9), (-1.60, top + 1.9), (-1.55, top + 2.9), (-1.0, top + 3.6), (-0.1, top + 3.95), (0.8, top + 3.85), (1.7, top + 3.4), (2.22, top + 2.6), (2.25, top + 1.7), (2.24, top + 0.8), (2.1, top + 0.05), (1.2, top + 0.02), (-0.5, top + 0.02)]
        deep = lambda p: z + 0.16 * math.sin(p[0] * 2.1) + 0.10 * math.sin(p[1] * 1.7)

        def thread(p, q, sag, thick, n=7):
            points = []
            for t in np.linspace(0, 1, n):
                at = np.array(p) * (1 - t) + np.array(q) * t
                points.append((at[0], at[1] - sag * 4 * t * (1 - t), deep(at)))
            threads.append((points, thick))

        rays = []
        for cx, cy in corners:
            c = np.array((cx, cy)) + (r.uniform(-0.08, 0.08), r.uniform(-0.05, 0.05))
            rays.append(c), thread(hub, c, 0.03, [float(q) for q in np.linspace(0.0009, r.uniform(0.0018, 0.0030), 9)], 9)
        # Round and round, sagging from ray to ray. Whole pieces of it are missing.
        for ring in range(1, 19):
            share = (ring / 19) ** 0.9
            for p, q in zip(rays, rays[1:] + rays[:1]):
                if r.random() < 0.16 + 0.2 * (ring > 12):
                    continue
                s0, s1 = share * r.uniform(0.95, 1.05), share * r.uniform(0.95, 1.05)
                a, c = hub + (p - hub) * s0, hub + (q - hub) * s1
                thread(a, c, 0.06 * float(np.linalg.norm(a - c)), r.uniform(0.0008, 0.0016), 6)
        # Threads that somebody has walked through, and that have caught the dust of years.
        for _ in range(70):
            p = hub + (r.uniform(-1.8, 1.9), r.uniform(-1.9, 1.9))
            a, long = r.uniform(0, 2 * math.pi), r.uniform(0.3, 1.2)
            thread(p, p + np.array((math.cos(a), math.sin(a))) * long, r.uniform(-0.05, 0.16), r.uniform(0.0008, 0.0028), 6)
        silk = plain("cobweb", [0.58, 0.58, 0.56], 0.75)
        tubes(b, silk, threads, "web", 4, casts=False)
        # And she who made it, with her head down, as they all sit. A large one: the film has her run up a wall, and one sees every leg.
        body, (cx, cy) = plain("spider", [0.045, 0.036, 0.030], 0.55), hub
        cz = deep(hub) + 0.020
        balls(b, body, [(cx, cy + 0.016, cz + 0.006)], 0.019, "spider", 20, squash=1.35, casts=False), balls(b, body, [(cx, cy - 0.021, cz + 0.002)], 0.0115, "spider", 16, squash=1.2, casts=False)
        legs = []
        for s in (-1, 1):
            for way, long, up in ((68, 0.088, 0.9), (26, 0.066, 1.0), (-14, 0.064, 1.0), (-60, 0.086, 0.9)):
                a = math.radians(-way)
                dx, dy = s * math.cos(a), math.sin(a)
                foot = (cx + dx * long, cy - 0.016 + dy * long)
                legs.append(([(cx + dx * 0.008, cy - 0.018 + dy * 0.006, cz), (cx + dx * long * 0.34, cy - 0.016 + dy * long * 0.34, cz + 0.021 * up), (cx + dx * long * 0.74, cy - 0.016 + dy * long * 0.74, cz + 0.008), (*foot, deep(foot))], [0.0027, 0.0023, 0.0016, 0.0009]))
        tubes(b, body, legs, "spider", 7, casts=False)
        # Smaller ones, in the corners of the parapet, over the piano and at the window.
        small = []
        for (ax, ay, az), (cx, cy, cz), (dx, dy, dz) in (((-1.5, 0.95, -0.66), (-1.95, 2.5, -2.66), (-1.5, 2.0, -2.9)), ((4.3, 1.5, 0.3), (4.3, 3.2, 0.5), (3.6, 1.0, 0.9)), ((-2.35, 1.02, 1.55), (-1.45, 0.75, 1.9), (-2.1, 0.1, 2.5))):
            a, c, d = (np.array(q, float) for q in ((ax, ay, az), (cx, cy, cz), (dx, dy, dz)))
            for k in range(1, 13):
                t = k / 13
                p, q = a + (c - a) * t, a + (d - a) * t
                small.append(([tuple(p), tuple((p + q) / 2 - (0, 0.07 * t, 0)), tuple(q)], r.uniform(0.0008, 0.0016)))
            for t in (0, 0.3, 0.6, 1.0):
                small.append(([tuple(a), tuple(c + (d - c) * t)], 0.0015))
        tubes(b, silk, small, "small webs", 4, casts=False)

    @staticmethod
    def furniture(b, lib, wood, iron, linen):
        """What is left of better times: a square piano on three legs, a table under a cloth, and a chair with a high back."""
        # The piano has gone down on the corner where a leg is missing.
        x, z, yaw, tip = -1.95, 1.95, 24, 11
        a, c = math.radians(yaw), math.radians(tip)

        def at(dx, dy, dz):
            px, py = dx * math.cos(c) - dy * math.sin(c), dx * math.sin(c) + dy * math.cos(c)
            return (x + px * math.cos(a) + dz * math.sin(a), 0.42 + py, z - px * math.sin(a) + dz * math.cos(a))

        def board(material, middle, size, item="broken piano", tile=0.8, tilt=0.0):
            """A board of the piano, which leans as the piano does."""
            hx, hy, hz = (q / 2 for q in size)
            def corner(sx, sy, sz):
                return at(middle[0] + sx * hx, middle[1] + sy * hy * math.cos(tilt) - sz * hz * math.sin(tilt), middle[2] + sz * hz * math.cos(tilt) + sy * hy * math.sin(tilt))
            f = [[(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)], [(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)], [(1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)], [(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)], [(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)], [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)]]
            b.quads(material, [[corner(*q) for q in face] for face in f], item=item, tile=tile)

        board(wood, (0, 0.16, 0), (1.15, 0.26, 0.60)), board(wood, (0, 0.50, -0.29), (1.15, 0.03, 0.62), tilt=1.05)
        board(plain("old ivory", [0.62, 0.57, 0.45], 0.4), (0.02, 0.19, 0.375), (0.92, 0.03, 0.14)), board(wood, (0, 0.10, 0.38), (1.15, 0.10, 0.17))
        board(plain("ebony", [0.02, 0.018, 0.017], 0.35), (0.02, 0.212, 0.35), (0.90, 0.014, 0.085))
        for dx, dz in ((0.48, 0.22), (0.48, -0.22), (-0.2, -0.22)):
            foot = at(dx, 0.04, dz)
            b.turned(wood, (foot[0], 0, foot[2]), [(0.03, 0), (0.035, 0.03), (0.022, 0.07), (0.045, foot[1] * 0.55), (0.05, foot[1] + 0.02)], sides=18, item="broken piano")
        # The table, and the cloth that has been on it since nobody knows when.
        tx, tz, high, wide, deep = 2.9, 2.3, 0.78, 1.25, 0.8
        b.boxes(wood, [((tx, high - 0.03, tz), (wide, 0.06, deep))] + [((tx + sx * (wide / 2 - 0.08), high / 2 - 0.03, tz + sz * (deep / 2 - 0.08)), (0.08, high - 0.06, 0.08)) for sx in (-1, 1) for sz in (-1, 1)], item="table", tile=0.9)
        b.quads(linen, [[(tx - wide / 2 - 0.02, high + 0.005, tz + deep / 2 + 0.02), (tx + wide / 2 + 0.02, high + 0.005, tz + deep / 2 + 0.02), (tx + wide / 2 + 0.02, high + 0.005, tz - deep / 2 - 0.02), (tx - wide / 2 - 0.02, high + 0.005, tz - deep / 2 - 0.02)]], item="table cloth", tile=0.5)
        drape(b, linen, (tx - wide / 2 - 0.02, high + 0.004, tz - deep / 2 - 0.022), (wide + 0.04, 0, 0), (0, -0.52, 0), 36, 8, lambda u, v: -0.022 * v * (1 + math.sin(u * 40)), "table cloth", 0.5)
        drape(b, linen, (tx - wide / 2 - 0.022, high + 0.004, tz + deep / 2 + 0.02), (0, 0, -deep - 0.04), (0, -0.46, 0), 26, 8, lambda u, v: -0.022 * v * (1 + math.sin(u * 27)), "table cloth", 0.5)
        b.turned(iron, (tx - 0.3, high + 0.006, tz - 0.1), [(0.06, 0), (0.05, 0.02), (0.014, 0.04), (0.012, 0.16), (0.035, 0.19), (0.016, 0.2), (0.001, 0.2)], sides=20, item="candlestick", baked=False)
        # The chair: a straight high back between two posts.
        cx, cz, turn = 3.35, 1.25, -118
        k = math.radians(turn)
        here = lambda dx, y, dz: (cx + dx * math.cos(k) + dz * math.sin(k), y, cz - dx * math.sin(k) + dz * math.cos(k))
        b.boxes(wood, [(here(0, 0.43, 0), (0.56, 0.06, 0.52), turn), (here(0, 0.95, -0.25), (0.46, 0.84, 0.035), turn)] + [(here(sx * 0.25, 0.72, -0.25), (0.06, 1.44, 0.06), turn) for sx in (-1, 1)] +
                [(here(sx * 0.25, 0.34, 0.23), (0.06, 0.68, 0.06), turn) for sx in (-1, 1)] + [(here(sx * 0.25, 0.68, 0.0), (0.07, 0.04, 0.52), turn) for sx in (-1, 1)] + [(here(0, 0.14, sz * 0.23), (0.46, 0.05, 0.04), turn) for sz in (-1, 1)], item="high chair", tile=0.7)
        balls(b, wood, [here(sx * 0.25, 1.49, -0.25) for sx in (-1, 1)], 0.045, "high chair", 14, baked=True)


ALL = {"bureau": Bureau(), "cinema": Cinema(), "parlour": Parlour(), "vault": Vault(), "castle": Castle()}
