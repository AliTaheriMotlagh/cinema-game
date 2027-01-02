"""Streets in which real films were shot, built after their own pictures.

Same rules as in places.py: game coordinates, metres, Y up, and the camera usually looks towards -Z.
"""
import math
import random

import numpy as np

from places import hang_view, letters, plain, shape, tubes, wall
from set_layouts import BACKINGS, glowing, mark, practical
import stagekit as kit

BACKINGS |= {
    # The other side of the street. Its pavement meets ours for an eye that stands in front of the shop.
    "florist": {"name": "shops", "item": "street", "glow": 24, "replaces": [], "corners": [(11, -3.5, 10.4), (-11, -3.5, 10.4), (-11, 7.5, 10.4), (11, 7.5, 10.4)]},
}


def petals(b, material, heads, item, count=90, wide=0.24, closed=0.55, reach=1.9, casts=True):
    """Heads of flowers in one piece, each given as (middle, radius, the way it looks). The petals sit on a ball like the seeds of a sunflower,
    and bend over it: many narrow ones make a chrysanthemum, a few wide ones make a rose."""
    out, n = [[] for _ in range(5)], 0
    golden = math.pi * (3 - math.sqrt(5))
    for k, (middle, radius, way) in enumerate(heads):
        r = random.Random(k * 7 + count)
        way = np.asarray(way, float) / np.linalg.norm(way)
        side = np.cross(way, (0.31, 0.9, 0.3) if abs(way[1]) < 0.9 else (1, 0, 0))
        side /= np.linalg.norm(side)
        other = np.cross(way, side)
        for i in range(count):
            share = (i + 0.5) / count
            polar, turn = reach * math.sqrt(share) + r.uniform(-0.05, 0.05), i * golden + r.uniform(-0.1, 0.1)
            round_ = math.cos(turn) * side + math.sin(turn) * other
            up = math.cos(polar) * way + math.sin(polar) * round_
            down = -math.sin(polar) * way + math.cos(polar) * round_
            across = np.cross(up, down)
            long = radius * (0.86 + 0.14 * share) * r.uniform(0.93, 1.06)
            width = radius * wide * (0.55 + 0.6 * share)
            # Out of the middle, over the shoulder, and back to it with the tip.
            way_out = [up * long * 0.35, up * long * 0.86 + down * long * 0.10, up * long * (1.0 - closed * 0.12) - down * long * closed * 0.42]
            sizes = (0.45, 1.0, 0.42)
            rows = [(p + s * across * width * w / 2) for p, w in zip(way_out, sizes) for s in (-1, 1)]
            lean = kit.normalize(np.stack([up * 0.8 + down * 0.5 + s * across * 0.5 for _ in range(3) for s in (-1, 1)]))
            out[0].append(np.stack(rows) + np.asarray(middle, float)), out[1].append(lean), out[2].append(np.repeat(across[None], 6, 0))
            out[3].append(np.array([[0, 1], [1, 1], [0, 0.5], [1, 0.5], [0, 0], [1, 0]], float))
            out[4].append(np.array([[0, 1, 3], [0, 3, 2], [2, 3, 5], [2, 5, 4]]) + n)
            n += 6
    shape(b, {**material, "doubleSided": True}, *(np.concatenate(v) for v in out), item, casts, False)


def leaves(b, material, spots, item, casts=True):
    """Leaves with a fold down the middle, each given as (foot, tip, width)."""
    out, n = [[] for _ in range(5)], 0
    for foot, tip, width in spots:
        foot, tip = np.asarray(foot, float), np.asarray(tip, float)
        along = tip - foot
        across = np.cross(along, (0, 1, 0) if abs(along[1]) < 0.95 * np.linalg.norm(along) else (1, 0, 0))
        across /= np.linalg.norm(across)
        up = np.cross(across, along)
        up /= np.linalg.norm(up)
        if up[1] < 0:
            up = -up
        half = width / 2
        ring = [foot, foot + along * 0.45 + across * half + up * half * 0.5, foot + along * 0.5, foot + along * 0.45 - across * half + up * half * 0.5, tip - up * width * 0.3]
        out[0].append(np.stack(ring)), out[1].append(kit.normalize(np.stack([up, up - across * 0.5, up, up + across * 0.5, up])))
        out[2].append(np.repeat((along / np.linalg.norm(along))[None], 5, 0)), out[3].append(np.array([[0.5, 1], [1, 0.5], [0.5, 0.5], [0, 0.5], [0.5, 0]], float))
        out[4].append(np.array([[0, 1, 2], [1, 4, 2], [0, 2, 3], [2, 4, 3]]) + n)
        n += 5
    shape(b, {**material, "doubleSided": True}, *(np.concatenate(v) for v in out), item, casts, False)


