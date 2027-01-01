"""More places to film in: a café, an interview room, a hospital corridor, a courtyard, a classroom and a rooftop.

Like set_layouts.py: game coordinates, metres, Y up, and the camera usually looks towards -Z. People of a scene stand beside
each other as the camera sees them, so what is worth looking at is on the far side.
"""
import math
import pathlib
import random

import bpy
import numpy as np

import paintings
import stagekit as kit
from set_layouts import BACKINGS, backing_material, glowing, mark, plain, practical

# Which way is right for somebody who looks at a wall, by the side that the wall looks to.
RIGHT = {"z": (1, 0, 0), "-z": (-1, 0, 0), "x": (0, 0, -1), "-x": (0, 0, 1)}

BACKINGS |= {
    "cafe": {"name": "shops", "item": "street", "glow": 24, "replaces": [], "corners": [(-9, -3.5, 11), (-9, -3.5, -11), (-9, 7.5, -11), (-9, 7.5, 11)]},
    "school": {"name": "street", "item": "street", "glow": 26, "isCut": True, "replaces": [], "corners": [(-12.5, -6.0, -12.5), (12.5, -6.0, -12.5), (12.5, 6.0, -12.5), (-12.5, 6.0, -12.5)]},
}
CITY = {"name": "skyline", "glow": 22}


# Shapes ---------------------------------------------------------------------------------------------------------------


def place_on(side, at, a, y):
    return (a, y, at) if side in ("z", "-z") else (at, y, a)


def wall(b, material, side, at, a0, a1, y0, y1, holes=(), item="walls", tile=2.0, **options):
    """A flat wall built round its openings, given as (a0, a1, y0, y1). `a` runs along x or along z."""
    xs = sorted({a0, a1, *(v for h in holes for v in h[:2] if a0 < v < a1)})
    ys = sorted({y0, y1, *(v for h in holes for v in h[2:] if y0 < v < y1)})
    quads = []
    for a, c in zip(xs, xs[1:]):
        start = None
        for low, high in zip(ys, ys[1:]):
            is_open = any(h[0] < (a + c) / 2 < h[1] and h[2] < (low + high) / 2 < h[3] for h in holes)
            if not is_open and start is None:
                start = low
            if start is not None and (is_open or high == ys[-1]):
                top = low if is_open else high
                left, right = (a, c) if side in ("z", "-x") else (c, a)
                quads.append([place_on(side, at, left, start), place_on(side, at, right, start), place_on(side, at, right, top), place_on(side, at, left, top)])
                start = None
    b.quads(material, quads, item=item, tile=tile, **options)


