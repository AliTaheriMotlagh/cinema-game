"""Rooms in which real films were shot, built after their own pictures.

Same rules as in places.py: game coordinates, metres, Y up, and the camera usually looks towards -Z.
"""
import math
import random

import numpy as np

from places import RIGHT, along_walls, balls, hang_view, picture, place_on, plain, painting, shape, sheet, studio_room, tubes  # noqa: F401
from set_layouts import BACKINGS, glowing, mark, practical
import stagekit as kit

BACKINGS |= {
    "bureau": {"name": "street", "item": "street", "glow": 26, "isCut": True, "replaces": [], "corners": [(9.0, -5.0, -11), (9.0, -5.0, 11), (9.0, 7.0, 11), (9.0, 7.0, -11)]},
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


def slat_chair(b, material, x, z, yaw, item="chairs"):
    """A plain chair with a straight rail and slats that open like a fan, as offices had them about 1930."""
    a = math.radians(yaw)

    def at(dx, y, dz):
        return (x + dx * math.cos(a) + dz * math.sin(a), y, z - dx * math.sin(a) + dz * math.cos(a))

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
             mark("beside", "Beside the wall", 0.3, -1.62, -80), mark("door", "At the door", 0.86, 1.35, -140), mark("front", "In front of the table", 0.1, 0.45, 180), mark("window", "At the window", 0.86, 0.3, 140),
             mark("typist", "At the typewriter", -1.87, -0.72, 180, "sit"), mark("centre", "Centre of the room", -0.5, 0.95, 0)]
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


ALL = {"bureau": Bureau()}