def bunch(r, x, y, z, heads, spread, tall, radius):
    """Stems that open like a fan out of a pot. Gives the heads, the stems and the leaves."""
    tops, stems, green = [], [], []
    for i in range(heads):
        turn, out = i * 2.399 + r.uniform(-0.3, 0.3), spread * math.sqrt((i + 0.5) / heads)
        dx, dz = out * math.cos(turn), out * math.sin(turn)
        top = (x + dx, y + tall * (1.0 - 0.28 * (out / max(spread, 1e-3)) ** 2) + r.uniform(-0.02, 0.02), z + dz)
        foot = (x + dx * 0.18, y, z + dz * 0.18)
        bend = tuple((a * 0.45 + c * 0.55) + d for a, c, d in zip(foot, top, (-dx * 0.12, 0.02, -dz * 0.12)))
        stems.append(([foot, bend, top], 0.0032))
        tops.append((top, radius * r.uniform(0.86, 1.1), (dx * 1.6 + 0.02, 0.75, dz * 1.6 + 0.12)))
        for k in range(3):
            share, way = r.uniform(0.35, 0.86), r.uniform(0, 6.28)
            at = tuple(a + (c - a) * share for a, c in zip(foot, top))
            long = radius * r.uniform(1.1, 1.7)
            green.append((at, (at[0] + math.cos(way) * long, at[1] + long * 0.35, at[2] + math.sin(way) * long), long * 0.5))
    return tops, stems, green


def front(b, stone, trim, paint, dark, glass, x0, x1, z, side, h, columns, shop=True, item="houses", awning=None, sills=(4.1, 7.1)):
    """A house on the other side or further down the street: a shop below, windows above, a cornice. Nobody comes near it."""
    turned = {"z": lambda a, y, d: (a, y, z + d), "-z": lambda a, y, d: (a, y, z - d), "x": lambda a, y, d: (z + d, y, a), "-x": lambda a, y, d: (z - d, y, a)}[side]
    flat = side in ("z", "-z")

    def box(a, y, d, wide, tall, deep):
        return (turned(a, y, d), (wide, tall, deep) if flat else (deep, tall, wide))

    step, holes, frames, panes = (x1 - x0) / columns, [], [], []
    for y in sills:
        if y + 1.7 > h - 0.6:
            continue
        for k in range(columns):
            m = x0 + step * (k + 0.5)
            panes.append(box(m, y + 0.85, 0.01, 1.0, 1.7, 0.02))
            frames += [box(m, y - 0.05, 0.07, 1.26, 0.09, 0.14), box(m, y + 1.76, 0.04, 1.2, 0.12, 0.08), box(m, y + 0.85, 0.025, 0.05, 1.7, 0.03), box(m, y + 0.85, 0.025, 1.0, 0.05, 0.03)]
    wall(b, stone, side, z, x0, x1, 0, h, holes, item, 2.4)
    b.boxes(dark, panes, item=item, baked=False, casts=False)
    b.boxes(trim, frames + [box((x0 + x1) / 2, h - 0.12, 0.16, x1 - x0 + 0.1, 0.24, 0.34), box((x0 + x1) / 2, h - 0.36, 0.07, x1 - x0, 0.16, 0.16), box((x0 + x1) / 2, 3.62, 0.08, x1 - x0, 0.14, 0.18)], item=item, tile=1.2)
    if shop:
        wide = x1 - x0 - 0.7
        b.boxes(glass, [box((x0 + x1) / 2, 1.62, 0.04, wide, 2.1, 0.02)], item=item, baked=False, casts=False)
        b.boxes(paint, [box((x0 + x1) / 2, 0.28, 0.06, wide, 0.56, 0.1), box((x0 + x1) / 2, 3.1, 0.08, wide + 0.3, 0.62, 0.14)] + [box(x0 + 0.35 + wide * k / 4, 1.6, 0.07, 0.1, 2.3, 0.1) for k in range(5)], item=item, tile=1.0)
        if awning:
            a, c = x0 + 0.5, x1 - 0.5
            quad = [turned(a, 2.55, 1.35), turned(c, 2.55, 1.35), turned(c, 3.35, 0.14), turned(a, 3.35, 0.14)]
            lip = [turned(a, 2.33, 1.36), turned(c, 2.33, 1.36), turned(c, 2.55, 1.35), turned(a, 2.55, 1.35)]
            if side in ("-z", "x"):
                quad, lip = [quad[1], quad[0], quad[3], quad[2]], [lip[1], lip[0], lip[3], lip[2]]
            b.quads({**awning, "doubleSided": True}, [quad, lip], item=item, tile=0.9)