def picture(b, material, side, at, a, y, width, height, item, part=(0, 0, 1, 1), **options):
    """A flat picture with its middle at `a` and `y`. `part` is the piece of the sheet that it shows, from the top left."""
    right = np.array(RIGHT[side], float)
    middle = np.array(place_on(side, at, a, y), float)
    up = np.array((0, 1, 0), float)
    corners = [middle + right * sx * width / 2 + up * sy * height / 2 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    sheet(b, material, corners, item, part, **options)


def sheet(b, material, corners, item, part=(0, 0, 1, 1), casts=True, baked=True):
    """Four corners from the bottom left, anticlockwise, with a piece of a picture on them."""
    q = np.asarray(corners, np.float32)
    normal = kit.normalize(np.cross(q[1] - q[0], q[3] - q[0])[None])
    along = kit.normalize((q[1] - q[0])[None])
    u0, v0, u1, v1 = part
    uv = np.array([[u0, v1], [u1, v1], [u1, v0], [u0, v0]], np.float32)
    shape(b, material, q, normal.repeat(4, 0), along.repeat(4, 0), uv, np.array([[0, 1, 2], [0, 2, 3]]), item, casts, baked)


def shape(b, material, position, normal, tangent, uv, triangles, item, casts=True, baked=True):
    index = b.material(material)
    mesh, corners = b.add_mesh((item, len(b.meshes)), index, np.asarray(position, np.float32), np.asarray(normal, np.float32), np.asarray(tangent, np.float32), np.ones(len(position)),
                               np.asarray(uv, np.float32), triangles)
    b.add_instance(mesh, corners, np.eye(4), item, casts, index, baked)


def tubes(b, material, ways, item, sides=10, casts=True, baked=False):
    """Pipes, rails and branches: each way is (points, radius) or (points, [a radius for every point])."""
    out, count = [[] for _ in range(5)], 0
    for points, radius in ways:
        p = np.asarray(points, float)
        r = np.broadcast_to(np.asarray(radius, float), (len(p),))
        step = kit.normalize(np.diff(p, axis=0))
        way = kit.normalize(np.concatenate([step[:1], step[:-1] + step[1:], step[-1:]]))
        side = np.cross(way[0], (0, 1, 0) if abs(way[0][1]) < 0.9 else (1, 0, 0))
        run = 0.0
        for i in range(len(p)):
            side = side - way[i] * (side @ way[i])
            side = side / np.linalg.norm(side)
            other = np.cross(way[i], side)
            turn = np.linspace(0, 2 * math.pi, sides + 1)
            out_by = np.cos(turn)[:, None] * side + np.sin(turn)[:, None] * other
            run += np.linalg.norm(p[i] - p[i - 1]) if i else 0
            out[0].append(p[i] + out_by * r[i]), out[1].append(out_by), out[2].append(np.repeat(way[i][None], sides + 1, 0))
            out[3].append(np.stack([turn / (2 * math.pi), np.full(sides + 1, run)], 1))
            if i:
                a = count + (i - 1) * (sides + 1) + np.arange(sides)
                c = a + sides + 1
                out[4].append(np.concatenate([np.stack([a, a + 1, c + 1], 1), np.stack([a, c + 1, c], 1)]))
        count += len(p) * (sides + 1)
        for i, flip in ((0, -1), (len(p) - 1, 1)):
            ring = np.arange(sides) + count - (len(p) - i) * (sides + 1)
            rim = out[0][len(out[0]) - len(p) + i]
            out_caps = np.concatenate([rim[:-1]])
            base = count
            count += sides
            CAPS.append((out_caps, way[i] * flip, base, flip, ring))
        for cap, normal, base, flip, _ in CAPS:
            out[0].append(cap), out[1].append(np.repeat(normal[None], sides, 0)), out[2].append(np.repeat(np.cross(normal, (0.3, 0.5, 0.8))[None], sides, 0)), out[3].append(np.zeros((sides, 2)))
            fan = np.array([[base, base + k, base + k + 1] for k in range(1, sides - 1)])
            out[4].append(fan if flip > 0 else fan[:, ::-1])
        CAPS.clear()
    position, normal, tangent, uv = (np.concatenate(v) for v in out[:4])
    shape(b, material, position, kit.normalize(normal), kit.normalize(tangent), uv, np.concatenate(out[4]), item, casts, baked)


CAPS = []


def balls(b, material, centres, radius, item, sides=14, casts=True, baked=False, squash=1.0):
    """Round things, all in one piece."""
    rings = sides // 2
    position, normal, tangent, uv, triangles = kit.lathe([(max(math.sin(math.pi * i / rings), 1e-4), -math.cos(math.pi * i / rings) * squash) for i in range(rings + 1)], sides, 180)
    out = [[] for _ in range(5)]
    sizes = np.broadcast_to(np.asarray(radius, float), (len(centres),))
    for n, (c, r) in enumerate(zip(centres, sizes)):
        out[0].append(position * r + np.asarray(c, np.float32)), out[1].append(normal), out[2].append(tangent), out[3].append(uv), out[4].append(triangles + n * len(position))
    shape(b, material, *(np.concatenate(v) for v in out), item, casts, baked)


def letters(b, material, words, corner, side, size, depth, item, casts=True, font="Futura"):
    """Words that stand out from a wall, or stand by themselves. `corner` is their middle."""
    curve = bpy.data.curves.new(words, "FONT")
    curve.body, curve.size, curve.extrude, curve.align_x, curve.align_y, curve.resolution_u = words, size, depth / 2, "CENTER", "CENTER", 4
    path = pathlib.Path(f"/System/Library/Fonts/Supplemental/{font}.ttc")
    if path.exists():
        curve.font = bpy.data.fonts.load(str(path), check_existing=True)
    o = bpy.data.objects.new(words, curve)
    bpy.context.collection.objects.link(o)
    mesh = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    vertex, position, normal, tangent, _, uv, triangles, _ = kit.mesh_corners(mesh)
    right, up = np.array(RIGHT[side], float), np.array((0, 1, 0), float)
    turn = np.stack([right, up, np.cross(right, up)])
    position = position[vertex] @ turn + np.asarray(corner, float)
    shape(b, material, position, kit.normalize(normal @ turn), kit.normalize(tangent @ turn), uv, triangles, item, casts, False)
    width = o.dimensions.x
    bpy.data.objects.remove(o)
    return width


def hang_view(b, name):
    view = BACKINGS[name]
    b.quads(backing_material(view), [view["corners"]], item=view["item"], tile=0, casts=False, baked=False)


def painting(lib, name, **extra):
    """One of the pictures from paintings.py as a surface."""
    path = lib.temporary / f"{name}.png"
    if not path.exists():
        paintings.ALL[name]().save(path)
    return {"name": name.replace("_", " "), "model": "standard", "tint": [1, 1, 1], "roughness": 0.85, "metallic": 0, "base": lib.texture(path, "color", 2048), **extra}


def studio_room(b, low, high, floor, ceiling, paint, below=None, split=1.2, holes=None, wall_tile=2.0, floor_tile=2.0, front_casts=False):
    """Four walls, floor and ceiling that vanish from behind, so that the camera can stand where a wall is. `below` is what
    the walls have up to `split`. Holes are lists of (a0, a1, y0, y1) by the side that the wall looks to."""
    (x0, _, z0), (x1, h, z1) = low, high
    holes = holes or {}
    e = 0.05  # every wall goes on a little behind the next one, or daylight shows through the corners as a hairline
    b.quads(floor, [[(x0 - e, 0, z1 + e), (x1 + e, 0, z1 + e), (x1 + e, 0, z0 - e), (x0 - e, 0, z0 - e)]], item="floor", tile=floor_tile)
    b.quads(ceiling, [[(x0 - e, h, z0 - e), (x1 + e, h, z0 - e), (x1 + e, h, z1 + e), (x0 - e, h, z1 + e)]], item="ceiling", tile=wall_tile)
    for side, at, a0, a1, item in (("z", z0, x0, x1, "walls"), ("x", x0, z0, z1, "walls"), ("-x", x1, z0, z1, "walls"), ("-z", z1, x0, x1, "wild wall")):
        casts = front_casts if item == "wild wall" else True
        if below:
            wall(b, below, side, at, a0 - e, a1 + e, -e, split, holes.get(side, ()), item, wall_tile, casts=casts)
        wall(b, paint, side, at, a0 - e, a1 + e, split if below else -e, h + e, holes.get(side, ()), item, wall_tile, casts=casts)


def along_walls(b, material, low, high, y, height, depth, item="trim", gaps=None, tile=0.6, sides=("z", "x", "-x")):
    """A skirting, a dado rail or a crash rail round a room, with gaps for its doors: lists of (a0, a1) by side."""
    (x0, _, z0), (x1, _, z1) = low, high
    boxes = []
    for side, at, a0, a1 in (("z", z0, x0, x1), ("x", x0, z0, z1), ("-x", x1, z0, z1)):
        if side not in sides:
            continue
        edges = [a0] + [v for g in sorted((gaps or {}).get(side, ())) for v in g] + [a1]
        for a, c in zip(edges[::2], edges[1::2]):
            sign = 1 if side in ("z", "x") else -1
            if side == "z":
                boxes.append((((a + c) / 2, y, at + depth / 2), (c - a, height, depth)))
            else:
                boxes.append(((at + sign * depth / 2, y, (a + c) / 2), (depth, height, c - a)))
    b.boxes(material, boxes, item=item, tile=tile)


def crockery(b, x, y, z, item="cups", tint=(0.8, 0.78, 0.73), coffee=True, turn=0.0):
    """A cup on its saucer, with something in it."""
    china = plain("china", list(tint), 0.18)
    b.turned(china, (x, y, z), [(0.03, 0), (0.05, 0.006), (0.073, 0.014), (0.074, 0.017), (0.045, 0.011), (0.002, 0.009)], sides=28, item=item, baked=False)
    b.turned({**china, "doubleSided": True}, (x, y + 0.012, z), [(0.02, 0), (0.022, 0.004), (0.034, 0.02), (0.041, 0.045), (0.042, 0.058), (0.039, 0.058), (0.037, 0.04), (0.03, 0.02), (0.002, 0.012)],
             sides=28, item=item, baked=False)
    a = math.radians(turn)
    tubes(b, china, [([(x + (0.036 + 0.02 * math.sin(t)) * math.cos(a), y + 0.044 + 0.016 * math.cos(t), z - (0.036 + 0.02 * math.sin(t)) * math.sin(a)) for t in np.linspace(0, math.pi, 9)], 0.0035)], item, 6)
    if coffee:
        b.turned(plain("coffee", [0.035, 0.016, 0.008], 0.08), (x, y + 0.056, z), [(0.0385, 0), (0.001, 0.0006)], sides=24, item=item, casts=False, baked=False)


# The places -----------------------------------------------------------------------------------------------------------


class Cafe:
    name, note, is_exterior = "Corner café", "Four tables, one coffee machine, and a window on the street.", False
    low, high, centre = [-3.4, 0.2, -2.9], [3.4, 2.85, 5.8], [0.2, 1.4, 0.3]
    facing = 180
    mirror = None
    probes = {"low": [-3.5, 0.2, -3.0], "high": [3.5, 2.9, 3.0], "spacing": 0.62, "rays": 144, "patch": 0.32}
    marks = [mark("table", "At table nine", -2.8, -0.2, 90, "sit"), mark("across", "On the other chair at table nine", -1.56, -0.2, -90, "sit"), mark("beside", "Behind the empty chair", -1.0, -0.3, -90), mark("counter", "Behind the counter", 0.28, -2.16, 0),
             mark("end", "At the end of the counter", -1.75, -2.0, -30),
             mark("bar", "At the counter", -1.04, -0.98, 150), mark("window", "At the window", -3.0, 1.35, 70), mark("door", "At the door", -2.75, 2.15, 60), mark("centre", "Centre of the room", 0.35, 0.65, 0)]
    practicals = [practical("window", "Window", [-3.5, 1.6, -0.45], [1, 0, 0], (3.1, 2.0), 0, 6500, 170, window=True, shadow=True),
                  practical("nine", "Lamp over table nine", [-2.2, 1.82, -0.2], [0, -1, 0], (0.22, 0.22), 430, 2700, 150),
                  practical("bar", "Lamps over the counter", [0.9, 1.84, -1.45], [0, -1, 0], (2.6, 0.2), 2300, 2750, 160),
                  practical("neon", "Neon cup", [3.42, 2.05, 0.2], [-1, 0, 0], (0.6, 0.7), 480, 1500, 170, shadow=False),
                  practical("street", "Street lamp outside", [-7.4, 4.4, 1.6], [0.78, -0.5, -0.33], (0.3, 0.3), 8000, 2300, 50)]

    def build(self, b, lib):
        low, high = (-3.6, 0, -3.1), (3.6, 3.1, 3.1)
        pane, glass = (-2.0, 1.1, 0.6, 2.6), (1.74, 2.5, 0.98, 2.08)
        green = lib.surface("green_rough_planks", tint=[0.42, 0.55, 0.44], paint="wood", metallic=0)
        ochre = lib.surface("plastered_wall_02", tint=[0.98, 0.74, 0.42], paint="walls", metallic=0)
        studio_room(b, low, high, lib.surface("floor_tiles_06", tint=[0.78, 0.74, 0.68], paint="floor", roughness=0.75, metallic=0), plain("ceiling", [0.6, 0.53, 0.42], 0.95), ochre, green, 1.12,
                    {"x": [pane, glass]}, wall_tile=1.8, floor_tile=1.5)
        dark = lib.surface("dark_paneled_wood", tint=[0.5, 0.36, 0.26], metallic=0)
        brass, marble = plain("brass", [0.66, 0.46, 0.18], 0.24, 1.0), lib.surface("marble_01", tint=[0.86, 0.85, 0.82], roughness=0.35, metallic=0)
        green_paint = plain("green paint", [0.05, 0.11, 0.075], 0.4)
        doors = {"x": [(1.62, 2.62)]}
        along_walls(b, green_paint, low, high, 0.07, 0.14, 0.03, gaps=doors)
        along_walls(b, green_paint, low, high, 1.15, 0.07, 0.045, gaps={"x": [(-2.1, 1.2), (1.62, 2.62)]})
        # The window on the street, and the door beside it.
        z0, z1, y0, y1 = pane
        b.boxes(green_paint, [((-3.55, y0 - 0.035, (z0 + z1) / 2), (0.3, 0.07, z1 - z0 + 0.16)), ((-3.6, y1 + 0.05, (z0 + z1) / 2), (0.16, 0.1, z1 - z0 + 0.2)), ((-3.6, (y0 + y1) / 2, z0 - 0.05), (0.16, y1 - y0 + 0.1, 0.1)),
                              ((-3.6, (y0 + y1) / 2, z1 + 0.05), (0.16, y1 - y0 + 0.1, 0.1)), ((-3.62, (y0 + y1) / 2, z0 + 1.03), (0.05, y1 - y0, 0.045)), ((-3.62, (y0 + y1) / 2, z0 + 2.07), (0.05, y1 - y0, 0.045)),
                              ((-3.62, 2.15, (z0 + z1) / 2), (0.05, 0.045, z1 - z0))], item="window frame")
        d0, d1, e0, e1 = glass
        b.boxes(green_paint, [((-3.57, 0.5, (d0 + d1) / 2), (0.07, 0.96, d1 - d0 + 0.02)), ((-3.57, 2.16, (d0 + d1) / 2), (0.07, 0.16, d1 - d0 + 0.02)), ((-3.57, 1.07, d0 - 0.005), (0.07, 2.14, 0.1)),
                              ((-3.57, 1.07, d1 + 0.005), (0.07, 2.14, 0.1)), ((-3.58, 1.12, d0 - 0.11), (0.12, 2.32, 0.11)), ((-3.58, 1.12, d1 + 0.11), (0.12, 2.32, 0.11)), ((-3.58, 2.3, (d0 + d1) / 2), (0.12, 0.13, d1 - d0 + 0.34))], item="door")
        tubes(b, brass, [([(-3.47, 1.02, d0 + 0.05), (-3.47, 1.02, d1 - 0.05)], 0.013)], "door")
        balls(b, brass, [(-3.44, 2.22, d0 + 0.16)], 0.045, "door bell", squash=0.9)
        hang_view(b, "cafe")
        pavement = lib.surface("asphalt_02", tint=[0.5, 0.5, 0.52], roughness=0.35, metallic=0)
        b.quads(pavement, [[(-9, -0.16, 11), (-3.6, -0.16, 11), (-3.6, -0.16, -11), (-9, -0.16, -11)]], item="pavement", tile=2.2, casts=False, baked=False)

        # The counter.
        b.boxes(dark, [((0.9, 0.52, -1.5), (4.2, 1.04, 0.5))], item="counter", tile=1.1)
        b.boxes(green_paint, [((-1.2 + i * 0.6, 0.55, -1.238), (0.045, 0.86, 0.03)) for i in range(8)] + [((0.9, 0.95, -1.235), (4.24, 0.05, 0.036)), ((0.9, 0.13, -1.235), (4.24, 0.1, 0.036))], item="counter")
        b.boxes(marble, [((0.9, 1.06, -1.48), (4.36, 0.045, 0.66))], item="counter", tile=1.6)
        tubes(b, brass, [([(-1.18, 0.19, -1.07), (2.98, 0.19, -1.07)], 0.022)] + [([(x, 0.19, -1.07), (x, 0.13, -1.22)], 0.012) for x in (-1.05, 0.0, 0.95, 1.9, 2.85)], "counter")
        b.boxes(dark, [((1.4, 0.45, -2.83), (4.4, 0.9, 0.54))], item="back counter", tile=1.1)
        b.boxes(marble, [((1.4, 0.92, -2.82), (4.4, 0.04, 0.58))], item="back counter", tile=1.6)
        wall(b, lib.surface("square_tiled_wall", tint=[0.86, 0.86, 0.82], roughness=0.5, metallic=0), "z", -3.085, -0.8, 3.6, 0.94, 1.56, item="tiles", tile=1.1)
        b.boxes(dark, [((1.4, y, -2.97), (4.4, 0.035, 0.24)) for y in (1.58, 1.95)] + [((-0.78, 1.76, -2.97), (0.035, 0.42, 0.24))], item="shelves", tile=0.8)
        self.machine(b, 1.55, 0.94, -2.8, brass)
        china, r = plain("china", [0.8, 0.78, 0.73], 0.2), random.Random(4)
        cup = [(0.028, 0), (0.04, 0.02), (0.044, 0.06), (0.043, 0.062), (0.03, 0.058), (0.001, 0.055)]
        for x in np.arange(-0.66, 0.7, 0.105):
            for k in range(2):
                b.turned(china, (x, 1.598 + k * 0.05, -2.94 + r.uniform(-0.01, 0.01)), cup, sides=18, item="cups", baked=False)
        tumbler = {"name": "drinking glass", "model": "glass", "tint": [0.8, 0.88, 0.86], "roughness": 0.05, "metallic": 0, "opacity": 0.24}
        for i, x in enumerate(np.arange(2.35, 3.45, 0.095)):
            b.turned(tumbler, (x, 1.6, -2.95), [(0.03, 0), (0.036, 0.11)], sides=16, item="glasses", casts=False, baked=False)
        jars = [((0.5, 0.17, 0.06), 0.16), ((0.72, 0.62, 0.42), 0.2), ((0.1, 0.2, 0.24), 0.14), ((0.35, 0.08, 0.05), 0.18), ((0.62, 0.45, 0.12), 0.15)]
        for i, x in enumerate(np.arange(-0.6, 0.72, 0.19)):
            tint, height = jars[i % 5]
            b.turned(plain(f"tin {i % 5}", list(tint), 0.45), (x, 1.968, -2.96), [(0.06, 0), (0.062, 0.004), (0.062, height), (0.064, height + 0.002), (0.064, height + 0.025), (0.058, height + 0.03), (0.001, height + 0.032)], sides=22, item="tins", baked=False)
        b.place("wine_bottles_01", 2.95, -2.97, y=1.968, item="bottles", budget=7000)
        b.place("jug_01", 2.35, -2.95, y=1.968, yaw=20, item="jugs", budget=3000)
        b.place("metal_jug", 2.62, -2.96, y=1.968, yaw=-50, item="jugs", budget=2500)
        b.place("brass_pot_01", 1.0, -2.96, y=1.968, yaw=50, item="jugs", budget=2500, scale=0.75)
        b.place("vintage_electric_kettle", 2.75, -2.78, y=0.94, yaw=-30, item="kettle", budget=4000)
        b.place("CashRegister_01", 2.45, -1.52, y=1.082, yaw=180, item="cash register", budget=8000, scale=0.82)
        # Cakes under glass.
        for x, cake, height, scale in ((0.0, "strawberry_chocolate_cake", 0.12, 1.15), (0.55, "carrot_cake", 0.18, 1.1)):
            b.turned(china, (x, 1.083, -1.42), [(0.075, 0), (0.07, 0.008), (0.018, 0.02), (0.016, height - 0.02), (0.05, height - 0.008), (0.16, height), (0.165, height + 0.006), (0.158, height + 0.008), (0.001, height + 0.007)], sides=40, item="cake stands")
            b.place(cake, x, -1.42, y=1.083 + height + 0.008, item="cakes", budget=6000, scale=scale)
        dome = {"name": "cake dome", "model": "glass", "tint": [0.86, 0.92, 0.9], "roughness": 0.04, "metallic": 0, "opacity": 0.16}
        b.turned(dome, (0.55, 1.083 + 0.186, -1.42), [(0.15, 0), (0.152, 0.09), (0.13, 0.16), (0.07, 0.2), (0.016, 0.21), (0.014, 0.225), (0.02, 0.24), (0.001, 0.25)], sides=40, item="cakes", casts=False, baked=False)
        b.turned(china, (1.08, 1.083, -1.4), [(0.08, 0), (0.15, 0.012), (0.155, 0.018), (0.1, 0.01), (0.001, 0.009)], sides=36, item="croissants", baked=False)
        for i, (dx, dy, dz, yaw) in enumerate([(-0.05, 0, -0.03, 10), (0.05, 0, 0.0, 70), (-0.02, 0, 0.06, -40), (0.0, 0.045, 0.01, 30)]):
            b.place("croissant", 1.08 + dx, -1.4 + dz, y=1.096 + dy, yaw=yaw, item="croissants", budget=1200, scale=0.8)

        # What hangs above and behind.
        frame = plain("board frame", [0.16, 0.09, 0.05], 0.5)
        picture(b, painting(lib, "painted_menu_board"), "z", -3.055, 1.4, 2.52, 1.7, 0.74, "menu board")
        b.boxes(frame, [((1.4, 2.91, -3.06), (1.8, 0.05, 0.05)), ((1.4, 2.13, -3.06), (1.8, 0.05, 0.05)), ((0.53, 2.52, -3.06), (0.05, 0.8, 0.05)), ((2.27, 2.52, -3.06), (0.05, 0.8, 0.05))], item="menu board")
        b.place("wall_clock", -1.6, -3.09, y=2.35, item="clock", budget=3000, scale=1.25)
        b.place("hanging_picture_frame_02", -2.6, -3.08, y=1.95, item="pictures", budget=3000)
        b.place("hanging_picture_frame_03", 3.59, -1.3, y=1.95, yaw=-90, item="pictures", budget=3000)
        bulb = glowing("bar bulbs", [900, 560, 260], "bar")
        for x in (-0.4, 0.9, 2.2):
            b.place("hanging_industrial_lamp", x, -1.45, y=3.1, item="lamps", budget=5000, scale=0.92, casts=False)
        balls(b, bulb, [(x, 1.93, -1.45) for x in (-0.4, 0.9, 2.2)], 0.045, "lamps", casts=False)
        b.place("hanging_industrial_lamp", -2.2, -0.2, y=3.1, item="lamps", budget=5000, scale=0.92, casts=False)
        balls(b, glowing("bulb over table nine", [900, 560, 260], "nine"), [(-2.2, 1.93, -0.2)], 0.045, "lamps", casts=False)
        self.neon(b, 3.56, 2.02, 0.2)

        # The tables. The ninth is the one at the window.
        for n, (x, z, chairs) in enumerate([(-2.2, -0.2, [(-2.84, -0.2, 90), (-1.56, -0.2, -90)]), (0.95, 0.95, [(0.4, 1.25, 120), (1.5, 0.6, -60)]), (2.75, 0.2, [(2.75, 0.88, 180), (2.72, -0.5, 0)]),
                                            (2.55, 2.25, [(1.95, 2.5, 105)])]):
            b.place("round_wooden_table_02", x, z, yaw=n * 40, item="tables", budget=3500)
            for cx, cz, yaw in chairs:
                b.place("painted_wooden_chair_01", cx, cz, yaw=yaw, item="chairs")
            if n:
                b.turned(china, (x + 0.05, 0.752, z - 0.08), [(0.028, 0), (0.036, 0.02), (0.022, 0.09), (0.012, 0.12), (0.014, 0.125)], sides=18, item="vases", baked=False)
        crockery(b, -2.44, 0.752, -0.12, turn=40), crockery(b, -1.96, 0.752, -0.28, turn=200)
        b.place("potted_plant_04", -2.2, -0.48, y=0.752, item="vases", budget=2500, scale=0.72)
        card = painting(lib, "painted_table_nine")
        sheet(b, card, [(-2.25, 0.752, -0.33), (-2.12, 0.752, -0.36), (-2.12, 0.882, -0.385), (-2.25, 0.882, -0.355)], "number")
        sheet(b, card, [(-2.12, 0.752, -0.41), (-2.25, 0.752, -0.38), (-2.25, 0.882, -0.356), (-2.12, 0.882, -0.386)], "number")
        crockery(b, 0.82, 0.752, 1.12, turn=130, coffee=False)
        # None at the end of the counter, where everybody has to get through.
        for x in (-0.2, 0.5, 1.2):
            b.place("bar_chair_round_01", x, -0.8, yaw=x * 60, item="stools", budget=3500, scale=0.98)
        b.place("standing_chalkboard_01", -2.95, 2.72, yaw=130, item="chalkboard", budget=2300, scale=0.72)
        b.place("potted_plant_01", 3.2, -0.85 + 3.6, yaw=30, item="plants", budget=13000, scale=0.95)
        b.place("potted_plant_02", -3.2, -2.6, item="plants", budget=11000, scale=1.0)

    @staticmethod
    def machine(b, x, y, z, brass):
        """An old lever machine: a brass column with a dome, two groups in front and a rail for warm cups."""
        steel, black = plain("polished steel", [0.72, 0.72, 0.7], 0.16, 1.0), plain("bakelite", [0.02, 0.018, 0.016], 0.3)
        b.boxes(steel, [((x, y + 0.05, z + 0.04), (0.62, 0.07, 0.42)), ((x, y + 0.095, z + 0.12), (0.54, 0.012, 0.24))], item="coffee machine", baked=False)
        b.turned(brass, (x, y + 0.085, z - 0.03), [(0.17, 0), (0.175, 0.012), (0.16, 0.03), (0.15, 0.04), (0.15, 0.46), (0.158, 0.47), (0.165, 0.485), (0.158, 0.5), (0.15, 0.51), (0.145, 0.54), (0.12, 0.6), (0.075, 0.645), (0.03, 0.665),
                                                   (0.014, 0.675), (0.012, 0.7), (0.026, 0.72), (0.032, 0.745), (0.02, 0.77), (0.006, 0.79), (0.001, 0.82)], sides=56, item="coffee machine")
        for bandage in (0.13, 0.36):
            b.turned(steel, (x, y + 0.085 + bandage, z - 0.03), [(0.151, 0), (0.156, 0.004), (0.156, 0.02), (0.151, 0.024)], sides=56, item="coffee machine", baked=False)
        ways, handles = [], []
        for side in (-0.1, 0.1):
            ways += [([(x + side, y + 0.37, z + 0.08), (x + side, y + 0.37, z + 0.2)], 0.034), ([(x + side, y + 0.4, z + 0.2), (x + side, y + 0.27, z + 0.2)], 0.036), ([(x + side, y + 0.44, z + 0.2), (x + side, y + 0.4, z + 0.2)], 0.02),
                     ([(x + side, y + 0.44, z + 0.2), (x + side * 1.3, y + 0.62, z + 0.26)], 0.008), ([(x + side, y + 0.26, z + 0.21), (x + side, y + 0.255, z + 0.26)], 0.014)]
            handles += [([(x + side * 1.3, y + 0.61, z + 0.257), (x + side * 1.42, y + 0.69, z + 0.285)], [0.012, 0.016]), ([(x + side, y + 0.255, z + 0.26), (x + side, y + 0.24, z + 0.37)], [0.011, 0.016])]
        for side in (-1, 1):
            ways.append(([(x + side * 0.15, y + 0.42, z), (x + side * 0.24, y + 0.42, z + 0.03), (x + side * 0.27, y + 0.38, z + 0.06), (x + side * 0.28, y + 0.2, z + 0.1), (x + side * 0.27, y + 0.14, z + 0.12)], 0.007))
            handles.append(([(x + side * 0.24, y + 0.42, z + 0.03), (x + side * 0.24, y + 0.47, z + 0.04)], 0.016))
        tubes(b, steel, ways, "coffee machine", 12), tubes(b, black, handles, "coffee machine", 12)
        b.turned(black, (x, y + 0.02, z), [(0.02, 0), (0.02, 0.01)], item="coffee machine", baked=False)
        for i, dx in enumerate((-0.34, -0.42)):
            b.turned(steel, (x + dx, y, z + 0.1 + i * 0.07), [(0.045, 0), (0.047, 0.005), (0.038, 0.09), (0.036, 0.1), (0.034, 0.1)], sides=24, item="milk jugs", baked=False)
        # The grinder beside it.
        gx = x + 0.5
        b.turned(plain("grinder", [0.36, 0.05, 0.035], 0.3), (gx, y, z - 0.02), [(0.085, 0), (0.09, 0.01), (0.07, 0.03), (0.062, 0.2), (0.075, 0.24), (0.075, 0.3), (0.05, 0.32), (0.001, 0.322)], sides=32, item="grinder", baked=False)
        b.turned({"name": "hopper", "model": "glass", "tint": [0.6, 0.45, 0.3], "roughness": 0.08, "metallic": 0, "opacity": 0.45}, (gx, y + 0.32, z - 0.02), [(0.045, 0), (0.1, 0.12), (0.102, 0.2), (0.001, 0.215)], sides=32, item="grinder", casts=False, baked=False)

    @staticmethod
    def neon(b, x, y, z):
        """A cup and its steam in glass tube, on the wall that looks to -x."""
        red, white = glowing("neon red", [1500, 190, 70], "neon"), glowing("neon white", [900, 620, 380], "neon")

        def at(a, h):
            return (x, y + h, z + a)

        cup = [at(-0.24, 0.05), at(-0.2, -0.13), at(-0.12, -0.21), at(0.12, -0.21), at(0.2, -0.13), at(0.24, 0.05), at(-0.24, 0.05)]
        ear = [at(0.225 + 0.1 * math.sin(t), -0.05 + 0.065 * math.cos(t)) for t in np.linspace(0, math.pi, 10)]
        saucer = [at(-0.32, -0.26), at(-0.2, -0.29), at(0.2, -0.29), at(0.32, -0.26)]
        steam = [[at(dx + 0.028 * math.sin(i * 0.8), 0.12 + i * 0.022) for i in range(12)] for dx in (-0.1, 0.03, 0.15)]
        tubes(b, red, [(cup, 0.0085), (ear, 0.0085), (saucer, 0.0085)], "neon sign", 8, casts=False), tubes(b, white, [(s, 0.0075) for s in steam], "neon sign", 8, casts=False)
        b.boxes(plain("neon clips", [0.05, 0.05, 0.05], 0.5), [((x + 0.02, y + h, z + a), (0.035, 0.02, 0.02)) for a, h in ((-0.2, -0.13), (0.2, -0.13), (0, -0.29), (0.03, 0.2))] + [((x + 0.025, y - 0.42, z), (0.05, 0.1, 0.22))], item="neon sign", baked=False)


class Interview:
    name, note, is_exterior = "Interview room", "A steel table, two chairs, one lamp. Somebody is behind the mirror.", False
    low, high, centre = [-2.1, 0.2, -2.15], [2.1, 2.5, 4.9], [0, 1.35, 0.2]
    mirror = {"item": "mirror", "centre": [-0.1, 1.55, -2.318], "normal": [0, 0, 1], "radius": 1.2}
    probes = {"low": [-2.2, 0.2, -2.25], "high": [2.2, 2.6, 2.25], "spacing": 0.5, "rays": 144, "patch": 0.26}
    marks = [mark("left", "At the table, on the left", -0.98, -0.45, 90, "sit"), mark("right", "At the table, on the right", 0.98, -0.45, -90, "sit"), mark("mirror", "At the mirror", -1.45, -1.75, 60), mark("beside", "Beside the table", -0.75, 0.42, 120),
             mark("door", "At the door", 1.75, 1.3, -120), mark("corner", "In the corner", 1.7, -1.8, -45), mark("front", "In front of the table", 0.15, 0.75, 180)]
    practicals = [practical("lamp", "Lamp over the table", [0, 1.66, -0.45], [0, -1, 0], (0.26, 0.26), 2600, 3100, 140),
                  practical("tube", "Tube on the ceiling", [0, 2.6, 0.9], [0, -1, 0], (1.2, 0.1), 3200, 4300, 165),
                  practical("passage", "Light behind the door", [2.27, 1.62, 1.3], [-1, 0, 0], (0.28, 0.42), 160, 4600, 160, shadow=False),
                  practical("watch", "Red light of the camera", [2.05, 2.36, -2.02], [-0.6, -0.5, 0.6], (0.02, 0.02), 3, 1000, 360, shadow=False)]

    def build(self, b, lib):
        low, high = (-2.35, 0, -2.35), (2.35, 2.7, 2.35)
        upper = lib.surface("painted_concrete", tint=[1.0, 1.0, 0.92], paint="walls", metallic=0)
        lower = lib.surface("painted_concrete", tint=[0.38, 0.52, 0.49], paint="lower walls", metallic=0, roughness=0.75)
        studio_room(b, low, high, lib.surface("concrete_floor_painted", tint=[0.8, 0.8, 0.77], paint="floor", roughness=0.65, metallic=0), plain("ceiling", [0.34, 0.34, 0.33], 0.95), upper, lower, 1.02, wall_tile=2.2, floor_tile=2.4)
        black, steel = plain("black line", [0.03, 0.03, 0.032], 0.5), plain("brushed steel", [0.5, 0.5, 0.5], 0.38, 1.0)
        dark_steel = plain("dark steel", [0.12, 0.125, 0.13], 0.45, 0.8)
        gaps = {"-x": [(0.8, 1.8)]}
        along_walls(b, black, low, high, 1.02, 0.035, 0.008, gaps=gaps), along_walls(b, black, low, high, 0.05, 0.1, 0.012, gaps=gaps)
        # The mirror that is a window from the other side.
        b.quads({"name": "one-way mirror", "model": "mirror", "tint": [0.82, 0.88, 0.86], "roughness": 0.03, "metallic": 1}, [[(-1.1, 1.09, -2.318), (0.9, 1.09, -2.318), (0.9, 2.01, -2.318), (-1.1, 2.01, -2.318)]], item="mirror", tile=0, baked=False)
        b.boxes(dark_steel, [((-0.1, 1.05, -2.32), (2.16, 0.08, 0.06)), ((-0.1, 2.05, -2.32), (2.16, 0.08, 0.06)), ((-1.14, 1.55, -2.32), (0.08, 1.08, 0.06)), ((0.94, 1.55, -2.32), (0.08, 1.08, 0.06))], item="mirror frame")
        # A steel door with a small pane, and light behind it.
        b.boxes(plain("steel door", [0.2, 0.25, 0.26], 0.42, 0.2, paint="door"), [((2.325, 0.72, 1.3), (0.05, 1.44, 0.88)), ((2.325, 1.97, 1.3), (0.05, 0.22, 0.88)), ((2.325, 1.65, 0.97), (0.05, 0.44, 0.22)), ((2.325, 1.65, 1.63), (0.05, 0.44, 0.22))], item="door")
        b.boxes(dark_steel, [((2.31, 1.05, 0.83), (0.09, 2.14, 0.06)), ((2.31, 1.05, 1.77), (0.09, 2.14, 0.06)), ((2.31, 2.11, 1.3), (0.09, 0.06, 1.0)), ((2.3, 0.18, 1.3), (0.012, 0.3, 0.8))], item="door")
        b.quads(glowing("lit pane", [20, 22, 20], "passage"), [[(2.335, 1.42, 1.08), (2.335, 1.42, 1.52), (2.335, 1.87, 1.52), (2.335, 1.87, 1.08)]], item="door", casts=False, baked=False)
        b.boxes(black, [((2.32, 1.65, 1.08 + i * 0.11), (0.006, 0.45, 0.006)) for i in range(5)] + [((2.32, 1.42 + i * 0.112, 1.3), (0.006, 0.006, 0.44)) for i in range(5)], item="door", casts=False, baked=False)
        tubes(b, steel, [([(2.3, 1.0, 0.99), (2.24, 1.0, 0.99), (2.24, 1.0, 1.12)], 0.011)], "door")

        # The table is bolted to the floor. The chairs are not.
        b.boxes(steel, [((0, 0.735, -0.45), (1.3, 0.03, 0.76))], item="table"), b.boxes(dark_steel, [((x, 0.36, z), (0.05, 0.72, 0.05)) for x in (-0.58, 0.58) for z in (-0.76, -0.14)] + [((0, 0.69, z), (1.2, 0.05, 0.03)) for z in (-0.76, -0.14)]
                                                                                + [((x, 0.012, z), (0.12, 0.02, 0.12)) for x in (-0.58, 0.58) for z in (-0.76, -0.14)], item="table")
        tubes(b, steel, [([(0.42, 0.75 + 0.05 * math.sin(t), -0.45 + 0.06 * math.cos(t)) for t in np.linspace(0, math.pi, 12)], 0.007)], "table")
        b.place("SchoolChair_01", -1.02, -0.45, yaw=90, item="chairs", budget=4500, scale=0.95, tint=[1.0, 0.72, 0.48])
        b.place("SchoolChair_01", 1.02, -0.45, yaw=-90, item="chairs", budget=4500, scale=0.95, tint=[1.0, 0.72, 0.48])
        b.place("SchoolChair_01", -2.02, 1.75, yaw=60, item="spare chair", budget=4500, scale=0.95, tint=[1.0, 0.72, 0.48])
        b.place("cassette_player", -0.16, -0.66, y=0.762, yaw=200, tilt=-90, item="tape recorder", budget=4500, scale=1.1)
        b.place("binder_notebook", -0.38, -0.36, y=0.752, yaw=82, item="case file", budget=3000)
        b.place("clipboard", -0.3, -0.62, y=0.752, yaw=70, item="case file", budget=2000, scale=0.9)
        paper = plain("paper cup", [0.8, 0.78, 0.72], 0.8)
        b.turned(paper, (0.3, 0.751, -0.66), [(0.026, 0), (0.026, 0.002), (0.036, 0.085), (0.039, 0.088), (0.036, 0.09), (0.034, 0.084), (0.025, 0.02), (0.001, 0.018)], sides=26, item="paper cups", baked=False)
        b.turned(plain("water", [0.35, 0.4, 0.42], 0.05), (0.3, 0.81, -0.66), [(0.032, 0), (0.001, 0.0005)], sides=26, item="paper cups", casts=False, baked=False)

        # One lamp on a flex, low enough to be in every picture.
        tubes(b, plain("flex", [0.03, 0.03, 0.03], 0.6), [([(0, 2.7, -0.45), (0, 1.86, -0.45)], 0.006)], "lamp", 6)
        shade = plain("enamel shade", [0.07, 0.1, 0.095], 0.28)
        b.turned(shade, (0, 1.62, -0.45), [(0.235, 0), (0.238, 0.004), (0.17, 0.09), (0.08, 0.15), (0.045, 0.17), (0.042, 0.24), (0.02, 0.25), (0.001, 0.252)], sides=48, item="lamp", casts=False, baked=False)
        b.turned(plain("shade inside", [0.75, 0.74, 0.7], 0.5, doubleSided=True), (0, 1.622, -0.45), [(0.23, 0), (0.165, 0.086), (0.075, 0.145), (0.001, 0.15)], sides=48, item="lamp", casts=False, baked=False)
        balls(b, glowing("lamp bulb", [2600, 1750, 950], "lamp"), [(0, 1.69, -0.45)], 0.042, "lamp", casts=False)
        b.boxes(plain("tube housing", [0.55, 0.55, 0.52], 0.5), [((0, 2.67, 0.9), (1.32, 0.05, 0.13))], item="ceiling tube", baked=False)
        tubes(b, glowing("ceiling tube", [950, 1000, 900], "tube"), [([(-0.6, 2.625, 0.9), (0.6, 2.625, 0.9)], 0.018)], "ceiling tube", 10, casts=False)
        for x in (-0.62, 0.62):
            b.boxes(dark_steel, [((x, 2.63, 0.9), (0.04, 0.05, 0.05))], item="ceiling tube", baked=False)

        b.place("wall_clock", 1.62, -2.34, y=2.0, item="clock", budget=3600, scale=1.1)
        b.place("security_camera_01", 2.12, -2.1, y=2.44, yaw=-48, item="camera", budget=5000, scale=0.95)
        balls(b, glowing("camera light", [420, 12, 6], "watch"), [(2.0, 2.37, -1.93)], 0.008, "camera", casts=False)
        # An old pipe, a grille, a box with switches.
        tubes(b, plain("painted pipe", [0.36, 0.38, 0.36], 0.55), [([(-2.27, 0, -2.2), (-2.27, 2.7, -2.2)], 0.035), ([(-2.27, 2.42, -2.2), (-2.27, 2.42, 2.35)], 0.022)], "pipes")
        b.boxes(dark_steel, [((-2.34, 2.2, 0.55), (0.02, 0.3, 0.62))] + [((-2.325, 2.09 + i * 0.045, 0.55), (0.016, 0.008, 0.56), 0, 0) for i in range(6)], item="grille", baked=False)
        b.place("power_box_01", 2.33, 0.42, y=1.42, yaw=-90, item="switch box", budget=4000, scale=0.62)
        b.place("korean_fire_extinguisher_01", -2.1, -1.55, yaw=70, item="extinguisher", budget=4500, scale=0.9)


class Ward:
    name, note, is_exterior = "Hospital corridor", "A long floor that shines, doors on both sides, and every second lamp is off.", False
    low, high, centre = [-1.5, 0.2, -8.8], [1.5, 2.45, 7.6], [0, 1.35, -1.5]
    mirror = None
    probes = {"low": [-1.5, 0.25, -8.9], "high": [1.5, 2.45, 4.9], "spacing": 0.6, "rays": 144, "patch": 0.3}
    marks = [mark("twelve", "At room twelve", -0.85, -0.75, 90), mark("middle", "Middle of the corridor", 0.55, -1.35, -60), mark("chairs", "By the chairs", 0.75, 1.55, -100), mark("deep", "Deep in the corridor", 0.2, -6.4, 0),
             mark("bed", "Beside the bed", -0.35, -3.6, 60), mark("wait", "On a chair", 1.27, 0.95, -90, "sit")]
    practicals = [practical("near", "Lamp in front", [0, 2.62, 2.2], [0, -1, 0], (0.3, 1.2), 2100, 4100, 160), practical("middle", "Lamp in the middle", [0, 2.62, -2.2], [0, -1, 0], (0.3, 1.2), 2100, 4100, 160),
                  practical("far", "Lamp at the end", [0, 2.62, -6.6], [0, -1, 0], (0.3, 1.2), 2100, 4100, 160), practical("room", "Light in room twelve", [-1.62, 1.55, -0.75], [1, -0.1, 0], (0.3, 0.7), 420, 2800, 165, shadow=False),
                  practical("exit", "Green sign over the way out", [0, 2.38, -8.85], [0, -0.2, 1], (0.5, 0.25), 90, 9000, 165, shadow=False)]

    def build(self, b, lib):
        low, high = (-1.7, 0, -9.0), (1.7, 2.7, 5.0)
        cream = lib.surface("beige_wall_001", tint=[0.94, 0.95, 0.88], paint="walls", metallic=0, roughness=0.8)
        sage = lib.surface("beige_wall_001", tint=[0.3, 0.47, 0.39], paint="lower walls", metallic=0, roughness=0.5)
        studio_room(b, low, high, lib.surface("terrazzo_tiles", tint=[0.74, 0.75, 0.7], paint="floor", roughness=0.3, metallic=0), plain("ceiling", [0.62, 0.63, 0.6], 0.95), cream, sage, 1.28, wall_tile=2.4, floor_tile=1.6)
        white, grey, steel = plain("white gloss", [0.7, 0.71, 0.67], 0.32, paint="doors"), plain("grey rubber", [0.1, 0.11, 0.11], 0.7), plain("brushed steel", [0.55, 0.55, 0.54], 0.35, 1.0)
        left, right = [-0.75, -5.4, 3.0], [-3.1, 2.6, -7.0]  # the middle of each door
        gaps = {"x": sorted((z - 0.58, z + 0.58) for z in left), "-x": sorted((z - 0.58, z + 0.58) for z in right)}
        along_walls(b, grey, low, high, 0.06, 0.12, 0.012, gaps=gaps, sides=("x", "-x"))
        along_walls(b, plain("line on the wall", [0.16, 0.25, 0.2], 0.5), low, high, 1.28, 0.03, 0.006, gaps=gaps, sides=("x", "-x"))
        # Handrails on both sides, wherever there is no door.
        wood = lib.surface("dark_wooden_planks", tint=[0.95, 0.68, 0.45], metallic=0, roughness=0.6)
        for side, x in (("x", -1.61), ("-x", 1.61)):
            edges = [low[2] + 0.1] + [v for g in gaps[side] for v in (g[0] - 0.08, g[1] + 0.08)] + [high[2] - 0.1]
            for a, c in zip(edges[::2], edges[1::2]):
                if c - a < 0.4:
                    continue
                b.boxes(wood, [((x, 0.92, (a + c) / 2), (0.045, 0.11, c - a))], item="handrails", tile=0.7)
                b.boxes(steel, [((x + (0.045 if x > 0 else -0.045), 0.92, z), (0.05, 0.03, 0.05)) for z in np.arange(a + 0.2, c, 0.9)], item="handrails", baked=False)
        for side, middles in (("x", left), ("-x", right)):
            for z in middles:
                self.door(b, side, z, white, steel, "room" if z == -0.75 else None)
        # Swing doors at the end, and the sign over them.
        for x in (-0.6, 0.6):
            b.boxes(white, [((x, 0.7, -8.96), (1.17, 1.4, 0.05)), ((x, 1.98, -8.96), (1.17, 0.24, 0.05)), ((x - 0.43, 1.63, -8.96), (0.31, 0.46, 0.05)), ((x + 0.43, 1.63, -8.96), (0.31, 0.46, 0.05))], item="swing doors")
            b.quads(plain("dark pane", [0.02, 0.028, 0.03], 0.06), [[(x - 0.28, 1.4, -8.955), (x + 0.28, 1.4, -8.955), (x + 0.28, 1.86, -8.955), (x - 0.28, 1.86, -8.955)]], item="swing doors", tile=0)
            b.boxes(steel, [((x, 0.22, -8.93), (1.1, 0.36, 0.008)), ((x + (0.5 if x < 0 else -0.5), 1.1, -8.925), (0.09, 0.3, 0.008))], item="swing doors", baked=False)
        b.boxes(grey, [((0, 1.05, -8.93), (0.016, 2.1, 0.012)), ((-1.21, 1.06, -8.95), (0.06, 2.12, 0.09)), ((1.21, 1.06, -8.95), (0.06, 2.12, 0.09)), ((0, 2.14, -8.95), (2.48, 0.06, 0.09))], item="swing doors")
        sign = {**painting(lib, "painted_way_out"), "model": "emissive", "emissive": [160, 190, 165], "practical": "exit"}
        picture(b, sign, "z", -8.885, 0, 2.4, 0.56, 0.28, "exit sign", casts=False, baked=False)
        b.boxes(grey, [((0, 2.4, -8.93), (0.6, 0.32, 0.08))], item="exit sign", baked=False)

        # The ceiling: a grid of tiles, lamps set into it.
        grid = plain("ceiling grid", [0.4, 0.41, 0.39], 0.6)
        b.boxes(grid, [((x, 2.695, -2.0), (0.02, 0.012, 14)) for x in (-1.2, -0.6, 0.0, 0.6, 1.2)] + [((0, 2.695, z), (3.4, 0.012, 0.02)) for z in np.arange(-8.8, 5, 0.6)], item="ceiling grid", casts=False, baked=False)
        for z, id in ((2.2, "near"), (-2.2, "middle"), (-6.6, "far")):
            b.boxes(plain("lamp frame", [0.6, 0.61, 0.58], 0.4), [((x, 2.675, z), (0.03, 0.05, 1.26)) for x in (-0.17, 0.17)] + [((0, 2.675, z + dz), (0.34, 0.05, 0.03)) for dz in (-0.63, 0.63)], item="ceiling lamps", casts=False, baked=False)
            b.quads(glowing(f"lamp panel {id}", [620, 680, 600], id), [[(-0.155, 2.668, z - 0.615), (0.155, 2.668, z - 0.615), (0.155, 2.668, z + 0.615), (-0.155, 2.668, z + 0.615)]], item="ceiling lamps", casts=False, baked=False)
        for z in (0.0, -4.4, 4.4):
            b.quads(plain("lamp that is off", [0.5, 0.52, 0.5], 0.25), [[(-0.155, 2.668, z - 0.615), (0.155, 2.668, z - 0.615), (0.155, 2.668, z + 0.615), (-0.155, 2.668, z + 0.615)]], item="ceiling lamps", casts=False, baked=False)

        # The wall behind the camera, for whoever looks the other way: a window by night, and two notice boards.
        pane, trim = plain("night pane", [0.01, 0.014, 0.022], 0.05), plain("white trim", [0.68, 0.68, 0.64], 0.4)
        for a in (-0.31, 0.31):
            picture(b, pane, "-z", 4.985, a, 1.62, 0.58, 1.3, "wild wall", baked=False)
        for a, y, w, h in ((0, 2.32, 1.36, 0.1), (0, 0.91, 1.44, 0.1), (-0.65, 1.62, 0.08, 1.4), (0.65, 1.62, 0.08, 1.4), (0, 1.62, 0.05, 1.4), (0, 1.8, 1.24, 0.04)):
            picture(b, trim, "-z", 4.98, a, y, w, h, "wild wall", baked=False)
        for a in (-1.17, 1.17):
            picture(b, plain("cork", [0.36, 0.22, 0.11], 0.95), "-z", 4.985, a, 1.62, 0.6, 0.8, "wild wall", baked=False)
        r = random.Random(8)
        for i in range(9):
            a, y = (-1.17 if i < 5 else 1.17) + r.uniform(-0.17, 0.17), 1.62 + r.uniform(-0.24, 0.24)
            picture(b, plain(f"notice {i % 4}", [[0.8, 0.79, 0.74], [0.75, 0.7, 0.45], [0.55, 0.68, 0.74], [0.78, 0.6, 0.55]][i % 4], 0.9), "-z", 4.98 - i * 0.0008, a, y, 0.15, 0.2, "wild wall", baked=False)

        # What stands about in a hospital at night.
        for i, z in enumerate((0.35, 0.95, 1.55)):
            b.place("plastic_monobloc_chair_01", 1.31, z, yaw=-90, item="chairs", budget=3000, scale=0.93)
        b.place("wheelchair_01", -1.2, 1.35, yaw=72, item="wheelchair", budget=12000)
        self.bed(b, lib, 1.12, -4.75)
        b.place("WetFloorSign_01", 0.35, -3.0, yaw=24, item="wet floor sign")
        bucket = plain("bucket", [0.05, 0.16, 0.34], 0.45)
        b.turned({**bucket, "doubleSided": True}, (-1.35, 0, -2.75), [(0.12, 0), (0.125, 0.01), (0.155, 0.28), (0.163, 0.285), (0.163, 0.3), (0.15, 0.3), (0.12, 0.04), (0.001, 0.035)], sides=36, item="bucket")
        tubes(b, plain("mop handle", [0.5, 0.36, 0.18], 0.6), [([(-1.32, 0.05, -2.78), (-1.63, 1.42, -3.02)], 0.012)], "bucket", 8)
        b.place("korean_public_payphone_01", 1.68, -0.6, y=1.02, yaw=-90, item="telephone", budget=9000, scale=0.8)
        b.place("korean_fire_extinguisher_01", 1.5, -1.75, yaw=-60, item="extinguisher", budget=4500)
        b.place("fire_alarm", -1.695, 0.35, y=1.5, yaw=90, item="fire alarm", budget=1800, scale=1.4)
        b.place("medical_box", -1.62, -3.4, y=1.55, yaw=-90, tilt=-90, item="medicine box", budget=3000, scale=0.9)
        b.place("vintage_crutches_01", -1.5, 2.1, yaw=88, tilt=-7, item="crutches", budget=4500)
        b.place("wall_clock", 1.69, 0.35, y=2.08, yaw=-90, item="clock", budget=3600, scale=1.2)
        b.place("clipboard", -1.625, -1.24, y=1.52, yaw=90, tilt=90, item="chart", budget=2500)
        b.place("potted_plant_02", -1.35, -7.8, item="plants", budget=9000, scale=0.95)

    @staticmethod
    def door(b, side, z, white, steel, lit):
        """A wide door with a narrow pane, for beds to go through."""
        x, s = (-1.7, 1) if side == "x" else (1.7, -1)

        def at(depth, y, along, size):
            return (x + s * depth, y, z + along), (size[0], size[1], size[2])

        b.boxes(white, [at(0.02, 0.6, 0, (0.05, 1.2, 1.02)), at(0.02, 1.98, 0, (0.05, 0.2, 1.02)), at(0.02, 1.54, -0.355, (0.05, 0.68, 0.31)), at(0.02, 1.54, 0.355, (0.05, 0.68, 0.31))], item="doors")
        b.boxes(plain("door frame", [0.34, 0.42, 0.37], 0.4), [at(0.03, 1.07, -0.55, (0.1, 2.14, 0.07)), at(0.03, 1.07, 0.55, (0.1, 2.14, 0.07)), at(0.03, 2.13, 0, (0.1, 0.07, 1.17))], item="doors")
        b.boxes(steel, [at(0.05, 0.2, 0, (0.008, 0.32, 0.94))], item="doors", baked=False)
        hand = 0.4 * s
        tubes(b, steel, [([(x + s * 0.045, 1.02, z + hand), (x + s * 0.1, 1.02, z + hand), (x + s * 0.1, 1.02, z + hand - 0.13 * s)], 0.01)], "doors", 8)
        material = glowing("pane of room twelve", [17, 11.5, 6.2], lit) if lit else plain("dark pane", [0.02, 0.028, 0.03], 0.06)
        wall(b, material, side, x + s * 0.012, z - 0.2, z + 0.2, 1.2, 1.88, item="doors", tile=0, casts=False, baked=False)
        b.boxes(plain("door number", [0.05, 0.09, 0.075], 0.4), [at(0.05, 1.98, -0.36 * s, (0.008, 0.12, 0.16))], item="doors", baked=False)
        if lit:
            letters(b, plain("door digits", [0.85, 0.84, 0.78], 0.5), "12", (x + s * 0.056, 1.98, z - 0.36 * s), side, 0.12, 0.004, "doors", casts=False)

    @staticmethod
    def bed(b, lib, x, z):
        """A bed on wheels, made and waiting."""
        steel, sheet_cloth = plain("bed steel", [0.62, 0.64, 0.64], 0.35, 0.7), lib.surface("cotton_jersey", tint=[0.82, 0.86, 0.86], model="fabric", metallic=0)
        ways = [([(x + dx, 0.42, z - 1.0), (x + dx, 0.42, z + 1.0)], 0.02) for dx in (-0.42, 0.42)] + [([(x + dx, 0.1, z + dz), (x + dx, 0.42, z + dz)], 0.018) for dx in (-0.4, 0.4) for dz in (-0.85, 0.85)]
        for dz, h in ((-1.0, 1.02), (1.0, 0.86)):
            ways += [([(x - 0.42, 0.42, z + dz), (x - 0.42, h, z + dz), (x + 0.42, h, z + dz), (x + 0.42, 0.42, z + dz)], 0.018)] + [([(x + dx, 0.45, z + dz), (x + dx, h, z + dz)], 0.009) for dx in (-0.21, 0, 0.21)]
        ways += [([(x - 0.46, 0.62, z - 0.35), (x - 0.46, 0.78, z - 0.35), (x - 0.46, 0.78, z + 0.45), (x - 0.46, 0.62, z + 0.45)], 0.011)]
        tubes(b, steel, ways, "bed")
        balls(b, plain("bed wheels", [0.05, 0.05, 0.05], 0.5), [(x + dx, 0.06, z + dz) for dx in (-0.4, 0.4) for dz in (-0.85, 0.85)], 0.06, "bed")
        b.boxes(sheet_cloth, [((x, 0.53, z), (0.84, 0.16, 1.94))], item="bed", tile=0.5)
        b.boxes(lib.surface("cotton_jersey", tint=[0.36, 0.5, 0.56], model="fabric", metallic=0), [((x, 0.6, z + 0.3), (0.88, 0.07, 1.3)), ((x - 0.435, 0.5, z + 0.3), (0.02, 0.24, 1.3))], item="bed", tile=0.45)
        b.boxes(sheet_cloth, [((x, 0.625, z - 0.36), (0.885, 0.04, 0.16)), ((x, 0.665, z - 0.74), (0.62, 0.12, 0.36), 0, 6)], item="bed", tile=0.4)


class School:
    name, note, is_exterior = "Classroom", "Nine small desks, a blackboard nobody wiped, and the drawings of a whole year.", False
    low, high, centre = [-3.8, 0.2, -2.8], [3.8, 3.05, 5.9], [0, 1.5, 0.2]
    facing = 180
    mirror = None
    probes = {"low": [-3.9, 0.2, -2.9], "high": [3.9, 3.1, 3.1], "spacing": 0.66, "rays": 144, "patch": 0.33}
    marks = [mark("desk", "At the teacher’s desk", 1.62, -0.95, -80), mark("board", "At the blackboard", 3.3, -0.2, -90), mark("pupil", "On a pupil’s chair", 0.2, -0.35, 90, "sit"), mark("window", "At the window", -0.35, -2.4, 40),
             mark("row", "Between the desks", -0.05, 0.42, 80), mark("door", "At the door", -3.3, 2.2, 90), mark("back", "In the last row", -3.35, 0.35, 90)]
    practicals = [practical("window", "Windows", [0, 1.9, -2.9], [0, 0, 1], (6.4, 1.9), 0, 6500, 170, window=True, shadow=True),
                  practical("left", "Ball lamps on the left", [-1.9, 2.66, 0.25], [0, -1, 0], (0.34, 0.34), 3000, 2950, 360), practical("right", "Ball lamps on the right", [1.9, 2.66, 0.25], [0, -1, 0], (0.34, 0.34), 3000, 2950, 360),
                  practical("reading", "Lamp on the teacher’s desk", [2.42, 1.16, -0.72], [-0.1, -1, 0.1], (0.12, 0.12), 420, 2700, 130), practical("street", "Street lamp outside", [-3.6, 4.6, -7.4], [0.42, -0.42, 0.8], (0.3, 0.3), 9000, 2300, 50)]

    def build(self, b, lib):
        low, high = (-4.0, 0, -3.0), (4.0, 3.3, 3.2)
        panes = [(-3.2, -1.4, 0.95, 2.85), (-0.9, 0.9, 0.95, 2.85), (1.4, 3.2, 0.95, 2.85)]
        above, below = lib.surface("beige_wall_001", tint=[0.95, 0.91, 0.79], paint="walls", metallic=0), lib.surface("beige_wall_001", tint=[0.36, 0.52, 0.55], paint="lower walls", metallic=0, roughness=0.5)
        studio_room(b, low, high, lib.surface("wood_floor", tint=[0.8, 0.68, 0.56], paint="floor", roughness=0.8, metallic=0), plain("ceiling", [0.74, 0.73, 0.69], 0.95), above, below, 0.93, {"z": panes}, wall_tile=2.2, floor_tile=2.4)
        wood, white, dark = lib.surface("dark_wooden_planks", tint=[0.95, 0.66, 0.42], metallic=0), plain("white trim", [0.72, 0.71, 0.66], 0.4, paint="trim"), plain("dark metal", [0.06, 0.065, 0.07], 0.45, 0.6)
        gaps = {"x": [(1.68, 2.72)]}
        along_walls(b, wood, low, high, 0.07, 0.14, 0.022, gaps=gaps), along_walls(b, wood, low, high, 0.93, 0.06, 0.025, gaps={"x": gaps["x"], "z": [(a - 0.06, c + 0.06) for a, c, _, _ in panes]})
        # Three tall windows, with radiators under them.
        bars = []
        for a, c, y0, y1 in panes:
            m, w = (a + c) / 2, c - a
            bars += [((m, y0 - 0.03, -2.95), (w + 0.2, 0.06, 0.26)), ((m, y1 + 0.05, -3.0), (w + 0.2, 0.1, 0.12)), ((a - 0.05, (y0 + y1) / 2, -3.0), (0.1, y1 - y0 + 0.1, 0.12)), ((c + 0.05, (y0 + y1) / 2, -3.0), (0.1, y1 - y0 + 0.1, 0.12)),
                     ((m, (y0 + y1) / 2, -3.02), (0.06, y1 - y0, 0.05)), ((m, 2.28, -3.02), (w, 0.06, 0.05))]
            b.boxes(white, [((m - w * 0.42 + i * w * 0.84 / 15, 0.5, -2.86), (0.05, 0.62, 0.11)) for i in range(16)] + [((m, 0.22, -2.86), (w * 0.86, 0.04, 0.06)), ((m, 0.78, -2.86), (w * 0.86, 0.04, 0.06))], item="radiators")
        b.boxes(white, bars, item="window frame")
        hang_view(b, "school")
        # The blackboard, and what is stuck beside it.
        z, y = -0.2, 1.66
        picture(b, painting(lib, "painted_blackboard"), "-x", 3.955, z, y, 3.2, 1.2, "blackboard")
        b.boxes(wood, [((3.965, y + 0.64, z), (0.05, 0.08, 3.36)), ((3.965, y - 0.64, z), (0.05, 0.08, 3.36)), ((3.965, y, z - 1.64), (0.05, 1.36, 0.08)), ((3.965, y, z + 1.64), (0.05, 1.36, 0.08)), ((3.9, y - 0.67, z), (0.13, 0.02, 3.2))], item="blackboard", tile=0.8)
        for i, tint in enumerate(([0.85, 0.85, 0.8], [0.85, 0.85, 0.8], [0.85, 0.72, 0.3], [0.8, 0.45, 0.45])):
            b.boxes(plain(f"chalk {i}", tint, 0.9), [((3.89, y - 0.652, z - 0.9 + i * 0.13), (0.012, 0.012, 0.075), 15 * i)], item="chalk", baked=False)
        b.boxes(plain("sponge", [0.6, 0.45, 0.16], 0.95), [((3.88, y - 0.64, z + 0.8), (0.07, 0.04, 0.13), 8)], item="chalk", baked=False)
        paper = painting(lib, "painted_drawings")

        def drawing(side, at, a, high_up, size, n, item="drawings"):
            picture(b, paper, side, at, a, high_up, size, size, item, ((n % 3) / 3, (n // 3) / 2, (n % 3 + 1) / 3, (n // 3 + 1) / 2), baked=False)

        drawing("-x", 3.985, 1.93, 1.72, 0.46, 0)
        cork = plain("cork", [0.36, 0.22, 0.11], 0.95)
        b.boxes(cork, [((-3.985, 1.72, -0.6), (0.02, 0.62, 3.9))], item="pin board"), b.boxes(wood, [((-3.98, 2.05, -0.6), (0.03, 0.04, 3.98)), ((-3.98, 1.39, -0.6), (0.03, 0.04, 3.98))], item="pin board", tile=0.8)
        for i, n in enumerate((3, 1, 5, 2, 4, 1, 3)):
            drawing("x", -3.968, 1.08 - i * 0.55, 1.72 + (0.03 if i % 2 else -0.03), 0.44, n)
        # The door, and hooks with a coat that somebody forgot.
        b.boxes(plain("door paint", [0.3, 0.44, 0.46], 0.4, paint="door"), [((-3.97, 1.04, 2.2), (0.05, 2.08, 0.94))], item="door")
        b.boxes(white, [((-3.96, 1.07, 1.69), (0.1, 2.14, 0.08)), ((-3.96, 1.07, 2.71), (0.1, 2.14, 0.08)), ((-3.96, 2.14, 2.2), (0.1, 0.08, 1.1))], item="door")
        b.boxes(plain("door panels", [0.24, 0.36, 0.38], 0.45), [((-3.942, h, 2.2 + dz), (0.012, tall, 0.33)) for dz in (-0.21, 0.21) for h, tall in ((0.55, 0.7), (1.45, 0.9))], item="door", baked=False)
        tubes(b, plain("brass", [0.66, 0.46, 0.18], 0.26, 1.0), [([(-3.94, 1.02, 1.84), (-3.89, 1.02, 1.84), (-3.89, 1.02, 1.95)], 0.011)], "door")

        # Desks in three rows look at the board.
        for row, z in enumerate((-1.75, -0.35, 1.05)):
            for column, x in enumerate((0.75, -0.75, -2.25)):
                b.place("SchoolDesk_01", x, z, yaw=90, item="desks", budget=4200)
                shift = {(1, 0): 0.0, (0, 1): 0.06, (2, 1): -0.05}.get((row, column), 0.02)
                b.place("SchoolChair_01", x - 0.56 + shift, z + (0.03 if row == 2 else 0), yaw=90 + {(2, 0): 12, (0, 2): -14}.get((row, column), 0), item="chairs", budget=3600, scale=0.95)
        b.place("metal_office_desk", 2.45, -0.35, yaw=90, item="teacher’s desk", budget=6500, scale=0.92)
        b.place("GreenChair_01", 3.3, 0.75, yaw=-120, item="teacher’s chair", budget=7000)
        b.place("desk_lamp_arm_01", 2.62, -0.95, y=0.727, yaw=-60, item="desk lamp", budget=5000)
        b.place("food_apple_01", 2.28, 0.1, y=0.727, item="apple", budget=900, scale=0.95)
        b.place("book_encyclopedia_set_01", 2.5, 0.35, y=0.727, yaw=80, item="books", budget=2400, scale=0.8)
        b.place("binder_notebook", 2.25, -0.4, y=0.727, yaw=95, item="exercise book", budget=2500)
        b.place("stationery_supplies", 2.4, -0.02, y=0.727, yaw=30, item="pencils", budget=1500, piece="pencilcup")
        sheet(b, paper, [(2.02, 0.7285, -0.22), (2.02, 0.7285, -0.56), (2.32, 0.7285, -0.58), (2.32, 0.7285, -0.24)], "drawings", (0, 0, 1 / 3, 1 / 2))
        b.place("wooden_bookshelf_worn", 3.68, 2.35, yaw=-90, item="bookshelf", budget=6500, scale=0.95)
        for h, dz in ((0.4, -0.3), (0.79, 0.1), (1.18, -0.2), (1.18, 0.35)):
            b.place("book_encyclopedia_set_01", 3.66, 2.35 + dz, y=h, yaw=-90, item="books", budget=2400, scale=0.9)
        globe = painting(lib, "painted_globe", roughness=0.35)
        g = kit.lathe([(math.sin(math.pi * i / 18) * 0.15, 0.15 - 0.15 * math.cos(math.pi * i / 18)) for i in range(19)], 36, 180)
        uv = np.stack([1 - g[3][:, 0], np.arccos(np.clip((g[0][:, 1] - 0.15) / 0.15, -1, 1)) / math.pi], 1)
        shape(b, globe, g[0] + np.array([3.62, 2.07, 2.02], np.float32), g[1], g[2], uv, g[4], "globe")
        tubes(b, dark, [([(3.62 + 0.18 * math.sin(t) * 0.5, 2.22 + 0.18 * math.cos(t), 2.02 + 0.18 * math.sin(t) * 0.86) for t in np.linspace(0.2, math.pi - 0.1, 14)], 0.006)], "globe"), b.turned(dark, (3.62, 1.96, 2.02), [(0.09, 0), (0.085, 0.012), (0.02, 0.03), (0.012, 0.1)], sides=28, item="globe", baked=False)
        for x, thing, scale in ((-2.3, "potted_plant_04", 1.0), (-1.9, "potted_plant_04", 0.85), (0.2, "vintage_microscope", 0.9), (2.7, "potted_plant_04", 1.1), (2.1, "ceramic_vase_01", 0.55)):
            b.place(thing, x, -2.88, y=0.95, yaw=x * 90, item="window sill", budget=3000, scale=scale)
        cloth = lib.surface("cotton_jersey", tint=[0.62, 0.06, 0.05], model="fabric", metallic=0, doubleSided=True)
        b.boxes(wood, [((-3.975, 1.62, 1.44), (0.02, 0.08, 0.36))], item="coat hooks"), tubes(b, dark, [([(-3.97, 1.62, a), (-3.91, 1.61, a), (-3.9, 1.64, a)], 0.006) for a in (1.32, 1.44, 1.56)], "coat hooks")
        coat = []
        for i in range(12):
            a, c = i / 12, (i + 1) / 12
            za, zc = 1.29 + 0.3 * a, 1.29 + 0.3 * c
            coat.append([(-3.93 + 0.02 * math.sin(c * 15), 0.92, zc + (zc - 1.44) * 0.35), (-3.93 + 0.02 * math.sin(a * 15), 0.92, za + (za - 1.44) * 0.35), (-3.9 + 0.012 * math.sin(a * 15), 1.6, 1.44 + (za - 1.44) * 0.4), (-3.9 + 0.012 * math.sin(c * 15), 1.6, 1.44 + (zc - 1.44) * 0.4)])
        b.quads(cloth, coat, item="coat", tile=0.5, baked=False)
        # Four opal balls on brass rods.
        for id, x in (("left", -1.9), ("right", 1.9)):
            for z in (-1.0, 1.5):
                tubes(b, plain("brass", [0.66, 0.46, 0.18], 0.26, 1.0), [([(x, 3.3, z), (x, 2.83, z)], 0.008), ([(x, 2.86, z), (x, 2.82, z)], [0.03, 0.05]), ([(x, 3.3, z), (x, 3.27, z)], 0.05)], "ball lamps")
                balls(b, glowing(f"ball lamp {id}", [270, 205, 140], id), [(x, 2.66, z)], 0.17, "ball lamps", sides=28, casts=False)
        # What hangs on the wall behind the camera.
        for i, n in enumerate((5, 0, 2, 4)):
            picture(b, paper, "-z", 3.185, -2.7 + i * 0.6, 1.75, 0.46, 0.46, "wild wall", ((n % 3) / 3, (n // 3) / 2, (n % 3 + 1) / 3, (n // 3 + 1) / 2), baked=False)


class Roof:
    name, note, is_exterior = "Rooftop", "Eleven storeys up: tar, a water tank, and the back of a hotel sign.", True
    low, high, centre = [-5.9, 0.2, -5.0], [5.9, 7.5, 10.7], [0, 1.6, -0.5]
    mirror = None
    facing = 250
    probes = {"low": [-6, 0.35, -5.2], "high": [6, 5.4, 7.6], "spacing": 1.1, "rays": 128, "patch": 0.55}
    marks = [mark("edge", "At the edge", -0.7, -4.35, 0), mark("sky", "Beside the skylight", -1.35, -0.9, 80), mark("vents", "Among the vents", 0.85, -1.25, -90), mark("pair", "Beside the roof door", 3.08, -2.1, 17), mark("whisper", "At the corner of the roof house", 3.3, -1.36, -163), mark("door", "At the roof door", 3.55, -1.15, -60), mark("tank", "Under the water tank", -3.4, -2.1, 50),
             mark("front", "Out in front", 0.3, 1.6, 180)]
    practicals = [practical("sign", "Hotel sign", [0.35, 2.2, -4.75], [0, -0.12, 1], (4.1, 1.1), 5200, 1150, 165), practical("door", "Lamp over the roof door", [3.75, 2.42, -1.62], [-0.15, -1, 0.25], (0.2, 0.2), 1500, 2700, 160),
                  practical("skylight", "Skylight", [-2.35, 0.55, 0.15], [0, 1, 0], (1.4, 0.8), 900, 3000, 165, shadow=False), practical("city", "Glow of the city", [0, 3.2, -11], [0, -0.05, 1], (16, 3), 9000, 2500, 170, shadow=False)]

    def build(self, b, lib):
        tar = lib.surface("bitumen", tint=[0.95, 0.95, 1.0], model="ground", wet=0.8)
        b.quads(tar, [[(-6.6, 0, 11), (6.6, 0, 11), (6.6, 0, -5.6), (-6.6, 0, -5.6)]], item="ground", tile=2.6)
        brick, coping = lib.surface("brick_wall_10", tint=[1.0, 0.9, 0.84], paint="walls", metallic=0), lib.surface("concrete_wall_008", tint=[0.62, 0.61, 0.6])
        b.boxes(brick, [((0, 0.45, -5.75), (13.4, 0.9, 0.3)), ((-6.75, 0.45, 2.7), (0.3, 0.9, 17.2)), ((6.75, 0.45, 2.7), (0.3, 0.9, 17.2)), ((0, 0.45, 11.15), (13.4, 0.9, 0.3))], item="parapet", tile=1.9)
        b.boxes(coping, [((0, 0.94, -5.75), (13.6, 0.08, 0.42)), ((-6.75, 0.94, 2.7), (0.42, 0.08, 16.5)), ((6.75, 0.94, 2.7), (0.42, 0.08, 16.5)), ((0, 0.94, 11.15), (13.6, 0.08, 0.42))], item="parapet", tile=1.4)
        # The city on all sides, painted once and hung four times.
        view, w, y0, y1 = backing_material(CITY), 17.5, -7.0, 10.5
        b.quads(view, [[(-w, y0, -w + 1), (w, y0, -w + 1), (w, y1, -w + 1), (-w, y1, -w + 1)], [(-w, y0, w), (-w, y0, -w), (-w, y1, -w), (-w, y1, w)], [(w, y0, -w), (w, y0, w), (w, y1, w), (w, y1, -w)],
                       [(w, y0, w + 3), (-w, y0, w + 3), (-w, y1, w + 3), (w, y1, w + 3)]], item="city", tile=0, casts=False, baked=False)
        rust, dark = plain("rusty iron", [0.13, 0.07, 0.045], 0.75, 0.3), plain("dark iron", [0.05, 0.052, 0.055], 0.55, 0.6)
        zinc = plain("zinc", [0.42, 0.44, 0.45], 0.42, 0.9)

        # The sign, seen from behind.
        width = letters(b, glowing("sign letters", [620, 34, 14], "sign"), "HOTEL", (0.35, 2.2, -5.3), "-z", 1.55, 0.05, "hotel sign", casts=False)
        x0, x1 = 0.35 - width / 2 - 0.25, 0.35 + width / 2 + 0.25
        frame = [([(x, 0.0, -5.12), (x, 3.05, -5.12)], 0.032) for x in np.linspace(x0, x1, 6)] + [([(x0, y, -5.12), (x1, y, -5.12)], 0.024) for y in (1.12, 1.74, 2.66, 3.0)]
        frame += [([(x, 2.6, -5.12), (x, 0.02, -3.95)], 0.026) for x in np.linspace(x0, x1, 6)[[0, 2, 3, 5]]] + [([(a, 1.12, -5.12), (c, 3.0, -5.12)], 0.014) for a, c in zip(np.linspace(x0, x1, 6), np.linspace(x0, x1, 6)[1:])]
        tubes(b, dark, frame, "hotel sign", 8)
        b.place("power_box_01", x1 + 0.02, -5.06, y=1.05, item="switch box", budget=4000, scale=0.8)

        # The little house over the stairs.
        b.boxes(brick, [((4.75, 1.3, -2.9), (2.6, 2.6, 2.3))], item="stairhead", tile=1.9), b.boxes(coping, [((4.75, 2.66, -2.9), (2.9, 0.12, 2.6))], item="stairhead", tile=1.4)
        steel = plain("steel door", [0.23, 0.27, 0.24], 0.5, 0.3, paint="door")
        b.boxes(steel, [((3.98, 1.03, -1.735), (0.94, 2.06, 0.05))], item="roof door"), b.boxes(dark, [((3.48, 1.05, -1.72), (0.07, 2.1, 0.1)), ((4.48, 1.05, -1.72), (0.07, 2.1, 0.1)), ((3.98, 2.1, -1.72), (1.07, 0.07, 0.1)), ((3.98, 0.03, -1.6), (1.1, 0.06, 0.3)),
                                                                                                ((3.98, 0.3, -1.7), (0.8, 0.42, 0.012))], item="roof door")
        b.place("industrial_wall_lamp", 3.75, -1.745, y=2.42, item="lamp over the door", scale=1.15, casts=False)
        b.quads(glowing("door lamp glow", [1800, 1100, 480], "door"), [[(3.67, 2.41, -1.56), (3.83, 2.41, -1.56), (3.83, 2.41, -1.7), (3.67, 2.41, -1.7)]], item="lamp over the door", casts=False, baked=False)
        b.place("security_camera_01", 3.2, -1.72, y=2.3, yaw=-40, item="camera", budget=4000, scale=0.9)

        # The water tank on its legs.
        tx, tz, base = -4.55, -3.55, 2.0
        boards = lib.surface("dark_wooden_planks", tint=[0.72, 0.6, 0.5], metallic=0)
        spun(b, boards, (tx, base, tz), [(1.18, 0), (1.18, 1.95)], 7, "water tank", turn_boards=True), spun(b, lib.surface("corrugated_iron", tint=[0.55, 0.52, 0.5]), (tx, base + 1.93, tz), [(1.32, 0), (0.05, 0.62), (0.001, 0.64)], 6, "water tank")
        spun(b, rust, (tx, base - 0.06, tz), [(0.001, 0), (1.24, 0), (1.24, 0.07), (1.18, 0.07)], 1, "water tank")
        for h in (0.25, 0.75, 1.25, 1.7):
            spun(b, dark, (tx, base + h, tz), [(1.181, 0), (1.2, 0.005), (1.2, 0.05), (1.181, 0.055)], 1, "water tank", baked=False)
        feet = [(tx + dx, tz + dz) for dx, dz in ((-0.85, -0.85), (0.85, -0.85), (0.85, 0.85), (-0.85, 0.85))]
        b.boxes(rust, [((x, base / 2 - 0.03, z), (0.11, base - 0.06, 0.11)) for x, z in feet] + [((tx, base - 0.13, tz + dz), (2.3, 0.14, 0.1)) for dz in (-0.85, 0, 0.85)], item="water tank")
        tubes(b, rust, [([(x, 0.15, z), (u, base - 0.25, v)], 0.018) for (x, z), (u, v) in zip(feet, feet[1:] + feet[:1])] + [([(u, 0.15, v), (x, base - 0.25, z)], 0.018) for (x, z), (u, v) in zip(feet, feet[1:] + feet[:1])]
              + [([(tx + 1.1, 0, tz + 0.75), (tx + 1.1, base + 2.0, tz + 0.75)], 0.018), ([(tx + 0.78, 0, tz + 1.05), (tx + 0.78, base + 2.0, tz + 1.05)], 0.018)] + [([(tx + 1.1, h, tz + 0.75), (tx + 0.78, h, tz + 1.05)], 0.012) for h in np.arange(0.35, 3.9, 0.33)]
              + [([(tx, base, tz), (tx, 0, tz)], 0.06)], "water tank", 8)

        # Ducts, vents and machines that breathe for the house below.
        for x in (1.65, 2.85):
            b.place("modular_airduct_rectangular_01", x, -3.55, y=0.42, yaw=90, item="air duct", budget=3200, piece="double_01")
        b.place("modular_airduct_rectangular_01", 0.72, -3.55, y=0.42, yaw=-90, item="air duct", budget=3400, piece="bend_02")
        b.boxes(dark, [((x, 0.2, -3.55), (0.06, 0.42, 0.7)) for x in (1.2, 2.25, 3.2)], item="air duct", baked=False)
        for x, z, h, r in ((1.75, -1.95, 0.75, 0.15), (2.45, -2.15, 0.5, 0.12), (-1.0, -3.6, 0.9, 0.17)):
            spun(b, zinc, (x, 0, z), [(r + 0.05, 0), (r, 0.03), (r, h), (r * 1.9, h + 0.04), (r * 2.0, h + 0.1), (r * 1.2, h + 0.24), (0.001, h + 0.28)], 1, "vents")
        b.place("exterior_aircon_unit", 5.35, 0.65, y=0.42, yaw=-90, item="air conditioner", budget=8000, piece="rusted"), b.place("exterior_aircon_unit", 5.35, 1.7, y=0.42, yaw=-90, item="air conditioner", budget=8000, piece="exterior_aircon_unit")
        b.boxes(dark, [((5.35, 0.2, z), (0.5, 0.4, 0.07)) for z in (0.35, 0.95, 1.4, 2.0)], item="air conditioner", baked=False)
        tubes(b, plain("pipe wrap", [0.3, 0.29, 0.27], 0.8), [([(5.5, 0.5, 0.2), (5.5, 0.12, 0.0), (5.5, 0.12, -1.7)], 0.035), ([(5.35, 0.5, 2.15), (5.35, 0.12, 2.4), (6.6, 0.12, 2.4)], 0.035)], "air conditioner")
        # A skylight with somebody still at work under it.
        sx, sz = -2.35, 0.15
        b.boxes(coping, [((sx, 0.16, sz + dz), (1.9, 0.32, 0.12)) for dz in (-0.56, 0.56)] + [((sx + dx, 0.16, sz), (0.12, 0.32, 1.0)) for dx in (-0.89, 0.89)], item="skylight", tile=1.4)
        glass = glowing("skylight glass", [26, 17, 8.5], "skylight")
        top = [(sx - 0.86, 0.32, sz + 0.53), (sx + 0.86, 0.32, sz + 0.53), (sx + 0.6, 0.62, sz), (sx - 0.6, 0.62, sz)]
        b.quads(glass, [top, [(2 * sx - x, y, 2 * sz - z) for x, y, z in top], [(sx + 0.86, 0.32, sz + 0.53), (sx + 0.86, 0.32, sz - 0.53), (sx + 0.6, 0.62, sz), (sx + 0.6, 0.62, sz)], [(sx - 0.86, 0.32, sz - 0.53), (sx - 0.86, 0.32, sz + 0.53), (sx - 0.6, 0.62, sz), (sx - 0.6, 0.62, sz)]], item="skylight", casts=False, baked=False)
        ribs = [([(sx - 0.6, 0.625, sz), (sx + 0.6, 0.625, sz)], 0.016)]
        for i in range(5):
            t = i / 4
            ribs += [([(sx - 0.86 + 1.72 * t, 0.325, sz + dz), (sx - 0.6 + 1.2 * t, 0.625, sz)], 0.012) for dz in (-0.53, 0.53)]
        tubes(b, dark, ribs, "skylight", 6)
        # Two chairs, a crate, and what is left of an evening.
        b.place("plastic_monobloc_chair_01", 2.35, 0.95, yaw=-150, item="chairs", budget=3000), b.place("plastic_monobloc_chair_01", 3.5, 0.7, yaw=-20, item="chairs", budget=3000)
        b.place("wooden_crate_01", 2.95, 0.2, yaw=20, item="crates"), b.place("wine_bottles_01", 2.95, 0.2, y=0.46, yaw=40, item="bottles", budget=6000, scale=0.85)
        b.place("metal_trash_can", -5.7, 1.3, yaw=60, item="bin", budget=6000, piece=("metal_trash_can", "lid", "handle_left", "handle_right")), b.place("wooden_crate_02", -5.8, -0.6, yaw=8, item="crates"), b.place("plastic_crate_01", -5.75, -0.55, y=0.46, yaw=-12, item="crates", budget=3000)
        # An aerial, and a line that somebody dries shirts on.
        ax, az = 5.8, -2.4
        tubes(b, zinc, [([(ax, 2.7, az), (ax, 5.2, az)], 0.02), ([(ax - 0.75, 5.0, az), (ax + 0.75, 5.0, az)], 0.012)] + [([(ax - 0.65 + i * 0.22, 5.0, az - 0.32 + i * 0.025), (ax - 0.65 + i * 0.22, 5.0, az + 0.32 - i * 0.025)], 0.006) for i in range(7)], "aerial", 6)
        tubes(b, dark, [([(-6.45, 0, 3.0), (-6.45, 2.3, 3.0)], 0.025), ([(-6.45, 0, 6.6), (-6.45, 2.3, 6.6)], 0.025), ([(-6.45, 2.25, 3.0 + i * 0.36) for i in range(11)], 0.005)], "washing line", 6)


def spun(b, material, centre, profile, wrap, item, sides=48, casts=True, baked=True, turn_boards=False):
    """A shape spun round an upright axis, with its surface repeated `wrap` times on the way round. Boards stand upright on it."""
    position, normal, tangent, uv, triangles = kit.lathe(profile, sides)
    around = uv * np.array([wrap, 1], np.float32)
    shape(b, material, position + np.asarray(centre, np.float32), normal, tangent, around[:, ::-1] if turn_boards else around, triangles, item, casts, baked)


def pillow(b, material, centre, size, yaw=0, tilt=0, item="cushions", tile=0.5):
    """A stuffed cushion that stands upright: thick in the middle, thin at the seam, with corners that stick out a little."""
    n, (w, h, t) = 13, size
    u, v = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, n))
    x, y, z = u * w / 2 * (1 - 0.07 * (1 - v * v)), v * h / 2 * (1 - 0.07 * (1 - u * u)), t / 2 * ((1 - u ** 4) * (1 - v ** 4)) ** 0.55
    a, c = math.radians(yaw), math.radians(tilt)
    turn = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]) @ np.array([[1, 0, 0], [0, math.cos(c), -math.sin(c)], [0, math.sin(c), math.cos(c)]])
    for side in (1, -1):
        p = np.stack([x, y, z * side], 2)
        normal = np.cross(np.gradient(p, axis=1), np.gradient(p, axis=0)) * side
        normal /= np.linalg.norm(normal, axis=2, keepdims=True) + 1e-9
        i = np.arange(n * n).reshape(n, n)
        q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], 2).reshape(-1, 4)
        faces = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        shape(b, material, p.reshape(-1, 3) @ turn.T + np.array(centre), normal.reshape(-1, 3) @ turn.T, np.tile(turn @ np.array([1.0, 0, 0]), (n * n, 1)), np.stack([u * w / 2 / tile, v * h / 2 / tile], 2).reshape(-1, 2), faces if side == 1 else faces[:, ::-1], item)


def pointed(width, spring, rise, steps=14):
    """Half of a Persian arch, from the foot of its curve to the point, as (distance from the middle, height)."""
    out = []
    for i in range(steps + 1):
        t = i / steps
        out.append((width / 2 * (1 - t), spring + rise * (0.8 * (1 - (1 - t) ** 1.9) ** 0.56 + 0.2 * t)))
    return out


def rounded(width, spring, rise, steps=14):
    """Half of a round arch, like `pointed`."""
    return [(width / 2 * math.cos(math.pi / 2 * i / steps), spring + rise * math.sin(math.pi / 2 * i / steps)) for i in range(steps + 1)]


def arcade(b, brick, reveal, side, at, a0, a1, height, arches, item="walls", tile=1.5, base=0.0, bow=pointed):
    """A wall with arches in it: (middle, width, spring, rise, depth, back). `back` is what one sees in the arch, and `bow`
    its form."""
    behind = -1 if side in ("z", "x") else 1
    faces, soffits = [], []

    def face(points):
        """Corners by (a, y), anticlockwise for somebody to whom `a` grows to the right."""
        flipped = side in ("x", "-z")
        return [place_on(side, at, a, y) for a, y in (points[::-1] if flipped else points)]

    def inside(p, q, depth):
        (a, y), (c, z) = p, q
        deep = at + behind * depth
        quad = [place_on(side, at, a, y), place_on(side, at, c, z), place_on(side, deep, c, z), place_on(side, deep, a, y)]
        return quad if side in ("z", "-x") else quad[::-1]

    x = a0
    for middle, width, spring, rise, depth, back in sorted(arches, key=lambda arch: arch[0]):
        left, right = middle - width / 2, middle + width / 2
        faces.append(face([(x, base), (left, base), (left, height), (x, height)]))
        half = bow(width, spring, rise)
        curve = [(middle - d, y) for d, y in half] + [(middle + d, y) for d, y in half[::-1][1:]]
        for p, q in zip(curve, curve[1:]):
            faces.append(face([p, q, (q[0], height), (p[0], height)]))
        rim = [(left, base), *curve, (right, base)]
        # The underside of the arch looks into it.
        soffits += [inside(q, p, depth) for p, q in zip(rim, rim[1:])]
        if back is not None:
            deep = at + behind * depth
            top = spring + rise
            corners = [(left, base), (right, base), (right, top), (left, top)]
            b.quads(back, [[place_on(side, deep, a, y) for a, y in (corners if side in ("z", "-x") else [corners[1], corners[0], corners[3], corners[2]])]], item=item, tile=tile)
        x = right
    faces.append(face([(x, base), (a1, base), (a1, height), (x, height)]))
    b.quads(brick, faces, item=item, tile=tile), b.quads(reveal, soffits, item=item, tile=tile)


def bare_tree(x, y, z, seed, height=3.6, girth=0.1):
    """Branches of a tree in winter, and the places at the ends of its twigs."""
    r, ways, ends = random.Random(seed), [], []

    def grow(at, way, length, thick, level):
        points, radii, steps = [np.array(at, float)], [thick], 5
        d = np.array(way, float)
        for i in range(steps):
            d = d + np.array([r.gauss(0, 0.13), r.gauss(0.03, 0.06), r.gauss(0, 0.13)]) * (0.6 if level == 0 else 1)
            d /= np.linalg.norm(d)
            points.append(points[-1] + d * length / steps)
            radii.append(thick * (1 - 0.42 * (i + 1) / steps))
        ways.append((points, radii))
        if level == 4:
            ends.extend(points[2:])
            return
        for k in range((4, 3, 3, 3)[level]):
            t = r.randint(2, steps) if level else r.randint(3, steps)
            turn = r.uniform(0, 2 * math.pi) if level else k * 1.57 + r.uniform(-0.4, 0.4)
            side = np.array([math.cos(turn), r.uniform(-0.1, 0.55), math.sin(turn)])
            grow(points[t], d * 0.62 + side * 0.85, length * r.uniform(0.5, 0.68), radii[t] * 0.66, level + 1)

    grow((x, y, z), (0.04, 1, 0.05), height * 0.5, girth, 0)
    return ways, ends


class Yard:
    name, note, is_exterior = "Courtyard house", "Brick arches round a pool, a window of coloured glass, and a tree that keeps its fruit in winter.", True
    low, high, centre = [-4.2, 0.2, -5.4], [4.2, 7.0, 9.7], [0, 1.5, -1.5]
    mirror = None
    facing, sun = 240, {"latitude": 32, "dayOfYear": 355}
    probes = {"low": [-4.2, 0.3, -5.4], "high": [4.2, 4.6, 8.4], "spacing": 0.95, "rays": 128, "patch": 0.5}
    marks = [mark("gate", "At the gate", 3.35, 1.0, -110), mark("pool", "By the pool", -0.7, 1.55, 100), mark("bench", "On the wooden bed", 2.06, -2.3, -90, "sit"), mark("path", "Between the pool and the bed", 1.68, -1.22, -120), mark("beside", "Between the pool and the steps", -0.12, -2.05, 90), mark("tree", "Under the tree", -2.35, -1.2, 60), mark("near", "Near the wooden bed", 0.72, -1.72, 60), mark("shade", "In the shade of the tree", -1.4, -0.72, -117),
             mark("steps", "On the steps", 0.0, -3.25, 0, y=0.17), mark("middle", "Middle of the courtyard", 0.75, 1.9, 0)]
    practicals = [practical("glass", "Coloured window", [0, 1.75, -5.25], [0, -0.1, 1], (2.9, 1.9), 2600, 2350, 165, many=True), practical("lamp", "Oil lamp", [3.72, 0.86, -2.95], [0, -1, 0], (0.1, 0.16), 330, 1950, 360),
                  practical("bulbs", "String of bulbs", [0.1, 3.05, -1.4], [0, -1, 0], (3, 0.2), 1100, 2350, 360, shadow=False, many=True), practical("lantern", "Lantern at the gate", [4.05, 2.35, -0.15], [-1, -0.5, 0.2], (0.14, 0.2), 420, 2100, 360),
                  practical("candles", "Candles on the pool", [0.0, 0.42, 0.0], [0, 1, 0], (1.4, 0.8), 110, 1850, 360, shadow=False, many=True)]

    def build(self, b, lib):
        x0, x1, z0, z1, h = -4.5, 4.5, -5.6, 10.0, 4.3
        brick = lib.surface("yellow_brick", tint=[1.0, 0.86, 0.7], paint="walls", metallic=0)
        clay = lib.surface("grey_plaster_03", tint=[1.0, 0.88, 0.72], paint="plaster", metallic=0)
        paving = lib.surface("square_brick_paving", tint=[1.35, 1.1, 0.86], model="ground", wet=0.55)
        stone = lib.surface("concrete_wall_008", tint=[0.8, 0.76, 0.68], metallic=0)
        old_wood, tiles = lib.surface("dark_wooden_planks", tint=[0.72, 0.5, 0.34], metallic=0), painting(lib, "painted_star_tiles", roughness=0.28)
        turquoise = plain("turquoise paint", [0.03, 0.27, 0.29], 0.45, paint="doors")
        b.quads(paving, [[(x0 - 0.4, 0, z1 + 0.4), (x1 + 0.55, 0, z1 + 0.4), (x1 + 0.55, 0, -3.9), (x0 - 0.4, 0, -3.9)]], item="ground", tile=2.0)

        # The house, on its terrace.
        up = 0.4
        b.quads(paving, [[(x0 - 0.4, up, -3.9), (x1 + 0.4, up, -3.9), (x1 + 0.4, up, z0 - 0.6), (x0 - 0.4, up, z0 - 0.6)]], item="terrace", tile=2.0), b.quads(brick, [[(x0, 0, -3.9), (x1, 0, -3.9), (x1, up, -3.9), (x0, up, -3.9)]], item="terrace", tile=1.5)
        b.boxes(stone, [((0, up - 0.02, -3.88), (9.0, 0.06, 0.1)), ((0, 0.085, -3.55), (1.9, 0.17, 0.62)), ((0, 0.27, -3.78), (1.9, 0.2, 0.3))], item="steps", tile=1.2)
        dark = plain("dark inside", [0.02, 0.017, 0.014], 0.9)
        arcade(b, brick, clay, "z", z0, x0, x1, h, [(0, 3.3, 2.75, 0.85, 0.34, None), (-3.2, 1.35, 2.2, 0.5, 0.28, clay), (3.2, 1.35, 2.2, 0.5, 0.28, clay)], base=up)
        self.window(b, lib, z0 - 0.3, up, old_wood, tiles)
        for x, lit in ((-3.2, False), (3.2, True)):
            self.door(b, x, z0 - 0.24, up, turquoise, dark, lit)
        b.quads(tiles, [[(x0, 3.78, z0 + 0.012), (x1, 3.78, z0 + 0.012), (x1, 4.06, z0 + 0.012), (x0, 4.06, z0 + 0.012)]], item="tile frieze", tile=0.56)
        # The walls of the courtyard. The right one has the gate.
        arcade(b, brick, clay, "x", x0, z0, z1, h, [(z, 1.95, 1.75, 0.62, 0.2, clay) for z in (-2.4, 0.2, 2.8, 5.4, 8.0)])
        arcade(b, brick, clay, "-x", x1, z0, z1, h, [(z, 1.95, 1.75, 0.62, 0.2, clay) for z in (-3.0, 3.6, 6.2, 8.8)] + [(0.75, 1.75, 2.0, 0.62, 0.55, None)])
        arcade(b, brick, clay, "-z", z1, x0, x1, h, [(x, 1.95, 1.75, 0.62, 0.2, clay) for x in (-3.0, 0.0, 3.0)])
        self.gate(b, x1 + 0.5, 0.75, old_wood)
        for y, deep, tall in ((3.62, 0.09, 0.07), (4.1, 0.09, 0.07), (4.24, 0.17, 0.09), (4.36, 0.26, 0.09)):
            b.boxes(brick, [((0, y, z0 + deep / 2), (9.0, tall, deep)), ((x0 + deep / 2, y, (z0 + z1) / 2), (deep, tall, z1 - z0)), ((x1 - deep / 2, y, (z0 + z1) / 2), (deep, tall, z1 - z0)), ((0, y, z1 - deep / 2), (9.0, tall, deep))], item="cornice", tile=1.5)
        b.boxes(brick, [((a, 4.165, z0 + 0.07), (0.1, 0.07, 0.14)) for a in np.arange(x0 + 0.1, x1, 0.21)] + [((x, 4.165, a), (0.14, 0.07, 0.1)) for x in (x0 + 0.07, x1 - 0.07) for a in np.arange(z0 + 0.1, 5.0, 0.21)], item="cornice", tile=1.5, baked=False)
        # Beyond the roof: a wind tower, a dome, and the mountains with evening behind them.
        self.beyond(b, lib, brick, clay)

        # The pool in the middle, with candles and pomegranates on it.
        px, pz, w, d = 0.0, 0.0, 1.1, 0.75
        b.boxes(stone, [((px, 0.17, pz + s * (d + 0.13)), (2 * w + 0.52, 0.34, 0.26)) for s in (-1, 1)] + [((px + s * (w + 0.13), 0.17, pz), (0.26, 0.34, 2 * d)) for s in (-1, 1)], item="pool", tile=1.2)
        b.quads(tiles, [[(px - w, -0.3, pz - d), (px + w, -0.3, pz - d), (px + w, 0.34, pz - d), (px - w, 0.34, pz - d)], [(px + w, -0.3, pz + d), (px - w, -0.3, pz + d), (px - w, 0.34, pz + d), (px + w, 0.34, pz + d)],
                        [(px - w, -0.3, pz + d), (px - w, -0.3, pz - d), (px - w, 0.34, pz - d), (px - w, 0.34, pz + d)], [(px + w, -0.3, pz - d), (px + w, -0.3, pz + d), (px + w, 0.34, pz + d), (px + w, 0.34, pz - d)]], item="pool", tile=0.56)
        b.quads(plain("water", [0.008, 0.045, 0.05], 0.045), [[(px - w, 0.25, pz + d), (px + w, 0.25, pz + d), (px + w, 0.25, pz - d), (px - w, 0.25, pz - d)]], item="water", tile=2)
        r = random.Random(5)
        flames, wax = glowing("candle flames", [2300, 1050, 260], "candles"), plain("wax", [0.8, 0.72, 0.55], 0.5)
        flames["doubleSided"] = True
        tongues = []
        for x, z in ((-0.8, 0.3), (-0.5, -0.4), (-0.05, 0.4), (0.35, -0.2), (0.75, 0.3), (0.85, -0.45)):
            b.turned(plain("clay bowl", [0.4, 0.16, 0.08], 0.7), (x, 0.235, z), [(0.03, 0), (0.06, 0.012), (0.072, 0.035), (0.068, 0.036), (0.05, 0.02)], sides=24, item="candles", baked=False), b.turned(wax, (x, 0.25, z), [(0.03, 0), (0.03, 0.045), (0.001, 0.043)], sides=16, item="candles", baked=False)
            for turn in (0.3, 1.9):
                dx, dz = 0.009 * math.cos(turn), 0.009 * math.sin(turn)
                tongues.append([(x - dx, 0.297, z - dz), (x + dx, 0.297, z + dz), (x + dx * 0.2, 0.34, z + dz * 0.2), (x - dx * 0.2, 0.34, z - dz * 0.2)])
        b.quads(flames, tongues, item="candles", casts=False, baked=False)
        for x, z in ((-0.92, -0.1), (-0.28, 0.02), (0.1, -0.52), (0.55, 0.5), (0.95, 0.02)):
            b.place("food_pomegranate_01", x, z, y=0.195, yaw=r.uniform(0, 360), tilt=r.uniform(-30, 30), item="pomegranates", budget=1100, scale=0.95)
        self.bed(b, lib, 3.1, -2.55, old_wood)
        self.tree(b, lib, -3.05, -2.3, brick)
        self.bulbs(b)

        # Pots along the wall, and what somebody works with.
        for x, z, scale, yaw in ((-1.35, -3.35, 1.0, 0), (1.35, -3.4, 0.9, 80), (-4.0, 0.95, 1.05, 200)):
            b.place("potted_plant_02", x, z, yaw=yaw, item="plants", budget=8000, scale=scale)
        for x, z, scale in ((-1.75, 1.0, 1.5), (-1.62, -1.0, 1.35), (1.72, 1.05, 1.4)):
            b.place("planter_pot_clay", x, z, yaw=x * 70, item="pots", budget=1800, scale=scale)
        b.place("ceramic_pot", -4.0, 3.6, yaw=30, item="pots", budget=2500, scale=1.25)
        b.place("watering_can_metal_01", -2.0, 0.55, yaw=140, item="watering can", budget=3500, scale=1.2)
        b.place("wooden_broom", 4.32, -1.05, yaw=-90, tilt=-9, y=0.12, item="broom", budget=2600), b.place("wooden_ladder", -3.85, 5.2, yaw=70, item="ladder", budget=3500, scale=1.4)
        b.place("wooden_bucket_02", -3.55, -0.75, yaw=20, item="bucket", budget=3000, scale=0.8)

    @staticmethod
    def window(b, lib, z, up, wood, tiles):
        """Five leaves of coloured glass with a lamp-lit room behind them, and a field of tiles over them."""
        width, height = 3.1, 2.15
        leaf = width / 5
        b.quads(plain("dark inside", [0.02, 0.017, 0.014], 0.9), [[(-1.7, up, z - 0.03), (1.7, up, z - 0.03), (1.7, up + 3.4, z - 0.03), (-1.7, up + 3.4, z - 0.03)]], item="coloured window", tile=0, baked=False)
        for i, share in enumerate((0.5, 0.86, 1.0, 0.74, 0.42)):
            # The lamp stands behind the third leaf, so the outer ones are darker.
            glass = {**painting(lib, "painted_coloured_glass"), "name": f"coloured glass {i}", "model": "emissive", "emissive": [30 * share, 21 * share, 13 * share], "practical": "glass"}
            picture(b, glass, "z", z, -width / 2 + leaf * (i + 0.5), up + 0.1 + height / 2, leaf - 0.05, height - 0.1, "coloured window", casts=False, baked=False)
        b.boxes(wood, [((-width / 2 + leaf * i, up + height / 2 + 0.06, z + 0.03), (0.075, height + 0.1, 0.09)) for i in range(6)] + [((0, up + 0.06, z + 0.03), (width + 0.1, 0.13, 0.1)), ((0, up + height + 0.11, z + 0.04), (width + 0.16, 0.12, 0.13))], item="coloured window", tile=0.8)
        b.quads(tiles, [[(-1.68, up + height + 0.1, z + 0.005), (1.68, up + height + 0.1, z + 0.005), (1.68, up + 3.3, z + 0.005), (-1.68, up + 3.3, z + 0.005)]], item="coloured window", tile=0.56)

    @staticmethod
    def door(b, x, z, up, paint, dark, lit):
        """Two narrow leaves with panes in their upper half."""
        b.boxes(paint, [((x + s * 0.27, up + 0.42, z + 0.03), (0.5, 0.8, 0.05)) for s in (-1, 1)] + [((x + s * 0.27 + t * 0.215, up + 1.42, z + 0.03), (0.07, 1.2, 0.05)) for s in (-1, 1) for t in (-1, 1)]
                + [((x + s * 0.27, up + y, z + 0.03), (0.5, 0.07, 0.05)) for s in (-1, 1) for y in (0.86, 1.22, 1.6, 2.0)] + [((x + s * 0.57, up + 1.03, z + 0.02), (0.07, 2.08, 0.09)) for s in (-1, 1)] + [((x, up + 2.07, z + 0.02), (1.22, 0.08, 0.09))], item="doors")
        b.quads(glowing("warm pane", [2.6, 1.35, 0.45], "glass") if lit else dark, [[(x - 0.52, up + 0.84, z + 0.015), (x + 0.52, up + 0.84, z + 0.015), (x + 0.52, up + 2.03, z + 0.015), (x - 0.52, up + 2.03, z + 0.015)]], item="doors", tile=0, casts=False, baked=False)

    @staticmethod
    def gate(b, x, z, wood):
        """Two heavy leaves with rows of nails. One of them has not been closed for ten years."""
        iron = plain("old iron", [0.07, 0.065, 0.06], 0.6, 0.7)
        b.quads(plain("lane outside", [0.05, 0.047, 0.045], 0.95), [[(x + 1.6, 0, z - 2.4), (x + 1.6, 0, z + 2.4), (x + 1.6, 3.2, z + 2.4), (x + 1.6, 3.2, z - 2.4)]], item="lane", tile=0)
        b.quads(plain("lane floor", [0.07, 0.06, 0.05], 0.95), [[(x - 0.55, 0.002, z + 2.4), (x + 1.6, 0.002, z + 2.4), (x + 1.6, 0.002, z - 2.4), (x - 0.55, 0.002, z - 2.4)]], item="lane", tile=0)
        a = math.radians(62)
        closed = [((x, 1.08, z + 0.42), (0.075, 2.16, 0.82))]
        ajar = [((x + 0.41 * math.sin(a), 1.08, z - 0.84 + 0.41 * math.cos(a)), (0.075, 2.16, 0.82), math.degrees(a))]
        b.boxes(wood, closed + ajar, item="gate", tile=0.9), b.boxes(wood, [((x, 1.1, z + s * 0.88), (0.12, 2.2, 0.09)) for s in (-1, 1)] + [((x, 2.24, z), (0.14, 0.12, 1.85))], item="gate", tile=0.9)
        nails = [(x - 0.042, y, z + 0.1 + i * 0.13) for y in (0.35, 0.85, 1.35, 1.85) for i in range(6)]
        balls(b, iron, nails, 0.02, "gate", 8), b.boxes(iron, [((x - 0.045, y, z + 0.42), (0.012, 0.06, 0.8)) for y in (0.35, 0.85, 1.35, 1.85)], item="gate", baked=False)
        tubes(b, iron, [([(x - 0.06, 1.12 + 0.07 * math.cos(t), z + 0.12 + 0.07 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 15)], 0.009)], "gate", 6)
        lamp = glowing("lantern glass", [900, 420, 120], "lantern")
        lx, ly, lz = 4.28, 2.28, -0.4
        b.turned(lamp, (lx, ly - 0.1, lz), [(0.05, 0), (0.07, 0.17)], sides=6, item="lantern", casts=False, baked=False), b.turned(iron, (lx, ly + 0.07, lz), [(0.09, 0), (0.02, 0.07), (0.012, 0.09), (0.001, 0.09)], sides=6, item="lantern", casts=False, baked=False)
        b.turned(iron, (lx, ly - 0.13, lz), [(0.001, 0), (0.06, 0.0), (0.06, 0.03), (0.05, 0.03)], sides=6, item="lantern", casts=False, baked=False), tubes(b, iron, [([(lx, ly + 0.15, lz), (lx, ly + 0.24, lz), (4.5, ly + 0.24, lz)], 0.009)], "lantern", 6)

    @staticmethod
    def beyond(b, lib, brick, clay):
        x, z, w = -3.1, -8.6, 0.75
        b.boxes(brick, [((x, 2.9, z), (2 * w, 5.8, 2 * w)), ((x, 5.86, z), (2 * w + 0.16, 0.12, 2 * w + 0.16)), ((x, 7.72, z), (2 * w + 0.16, 0.14, 2 * w + 0.16)), ((x, 7.88, z), (2 * w + 0.32, 0.18, 2 * w + 0.32))], item="wind tower", tile=1.5)
        fins = [((x - w + 0.075 + i * (2 * w - 0.15) / 4, 6.8, z + s * (w - 0.06)), (0.15, 1.78, 0.12)) for i in range(5) for s in (-1, 1)] + [((x + s * (w - 0.06), 6.8, z - w + 0.075 + i * (2 * w - 0.15) / 4), (0.12, 1.78, 0.15)) for i in range(5) for s in (-1, 1)]
        b.boxes(brick, fins, item="wind tower", tile=1.5), b.boxes(plain("dark slots", [0.025, 0.02, 0.016], 0.95), [((x, 6.8, z), (2 * w - 0.3, 1.8, 2 * w - 0.3))], item="wind tower")
        glaze = plain("glazed dome", [0.02, 0.3, 0.33], 0.25)
        dome = [(3.0, 0), (3.05, 0.5), (3.0, 1.2), (2.75, 2.0), (2.25, 2.8), (1.55, 3.5), (0.85, 4.05), (0.3, 4.45), (0.06, 4.7), (0.04, 5.3), (0.001, 5.35)]
        spun(b, brick, (7.5, 0, -30), [(3.3, 0), (3.3, 8.2), (3.1, 8.3)], 10, "dome"), spun(b, glaze, (7.5, 8.3, -30), dome, 1, "dome")
        for dx in (-5.4, 5.4):
            spun(b, brick, (7.5 + dx, 0, -31), [(0.75, 0), (0.6, 13.0), (0.85, 13.2), (0.85, 13.5), (0.5, 13.6), (0.45, 15.0), (0.55, 15.1), (0.001, 16.3)], 3, "dome", 24)
        # Roofs of the neighbours, one behind the other.
        b.boxes(clay, [((-9, 1.9, -14), (8, 3.8, 6)), ((2.5, 2.2, -13.5), (9, 4.4, 5)), ((12, 2.0, -16), (9, 4.0, 8)), ((-14, 2.5, -22), (12, 5.0, 8)), ((1, 2.4, -24), (12, 4.8, 9)), ((-9, 2.0, 2), (6, 4.2, 26)), ((9.6, 2.0, 6), (5, 4.2, 18))], item="neighbours", tile=2.5)
        for x, z, scale, yaw in ((-22, -74, 2.5, 20), (14, -84, 2.9, -12), (44, -70, 2.3, -44)):
            b.place("mountainside", x, z, y=-1.5, yaw=yaw, item="mountains", budget=9000, scale=scale, skirt=0.05)

    @staticmethod
    def bed(b, lib, x, z, wood):
        """The wooden bed that stands in a courtyard all summer, and tonight as well: a rug, cushions, tea and two plates."""
        w, d, top = 2.3, 1.75, 0.42
        b.boxes(wood, [((x, top - 0.05, z), (w, 0.1, d))] + [((x + sx * (w / 2 - 0.06), top / 2, z + sz * (d / 2 - 0.06)), (0.09, top, 0.09)) for sx in (-1, 1) for sz in (-1, 1)], item="wooden bed", tile=0.9)
        rail = [((x, top + h, z - d / 2 + 0.03), (w, 0.05, 0.05)) for h in (0.1, 0.42)] + [((x + w / 2 - 0.03, top + h, z), (0.05, 0.05, d)) for h in (0.1, 0.42)]
        rail += [((x - w / 2 + 0.03 + i * (w - 0.06) / 12, top + 0.26, z - d / 2 + 0.03), (0.03, 0.34, 0.03)) for i in range(13)] + [((x + w / 2 - 0.03, top + 0.26, z - d / 2 + 0.03 + i * (d - 0.06) / 9), (0.03, 0.34, 0.03)) for i in range(10)]
        b.boxes(wood, rail, item="wooden bed", tile=0.9)
        rug = painting(lib, "painted_rug", model="fabric", roughness=0.95)
        y, a, c, e, f = top + 0.012, x - w / 2 + 0.02, x + w / 2 - 0.12, z + d / 2 + 0.012, z - d / 2 + 0.1
        over = 0.24  # what hangs over the front edge
        cut = over / (e - f + over)
        # The rug lies with its long side along the bed: its length runs along x.
        shape(b, rug, [(a, y, e), (c, y, e), (c, y, f), (a, y, f)], [(0, 1, 0)] * 4, [(1, 0, 0)] * 4, [(1 - cut, 0), (1 - cut, 1), (0, 1), (0, 0)], np.array([[0, 1, 2], [0, 2, 3]]), "rug")
        shape(b, rug, [(a, y - over, e), (c, y - over, e), (c, y, e), (a, y, e)], [(0, 0, 1)] * 4, [(1, 0, 0)] * 4, [(1, 0), (1, 1), (1 - cut, 1), (1 - cut, 0)], np.array([[0, 1, 2], [0, 2, 3]]), "rug")
        red, blue = lib.surface("velour_velvet", tint=[0.6, 0.08, 0.06], model="fabric", metallic=0), lib.surface("velour_velvet", tint=[0.07, 0.24, 0.26], model="fabric", metallic=0)
        for dx, turn, cloth in ((-0.72, 4, red), (-0.1, -5, blue), (0.5, 3, red)):
            pillow(b, cloth, (x + dx, y + 0.21, z - d / 2 + 0.2), (0.6, 0.44, 0.2), turn, -14)
        pillow(b, blue, (x + w / 2 - 0.22, y + 0.21, z + 0.05), (0.62, 0.44, 0.2), -90, -14), pillow(b, red, (x + w / 2 - 0.24, y + 0.21, z + 0.62), (0.56, 0.42, 0.18), -84, -16)
        brass, china = plain("brass", [0.66, 0.46, 0.18], 0.24, 1.0), plain("china", [0.8, 0.78, 0.73], 0.18)
        # A brass tray with a samovar on it, and glasses of tea.
        tx, tz = x + 0.12, z - 0.22
        b.turned(brass, (tx, y, tz), [(0.001, 0), (0.36, 0), (0.385, 0.014), (0.38, 0.018), (0.355, 0.007), (0.001, 0.006)], sides=56, item="tray", baked=False)
        s = (tx - 0.05, y + 0.008, tz - 0.12)
        b.turned(brass, s, [(0.09, 0), (0.095, 0.01), (0.075, 0.025), (0.04, 0.045), (0.032, 0.075), (0.05, 0.095), (0.095, 0.125), (0.118, 0.18), (0.122, 0.25), (0.112, 0.31), (0.09, 0.335), (0.1, 0.345), (0.1, 0.355), (0.06, 0.37), (0.035, 0.385), (0.035, 0.42), (0.055, 0.43), (0.055, 0.44), (0.001, 0.44)], sides=48, item="samovar", baked=False)
        tubes(b, brass, [([(s[0] + sx * 0.112, s[1] + 0.29, s[2]), (s[0] + sx * 0.175, s[1] + 0.31, s[2]), (s[0] + sx * 0.18, s[1] + 0.22, s[2]), (s[0] + sx * 0.12, s[1] + 0.2, s[2])], 0.008) for sx in (-1, 1)]
              + [([(s[0], s[1] + 0.14, s[2] + 0.1), (s[0], s[1] + 0.135, s[2] + 0.185), (s[0], s[1] + 0.105, s[2] + 0.195)], 0.009), ([(s[0], s[1] + 0.145, s[2] + 0.15), (s[0], s[1] + 0.2, s[2] + 0.15)], 0.005)], "samovar", 8)
        b.turned(china, (s[0], s[1] + 0.44, s[2]), [(0.03, 0), (0.055, 0.025), (0.06, 0.055), (0.045, 0.09), (0.03, 0.1), (0.032, 0.106), (0.012, 0.118), (0.014, 0.128), (0.001, 0.134)], sides=32, item="samovar", baked=False)
        tubes(b, china, [([(s[0] + 0.05, s[1] + 0.47, s[2]), (s[0] + 0.09, s[1] + 0.5, s[2]), (s[0] + 0.105, s[1] + 0.535, s[2])], [0.012, 0.008, 0.006]), ([(s[0] - 0.05, s[1] + 0.52, s[2]), (s[0] - 0.09, s[1] + 0.515, s[2]), (s[0] - 0.09, s[1] + 0.47, s[2]), (s[0] - 0.057, s[1] + 0.465, s[2])], 0.006)], "samovar", 8)
        tea_glass = {"name": "tea glass", "model": "glass", "tint": [0.85, 0.9, 0.88], "roughness": 0.05, "metallic": 0, "opacity": 0.2}
        for gx, gz in ((tx + 0.17, tz + 0.12), (tx - 0.12, tz + 0.2)):
            b.turned(china, (gx, y + 0.008, gz), [(0.02, 0), (0.045, 0.006), (0.055, 0.012), (0.03, 0.006), (0.001, 0.005)], sides=24, item="tea", baked=False)
            b.turned(plain("tea", [0.24, 0.045, 0.008], 0.1), (gx, y + 0.018, gz), [(0.017, 0), (0.021, 0.02), (0.017, 0.04), (0.021, 0.058), (0.001, 0.0585)], sides=20, item="tea", baked=False)
            b.turned(tea_glass, (gx, y + 0.015, gz), [(0.02, 0), (0.025, 0.02), (0.02, 0.042), (0.027, 0.078)], sides=20, item="tea", casts=False, baked=False)
        # Two plates, a bowl of pomegranates, and the lamp.
        for gx, gz in ((x - 0.78, z + 0.28), (x - 0.42, z + 0.42)):
            b.turned(china, (gx, y, gz), [(0.05, 0), (0.055, 0.006), (0.105, 0.016), (0.107, 0.019), (0.06, 0.01), (0.001, 0.009)], sides=36, item="plates", baked=False)
        b.place("wooden_bowl_01", x - 0.5, z - 0.12, y=y, item="pomegranates", budget=2500, scale=1.15)
        for i, (dx, dy, dz) in enumerate(((-0.07, 0.03, -0.03), (0.06, 0.03, -0.05), (0.0, 0.03, 0.07), (0.0, 0.11, 0.0))):
            b.place("food_pomegranate_01", x - 0.5 + dx, z - 0.12 + dz, y=y + dy, yaw=i * 100, tilt=i * 14, item="pomegranates", budget=1100, scale=0.92)
        lx, lz = x + 0.62, z - 0.4
        b.place("vintage_oil_lamp", lx, lz, y=y, item="oil lamp", budget=4000, scale=0.72, casts=False)
        balls(b, glowing("oil flame", [2600, 1150, 300], "lamp"), [(lx, y + 0.36, lz)], 0.012, "oil lamp", 10, casts=False, squash=2.2)

    @staticmethod
    def tree(b, lib, x, z, brick):
        bed = 0.62
        b.boxes(brick, [((x, 0.11, z + s * bed), (2 * bed + 0.14, 0.22, 0.14)) for s in (-1, 1)] + [((x + s * bed, 0.11, z), (0.14, 0.22, 2 * bed - 0.14)) for s in (-1, 1)], item="tree", tile=1.5)
        b.quads(plain("earth", [0.06, 0.04, 0.028], 0.98), [[(x - bed, 0.15, z + bed), (x + bed, 0.15, z + bed), (x + bed, 0.15, z - bed), (x - bed, 0.15, z - bed)]], item="tree", tile=1)
        ways, ends = bare_tree(x, 0.1, z, 12)
        bark = plain("bark", [0.1, 0.075, 0.055], 0.92)
        tubes(b, bark, ways[:14], "tree", 9), tubes(b, bark, ways[14:], "tree", 5)
        r = random.Random(3)
        r.shuffle(ends)
        fruit = [tuple(np.array(e) - (0, 0.045, 0)) for e in ends[:62] if e[1] > 1.5]
        balls(b, plain("persimmons", [0.72, 0.16, 0.012], 0.32), fruit, [r.uniform(0.032, 0.045) for _ in fruit], "persimmons", 12, squash=0.86)
        leaf = {**plain("last leaves", [0.36, 0.11, 0.025], 0.8), "doubleSided": True}
        leaves = []
        for e in ends[62:120]:
            a, c = r.uniform(0, 6.28), r.uniform(0, 6.28)
            u, v = np.array([math.cos(a), -0.3, math.sin(a)]) * 0.045, np.array([math.cos(c), -0.8, math.sin(c)]) * 0.03
            leaves.append([tuple(np.array(e) + o) for o in (-u, v, u, -v)])
        b.quads(leaf, leaves, item="tree", tile=0, casts=False, baked=False)

    @staticmethod
    def bulbs(b):
        """A flex with bulbs, from the left wall over the pool to the house and back to the gate."""
        lines = [((-4.45, 3.35, 2.0), (4.4, 3.5, -4.6), 0.75), ((-4.45, 3.4, -4.7), (4.45, 3.45, 2.4), 0.7)]
        flex, lamps = [], []
        for a, c, sag in lines:
            a, c = np.array(a), np.array(c)
            points = [a + (c - a) * t - np.array([0, sag * 4 * t * (1 - t), 0]) for t in np.linspace(0, 1, 40)]
            flex.append((points, 0.005))
            lamps += [tuple(points[i] - np.array([0, 0.07, 0])) for i in range(3, 38, 4)]
        tubes(b, plain("flex", [0.02, 0.02, 0.02], 0.7), flex + [([tuple(np.array(p) + (0, 0.07, 0)), tuple(np.array(p) + (0, 0.02, 0))], 0.011) for p in lamps], "string of bulbs", 6)
        balls(b, glowing("small bulbs", [1500, 860, 330], "bulbs"), lamps, 0.026, "string of bulbs", 10, casts=False, squash=1.25)


ALL = {"cafe": Cafe(), "interview": Interview(), "ward": Ward(), "yard": Yard(), "school": School(), "roof": Roof()}