class Florist:
    """The corner at which City Lights (1931) ends: a flower shop with a large window, a door beside it in which she stands, the corner of the house
    round which he comes, and a street full of sun. After the pictures of the film. What the film never shows, like the houses further down, is ours."""
    name, note, is_exterior = "The corner with the flower shop, 1931", "A window full of white flowers, a door beside it, and the sun on a pavement where everybody passes.", True
    low, high, centre = [-5.6, 0.2, -2.25], [6.6, 6.4, 9.4], [0.2, 1.6, -0.9]
    mirror = None
    # Chaplin shot this in September. In the afternoon the sun stands over the street in front of the shop. It reaches both of their faces, and it is low enough to get under the brim of a hat.
    facing, sun = 67, {"latitude": 34, "dayOfYear": 263}
    probes = {"low": [-5.4, 0.3, -5.2], "high": [6.4, 4.6, 8.6], "spacing": 1.05, "rays": 128, "patch": 0.5}
    FRONT = -2.4
    marks = [mark("corner", "At the corner of the house", -2.75, -1.35, 90), mark("window", "Before the window", -0.62, -1.38, 92), mark("rose", "An arm’s length from the door", -0.02, -1.42, 90),
             mark("door", "In the door of the shop", 1.14, -1.86, -72), mark("with", "Close to the one at the window", 0.06, -1.36, -88), mark("step", "One step out of the door", 0.68, -1.44, -88),
             mark("kerb", "At the kerb", -1.5, 0.75, 160), mark("lamppost", "Beside the lamp post", -4.2, 0.35, 110), mark("display", "Before the small window", 3.1, -1.4, -96), mark("shop", "In the shop", 1.3, -3.7, 0),
             mark("street", "In the street", 1.2, 2.6, 180)]
    practicals = [practical("shop", "Lamp in the shop", [1.15, 2.42, -3.95], [0, -1, 0], (0.3, 0.3), 2600, 2850, 170), practical("display", "Lamps over the flowers", [-0.95, 2.74, -2.95], [0, -1, 0.12], (2.6, 0.2), 2400, 3000, 150, shadow=False, many=True)]

    def build(self, b, lib):
        zf, h = self.FRONT, 8.4
        r = random.Random(1931)
        concrete = lib.surface("concrete_wall_008", tint=[0.80, 0.78, 0.74], metallic=0)
        pavement = lib.surface("smooth_concrete_floor", tint=[0.86, 0.84, 0.80], metallic=0, paint="floor", model="ground", wet=0.15)
        asphalt = lib.surface("asphalt_02", tint=[0.95, 0.94, 0.92], model="ground", wet=0.15)
        brick, other = lib.surface("red_brick_03", tint=[0.92, 0.84, 0.76], paint="walls"), lib.surface("yellow_brick", tint=[0.95, 0.9, 0.82], metallic=0)
        plaster = lib.surface("grey_plaster_03", tint=[1.0, 0.95, 0.86], metallic=0)
        trim = {**concrete, "name": "dressed stone", "tint": [0.95, 0.92, 0.86], "paint": "trim"}
        paint, worn = plain("shop green", [0.045, 0.115, 0.08], 0.42, paint="doors"), plain("shop brown", [0.16, 0.085, 0.05], 0.45)
        gold, iron = plain("gilded letters", [0.83, 0.60, 0.24], 0.32, 1.0), plain("cast iron", [0.045, 0.05, 0.048], 0.5, 0.6)
        dark, pane = plain("dark glass", [0.012, 0.014, 0.018], 0.08), {"name": "shop glass", "model": "glass", "tint": [0.90, 0.95, 0.94], "roughness": 0.03, "metallic": 0, "opacity": 0.10}
        cream = lib.surface("plastered_wall_02", tint=[0.95, 0.88, 0.76], metallic=0)
        boards = lib.surface("wood_floor_worn", tint=[0.8, 0.72, 0.62], metallic=0)

        # The ground: a pavement of large slabs, its kerb, and the street, all on one level.
        kerb = 1.35
        b.quads(pavement, [[(-5.3, 0, kerb), (24, 0, kerb), (24, 0, zf - 0.75), (-5.3, 0, zf - 0.75)], [(-5.3, 0, zf - 0.75), (-3.3, 0, zf - 0.75), (-3.3, 0, -22), (-5.3, 0, -22)]], item="ground", tile=2.6)
        b.quads(asphalt, [[(-26, 0, 11), (24, 0, 11), (24, 0, kerb), (-26, 0, kerb)], [(-26, 0, kerb), (-5.3, 0, kerb), (-5.3, 0, -22), (-26, 0, -22)]], item="ground", tile=2.8)
        joint = plain("joints", [0.09, 0.085, 0.078], 0.95)
        b.quads(joint, [[(x - 0.006, 0.002, kerb - 0.2), (x + 0.006, 0.002, kerb - 0.2), (x + 0.006, 0.002, zf + 0.06), (x - 0.006, 0.002, zf + 0.06)] for x in np.arange(-4.6, 12, 1.25)]
                + [[(-5.1, 0.002, z + 0.006), (12, 0.002, z + 0.006), (12, 0.002, z - 0.006), (-5.1, 0.002, z - 0.006)] for z in (-1.15, 0.05)], item="joints", tile=0, casts=False, baked=False)
        b.boxes(concrete, [((2.9 + 0.0, 0.004, kerb - 0.09), (16.4, 0.022, 0.18)), ((-5.21, 0.004, -10.4), (0.18, 0.022, 23.3))], item="kerb", tile=1.4)
        # The gutter, and what the wind has left in it.
        b.quads(plain("gutter", [0.07, 0.066, 0.06], 0.7), [[(-5.3, 0.003, kerb + 0.26), (12, 0.003, kerb + 0.26), (12, 0.003, kerb), (-5.3, 0.003, kerb)]], item="kerb", tile=0, casts=False, baked=False)
        scraps = [((r.uniform(-4.5, 6), 0.006, kerb + r.uniform(0.03, 0.22)), (r.uniform(0.04, 0.11), 0.003, r.uniform(0.03, 0.08)), r.uniform(0, 90), r.uniform(-5, 5)) for _ in range(14)]
        b.boxes(plain("old paper", [0.55, 0.52, 0.44], 0.9), scraps, item="scraps", baked=False, casts=False)

        self.shop(b, lib, zf, brick, trim, paint, gold, pane, cream, boards, iron)
        self.flowers(b, zf, r)
        # The rest of the house: bricks over the shop, and the wall that goes round the corner.
        upper = [(x, x + 1.05, 4.55, 6.45) for x in (-2.3, 0.05, 2.4, 4.75)]
        wall(b, brick, "z", zf, -3.3, 6.6, 3.72, h, upper, "walls", 2.2)
        b.quads(brick, [[(-3.3, 0, -14), (-3.3, 0, zf), (-3.3, h, zf), (-3.3, h, -14)]], item="walls", tile=2.2)
        for x0, x1, y0, y1 in upper:
            m = (x0 + x1) / 2
            b.boxes(dark, [((m, (y0 + y1) / 2, zf - 0.16), (x1 - x0, y1 - y0, 0.02))], item="windows", baked=False, casts=False)
            b.boxes(trim, [((m, y0 - 0.07, zf + 0.06), (x1 - x0 + 0.26, 0.14, 0.30)), ((m, y1 + 0.13, zf + 0.02), (x1 - x0 + 0.3, 0.26, 0.12))], item="windows", tile=1.0)
            b.boxes(plain("white frames", [0.72, 0.70, 0.64], 0.5), [((m, (y0 + y1) / 2, zf - 0.12), (0.05, y1 - y0, 0.05)), ((m, (y0 + y1) / 2 + 0.12, zf - 0.11), (x1 - x0, 0.06, 0.06))] + [((x, (y0 + y1) / 2, zf - 0.11), (0.07, y1 - y0, 0.1)) for x in (x0 + 0.03, x1 - 0.03)], item="windows", baked=False)
        for z in (-4.6, -7.4, -10.2):
            b.boxes(dark, [((-3.31, y, z), (0.03, 1.8, 1.0)) for y in (1.9, 5.5)], item="windows", baked=False, casts=False)
            b.boxes(trim, [((-3.34, y - 0.97, z), (0.18, 0.13, 1.26)) for y in (1.9, 5.5)] + [((-3.33, y + 1.0, z), (0.1, 0.22, 1.3)) for y in (1.9, 5.5)], item="windows", tile=1.0)
        # Dressed stones up the corner, a band over the shop and a cornice.
        stones = [((-3.3 + (0.17 if k % 2 else 0.25), 0.19 + 0.37 * k, zf + 0.02), (0.38 if k % 2 else 0.54, 0.345, 0.07)) for k in range(22)]
        stones += [((-3.32, 0.19 + 0.37 * k, zf - (0.25 if k % 2 else 0.17)), (0.07, 0.345, 0.54 if k % 2 else 0.38)) for k in range(22)]
        b.boxes(trim, stones, item="corner stones", tile=0.9)
        b.boxes(trim, [((1.65, 3.70, zf + 0.09), (9.95, 0.12, 0.32)), ((1.65, 3.80, zf + 0.05), (9.95, 0.10, 0.22)), ((1.65, h - 0.1, zf + 0.2), (10.1, 0.2, 0.62)), ((1.65, h - 0.3, zf + 0.1), (9.95, 0.2, 0.36)),
                       ((-3.5, h - 0.1, -8.2), (0.62, 0.2, 11.7)), ((-3.4, h - 0.3, -8.2), (0.36, 0.2, 11.6)), ((-3.37, 3.74, -8.2), (0.24, 0.16, 11.6))], item="cornice", tile=1.3)
        b.boxes(trim, [((1.65 + x, h - 0.47, zf + 0.14), (0.12, 0.16, 0.26)) for x in np.arange(-4.85, 4.9, 0.44)], item="cornice", tile=0.8, baked=False)

        # Further down on both sides, and where the two streets end.
        stripes = [lib.surface("cotton_jersey", tint=t, model="fabric", metallic=0) for t in ([0.55, 0.13, 0.10], [0.16, 0.26, 0.30], [0.70, 0.58, 0.36])]
        front(b, plaster, trim, worn, dark, dark, 6.62, 13.2, zf, "z", 7.6, 3, awning=stripes[0])
        front(b, other, trim, paint, dark, dark, 13.2, 23.5, zf, "z", 9.2, 4, awning=stripes[2])
        front(b, plaster, trim, worn, dark, dark, -22, -11.6, zf, "z", 7.8, 4, awning=stripes[1])
        front(b, other, trim, paint, dark, dark, -14, zf, -11.6, "x", 7.8, 4, shop=False)
        front(b, brick, trim, worn, dark, dark, -13, 1, -21.5, "z", 8.6, 5, awning=stripes[0])
        front(b, plaster, trim, worn, dark, dark, -3, 13, 23.5, "-x", 8.8, 5)
        front(b, brick, trim, paint, dark, dark, -12, 13, -25.5, "x", 9.0, 7)
        front(b, plaster, trim, worn, dark, dark, 11, 23.5, 10.42, "-z", 8.0, 4, awning=stripes[1])
        front(b, other, trim, paint, dark, dark, -25.5, -11, 10.42, "-z", 8.6, 5, awning=stripes[2])
        hang_view(b, "florist")

        # Lamp posts, a hydrant, and a box for letters.
        for x, z in ((-4.75, 1.0), (5.3, 1.0), (15.5, 1.0)):
            b.turned(iron, (x, 0, z), [(0.17, 0), (0.17, 0.10), (0.13, 0.15), (0.115, 0.55), (0.14, 0.60), (0.10, 0.66), (0.062, 0.80), (0.048, 2.9), (0.07, 2.95), (0.07, 3.02), (0.04, 3.08), (0.035, 3.35), (0.09, 3.40), (0.10, 3.44)], sides=20, item="lamp posts")
            b.turned(plain("milk glass", [0.86, 0.85, 0.80], 0.3), (x, 3.44, z), [(0.09, 0), (0.17, 0.08), (0.21, 0.2), (0.19, 0.33), (0.11, 0.42), (0.02, 0.46), (0.001, 0.47)], sides=24, item="lamp posts", baked=False)
        red = plain("hydrant paint", [0.34, 0.05, 0.035], 0.5)
        b.turned(red, (4.35, 0, 1.02), [(0.13, 0), (0.13, 0.05), (0.085, 0.07), (0.085, 0.42), (0.11, 0.44), (0.11, 0.49), (0.09, 0.54), (0.045, 0.60), (0.03, 0.61), (0.03, 0.66), (0.001, 0.66)], sides=18, item="hydrant")
        tubes(b, red, [([(4.35 - 0.16, 0.34, 1.02), (4.35 + 0.16, 0.34, 1.02)], 0.045), ([(4.35, 0.34, 1.02), (4.35, 0.34, 1.17)], 0.055)], "hydrant", 12)

    @staticmethod
    def shop(b, lib, zf, brick, trim, paint, gold, pane, cream, boards, iron):
        """The front of wood and glass, the door that stands open, and the shop behind it."""
        left, door0, door1, right = -2.55, 0.55, 1.72, 4.7
        b.quads(brick, [[(-3.3, 0, zf), (left - 0.18, 0, zf), (left - 0.18, 3.72, zf), (-3.3, 3.72, zf)], [(right + 0.18, 0, zf), (6.6, 0, zf), (6.6, 3.72, zf), (right + 0.18, 3.72, zf)]], item="walls", tile=2.2)
        boxes, panels = [], []
        for x in (left - 0.06, door0 - 0.06, door1 + 0.06, right + 0.06):  # pilasters with a foot and a head
            boxes += [((x, 1.55, zf + 0.0), (0.20, 3.1, 0.18)), ((x, 0.15, zf + 0.03), (0.25, 0.30, 0.22)), ((x, 2.90, zf + 0.03), (0.25, 0.09, 0.22)), ((x, 1.62, zf + 0.095), (0.09, 2.2, 0.012))]
        for a, c in ((left, door0), (door1, right)):
            m, w = (a + c) / 2, c - a - 0.14
            boxes += [((m, 0.31, zf - 0.02), (w, 0.62, 0.10)), ((m, 0.645, zf + 0.03), (w + 0.06, 0.05, 0.20)), ((m, 2.68, zf), (w, 0.07, 0.09)), ((m, 3.04, zf), (w, 0.08, 0.09))]
            n = max(2, round(w / 0.75))
            panels += [((a + 0.07 + w * (k + 0.5) / n, 0.33, zf + 0.04), (w / n - 0.14, 0.36, 0.022)) for k in range(n)]
            boxes += [((a + 0.07 + w * k / 6, 2.86, zf), (0.035, 0.33, 0.05)) for k in range(1, 6)]
        # The board with the name runs over everything.
        m, w = (left + right) / 2, right - left + 0.46
        boxes += [((m, 3.36, zf + 0.02), (w, 0.56, 0.20)), ((m, 3.67, zf + 0.10), (w + 0.1, 0.07, 0.36)), ((m, 3.105, zf + 0.08), (w, 0.05, 0.28))]
        b.boxes(paint, boxes, item="shop front", tile=1.0), b.boxes(paint, panels, item="shop front", tile=1.0, baked=False)
        letters(b, gold, "FLOWERS", (-0.98, 3.37, zf + 0.125), "z", 0.44, 0.022, "sign", casts=False)
        for a, c in ((left, door0), (door1, right)):
            b.quads(pane, [[(a + 0.05, 0.66, zf), (c - 0.05, 0.66, zf), (c - 0.05, 2.65, zf), (a + 0.05, 2.65, zf)], [(a + 0.05, 2.71, zf), (c - 0.05, 2.71, zf), (c - 0.05, 3.01, zf), (a + 0.05, 3.01, zf)]], item="shop window", tile=0, casts=False, baked=False)
        # The door: a light over it, and one leaf of glass that stands open into the shop.
        x, w = (door0 + door1) / 2, door1 - door0 - 0.08
        b.boxes(paint, [((x, 2.36, zf - 0.02), (w, 0.08, 0.14)), ((x, 3.04, zf - 0.02), (w, 0.08, 0.12)), ((door0 + 0.06, 1.18, zf - 0.06), (0.06, 2.36, 0.14)), ((door1 - 0.06, 1.18, zf - 0.06), (0.06, 2.36, 0.14))], item="shop front", tile=1.0)
        b.quads(pane, [[(door0 + 0.05, 2.40, zf), (door1 - 0.05, 2.40, zf), (door1 - 0.05, 3.0, zf), (door0 + 0.05, 3.0, zf)]], item="shop window", tile=0, casts=False, baked=False)
        a = math.radians(-82)
        hinge, wide = (door1 - 0.09, zf - 0.12), 0.96

        def leaf(u, y, d=0.0):
            return (hinge[0] - u * math.cos(a) + d * math.sin(a), y, hinge[1] + u * math.sin(a) + d * math.cos(a))
        yaw = math.degrees(a)
        b.boxes(paint, [(leaf(wide / 2, 0.36), (wide, 0.62, 0.045), yaw), (leaf(wide / 2, 2.22), (wide, 0.16, 0.045), yaw), (leaf(0.055, 1.18), (0.11, 2.24, 0.045), yaw), (leaf(wide - 0.055, 1.18), (0.11, 2.24, 0.045), yaw)], item="door", tile=1.0)
        b.quads(pane, [[leaf(0.11, 0.67), leaf(wide - 0.11, 0.67), leaf(wide - 0.11, 2.14), leaf(0.11, 2.14)]], item="door", tile=0, casts=False, baked=False)
        b.boxes(gold, [(leaf(wide - 0.06, 1.08, 0.05), (0.022, 0.22, 0.022), yaw), (leaf(wide - 0.06, 1.08, -0.05), (0.022, 0.22, 0.022), yaw)], item="door", baked=False)

        # Inside: boards, warm walls, a counter with paper and string on it, shelves, a mirror.
        x0, x1, z1, h = left - 0.1, right + 0.1, -5.7, 3.3
        b.quads(boards, [[(x0, 0.004, zf - 0.1), (x1, 0.004, zf - 0.1), (x1, 0.004, z1), (x0, 0.004, z1)]], item="shop floor", tile=1.6)
        b.quads(cream, [[(x0, 0, z1), (x1, 0, z1), (x1, h, z1), (x0, h, z1)], [(x0, 0, zf - 0.1), (x0, 0, z1), (x0, h, z1), (x0, h, zf - 0.1)], [(x1, 0, z1), (x1, 0, zf - 0.1), (x1, h, zf - 0.1), (x1, h, z1)]], item="shop walls", tile=2.0)
        b.quads({**cream, "name": "shop ceiling", "tint": [0.9, 0.87, 0.8]}, [[(x0, h, z1), (x1, h, z1), (x1, h, zf - 0.1), (x0, h, zf - 0.1)]], item="shop ceiling", tile=2.0)
        wood = lib.surface("dark_wooden_planks", tint=[0.62, 0.42, 0.30], metallic=0)
        b.boxes(wood, [((3.25, 0.48, -4.35), (2.3, 0.90, 0.55)), ((3.25, 0.95, -4.35), (2.45, 0.05, 0.68))] + [((-0.95, y, z1 + 0.16), (3.0, 0.04, 0.30)) for y in (1.0, 1.55, 2.1)] + [((x, 1.2, z1 + 0.16), (0.04, 2.4, 0.30)) for x in (-2.46, -0.95, 0.56)], item="shop counter", tile=0.9)
        b.boxes(plain("wrapping paper", [0.62, 0.56, 0.46], 0.8), [((2.7, 1.0, -4.35), (0.5, 0.06, 0.36)), ((3.5, 1.02, -4.3), (0.12, 0.10, 0.4), 12)], item="shop counter", baked=False)
        b.boxes(gold, [((2.3, 2.52, z1 + 0.03), (1.34, 0.07, 0.05)), ((2.3, 1.36, z1 + 0.03), (1.34, 0.07, 0.05)), ((1.66, 1.94, z1 + 0.03), (0.07, 1.2, 0.05)), ((2.94, 1.94, z1 + 0.03), (0.07, 1.2, 0.05))], item="shop mirror", baked=False)
        b.quads(plain("silvered glass", [0.55, 0.57, 0.56], 0.06, 1.0), [[(1.7, 1.4, z1 + 0.03), (2.9, 1.4, z1 + 0.03), (2.9, 2.48, z1 + 0.03), (1.7, 2.48, z1 + 0.03)]], item="shop mirror", tile=0, casts=False, baked=False)
        tubes(b, iron, [([(1.15, h, -3.95), (1.15, 2.66, -3.95)], 0.008)], "shop lamp", 6)
        b.turned({**glowing("lamp globe", [150, 104, 56], "shop"), "doubleSided": True}, (1.15, 2.44, -3.95), [(0.03, 0), (0.11, 0.03), (0.15, 0.10), (0.13, 0.17), (0.05, 0.215), (0.035, 0.22)], sides=28, item="shop lamp", casts=False, baked=False)

    @staticmethod
    def flowers(b, zf, r):
        """White chrysanthemums as large as a fist fill the window, on three steps. Roses stand before them, and more stands on the pavement beside the door."""
        cloth, tin = plain("white cloth", [0.80, 0.78, 0.72], 0.9), plain("tin", [0.52, 0.53, 0.52], 0.4, 0.8)
        clay, green, stem = plain("clay", [0.42, 0.19, 0.10], 0.85), plain("leaves", [0.05, 0.13, 0.035], 0.6), plain("stems", [0.08, 0.17, 0.05], 0.7)
        white, cream, pink = plain("white petals", [0.86, 0.85, 0.80], 0.75), plain("cream petals", [0.82, 0.74, 0.58], 0.75), plain("rose petals", [0.72, 0.30, 0.30], 0.7)
        b.boxes(cloth, [((-1.0, 0.34, zf - 0.34), (2.9, 0.62, 0.52)), ((-1.0, 0.50, zf - 0.84), (2.9, 0.94, 0.50)), ((3.21, 0.34, zf - 0.34), (2.8, 0.62, 0.52))], item="display", tile=1.0)
        mums, roses, blush, stems, green_ones, pots, tins = [], [], [], [], [], [], []
        spots = [(-2.2 + 0.47 * k, 0.97, zf - 0.84, 7, 0.17, 0.52, 0.072) for k in range(6)] + [(-2.25 + 0.62 * k, 0.65, zf - 0.38, 5, 0.13, 0.36, 0.064) for k in (0, 1, 3, 4)]
        spots += [(2.1 + 0.55 * k, 0.65, zf - 0.38, 5, 0.14, 0.40, 0.066) for k in (0, 2, 4)] + [(0.28, 0.0, zf + 0.33, 8, 0.19, 0.74, 0.072), (2.15, 0.0, zf + 0.36, 6, 0.17, 0.62, 0.066)]
        for x, y, z, n, spread, tall, radius in spots:
            deep = 0.16 if y else 0.30
            heads, ways, leaf = bunch(r, x + r.uniform(-0.02, 0.02), y + deep * 0.7, z, n, spread, tall - deep * 0.7, radius)
            mums += heads
            stems += ways
            green_ones += leaf
            (pots if y else tins).append((x, y, z, deep))
        for x, y, z, n, material in [(-1.33, 0.65, zf - 0.34, 7, roses), (-0.15, 0.65, zf - 0.34, 6, blush), (2.66, 0.65, zf - 0.34, 7, roses), (3.75, 0.65, zf - 0.34, 6, blush), (-0.02, 0.0, zf + 0.28, 9, blush)]:
            deep = 0.17 if y else 0.28
            heads, ways, leaf = bunch(r, x, y + deep * 0.7, z, n, 0.10, 0.42 if y else 0.50, 0.032)
            material += heads
            stems += ways
            green_ones += leaf
            tins.append((x, y, z, deep))
        petals(b, white, mums, "chrysanthemums", 78, 0.26, 0.55, 1.95)
        petals(b, cream, roses, "roses", 20, 0.95, 0.9, 1.35), petals(b, pink, blush, "roses", 20, 0.95, 0.9, 1.35)
        tubes(b, stem, stems, "stems", 5)
        leaves(b, green, green_ones, "leaves")
        for x, y, z, deep in pots:
            b.turned(clay, (x, y, z), [(0.055, 0), (0.078, deep - 0.03), (0.088, deep - 0.03), (0.09, deep), (0.078, deep), (0.07, deep - 0.03), (0.001, deep - 0.03)], sides=20, item="pots", baked=False)
        for x, y, z, deep in tins:
            wide = 0.055 if y else 0.12
            b.turned(tin, (x, y, z), [(wide * 0.8, 0), (wide, deep), (wide * 1.08, deep + 0.006), (wide * 1.05, deep + 0.012), (wide * 0.93, deep), (wide * 0.9, deep - 0.05), (0.001, deep - 0.05)], sides=24, item="flower buckets", baked=False)


ALL = {"florist": Florist()}
