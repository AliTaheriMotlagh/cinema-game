"""Where everything stands on each set. Game coordinates: metres, Y up, camera usually looks towards -Z."""
import math

import numpy as np

# Props that fill the frame keep 1K textures; the rest get 512.
LARGE = {"metal_office_desk", "wooden_bookshelf_worn", "Sofa_01", "sofa_02", "ArmChair_01", "mid_century_lounge_chair", "covered_car",
         "namaqualand_cliff_01", "namaqualand_cliff_02", "mountainside", "namaqualand_boulder_03", "modular_fire_escape", "vintage_cabinet_01",
         "rollershutter_door", "GreenChair_01", "round_wooden_table_01", "vintage_grandfather_clock_01"}
FOLIAGE = {"potted_plant_01", "potted_plant_02", "wild_rooibos_bush", "quiver_tree_01", "quiver_tree_02"}
# Chairs without cushions.
HARD = {"painted_wooden_chair_01", "plastic_monobloc_chair_01", "SchoolChair_01", "wheelchair_01"}


def mark(id, label, x, z, facing, posture="stand", y=0.0):
    return {"id": id, "label": label, "position": [x, y, z], "facing": round(math.radians(facing), 4), "posture": posture}


def practical(id, label, position, direction, size, lumens, kelvin, beam, window=False, shadow=True, many=False):
    """A lamp in the picture. `many` is one that stands for a lot of small flames or bulbs, and has no highlight of its own."""
    d = np.array(direction, float)
    d /= np.linalg.norm(d)
    return {"id": id, "label": label, "position": position, "direction": [round(float(v), 4) for v in d], "width": size[0], "height": size[1],
            "lumens": lumens, "kelvin": kelvin, "beam": beam, "isWindow": window, "castsShadow": shadow, **({"isMany": True} if many else {})}


def plain(name, tint, roughness=0.7, metallic=0.0, **extra):
    return {"name": name, "model": "standard", "tint": tint, "roughness": roughness, "metallic": metallic, **extra}


def glowing(name, emissive, practical=None):
    m = {"name": name, "model": "emissive", "tint": [1, 1, 1], "roughness": 0.6, "metallic": 0, "emissive": emissive}
    if practical:
        m["practical"] = practical
    return m


# A turned brass foot, from the table up.
LAMP_FOOT = [(0.088, 0), (0.09, 0.004), (0.09, 0.012), (0.082, 0.018), (0.05, 0.024), (0.026, 0.034), (0.022, 0.05), (0.034, 0.075), (0.045, 0.105),
             (0.043, 0.135), (0.03, 0.17), (0.02, 0.2), (0.022, 0.206), (0.014, 0.214), (0.012, 0.3)]


def paper_globe(radius, height, ribs=11):
    """A paper lantern: round, with its wire showing as shallow ribs."""
    turns = [math.pi * (0.06 + 0.88 * i / (ribs * 6)) for i in range(ribs * 6 + 1)]
    return [(radius * math.sin(t) * (0.985 + 0.015 * abs(math.sin((t / math.pi - 0.06) / 0.88 * math.pi * ribs))), height / 2 * (1 - math.cos(t))) for t in turns]


# Painted views beyond the sets, made by paint_backings.py. Corners run anticlockwise from the bottom left as seen from the
# set. `glow` is how bright white in the night picture is, in candelas per square metre.
BACKINGS = {
    "alley": {"name": "cinema", "item": "picture house", "glow": 60, "replaces": ["house windows"],
              "corners": [(-12, 0, -20.9), (12, 0, -20.9), (12, 12, -20.9), (-12, 12, -20.9)]},
    "living": {"name": "street", "item": "street", "glow": 26, "isCut": True, "replaces": ["street wall"],
               "corners": [(-12.5, -6.5, 12), (-12.5, -6.5, -12), (-12.5, 5.5, -12), (-12.5, 5.5, 12)]},
    "office": {"name": "skyline", "item": "city", "glow": 22, "replaces": ["towers", "lit windows warm", "lit windows cool"],
               "corners": [(-13, -3, -13), (13, -3, -13), (13, 10, -13), (-13, 10, -13)]},
}


def backing_material(backing):
    out = {"name": f"view: {backing['name']}", "model": "backing", "base": f"backing_{backing['name']}_day", "surface": f"backing_{backing['name']}_night",
           "tint": [1, 1, 1], "emissive": [backing["glow"]] * 3, "roughness": 1, "metallic": 0}
    if backing.get("isCut"):
        out["cutoff"] = 0.5
    return out


def room(b, low, high, wall, floor, ceiling, openings=(), wall_tile=2.0, floor_tile=2.0, front_casts=False):
    """Four walls, floor and ceiling facing inward. Seen from behind they vanish, like a wild wall that has been
    rolled away for the camera. Openings are holes in the back ('z') or left ('x') wall: (wall, low, high)."""
    (x0, y0, z0), (x1, y1, z1) = low, high
    b.quads(floor, [[(x0, y0, z1), (x1, y0, z1), (x1, y0, z0), (x0, y0, z0)]], item="floor", tile=floor_tile)
    b.quads(ceiling, [[(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]], item="ceiling", tile=wall_tile)

    def wall_with_hole(a0, a1, hole, point):
        if hole is None:
            return [[point(a0, y0), point(a1, y0), point(a1, y1), point(a0, y1)]]
        (h0, v0), (h1, v1) = hole
        return [[point(a0, y0), point(h0, y0), point(h0, y1), point(a0, y1)], [point(h1, y0), point(a1, y0), point(a1, y1), point(h1, y1)],
                [point(h0, y0), point(h1, y0), point(h1, v0), point(h0, v0)], [point(h0, v1), point(h1, v1), point(h1, y1), point(h0, y1)]]

    holes = {w: (l, h) for w, l, h in openings}
    b.quads(wall, wall_with_hole(x0, x1, holes.get("z"), lambda a, y: (a, y, z0)), item="walls", tile=wall_tile)
    left = holes.get("x")
    # The left wall runs from the camera side to the back when seen from inside.
    left = left and ((-left[1][0], left[0][1]), (-left[0][0], left[1][1]))
    b.quads(wall, wall_with_hole(-z1, -z0, left, lambda a, y: (x0, y, -a)), item="walls", tile=wall_tile)
    b.quads(wall, [[(x1, y0, z0), (x1, y0, z1), (x1, y1, z1), (x1, y1, z0)]], item="walls", tile=wall_tile)
    b.quads(wall, [[(x1, y0, z1), (x0, y0, z1), (x0, y1, z1), (x1, y1, z1)]], item="wild wall", tile=wall_tile, casts=front_casts)


def skirting(b, material, low, high, height=0.12):
    (x0, y0, z0), (x1, _, z1) = low, high
    h, y = height, y0 + height / 2
    b.boxes(material, [((0, y, z0 + 0.012), (x1 - x0, h, 0.024)), ((x0 + 0.012, y, (z0 + z1) / 2), (0.024, h, z1 - z0)),
                       ((x1 - 0.012, y, (z0 + z1) / 2), (0.024, h, z1 - z0))], item="trim", tile=0.6)


def table_lamp(b, x, y, z, id, kelvin_tint=(1, 0.62, 0.3), glow=300):
    """A lamp with a lit cloth shade. Returns where its light comes from."""
    brass = plain("lamp brass", [0.62, 0.45, 0.2], 0.3, 1.0)
    b.turned(brass, (x, y, z), LAMP_FOOT, item=f"{id} lamp", baked=False)
    shade = glowing(f"{id} shade", [glow * c for c in kelvin_tint], id)
    shade["doubleSided"] = True
    b.turned(shade, (x, y + 0.27, z), [(0.17, 0), (0.171, 0.004), (0.116, 0.206), (0.115, 0.21)], item=f"{id} lamp", casts=False, baked=False)
    return [x, round(y + 0.37, 3), z]


class Office:
    name, note, is_exterior = "Night office", "A detective's room after hours. Blinds, one lamp, too many files.", False
    low, high, centre = [-3.05, 0.2, -2.55], [3.05, 2.75, 5.5], [0, 1.45, 0.2]
    mirror = None
    probes = {"low": [-3.0, 0.2, -2.65], "high": [3.0, 2.8, 2.7], "spacing": 0.6, "rays": 144, "patch": 0.3}
    marks = [mark("desk", "Behind the desk", 0.55, -1.75, 0), mark("visitor", "In front of the desk", 0.35, 0.35, 180),
             mark("window", "At the window", -0.75, -2.1, 25), mark("door", "At the door", -2.45, 1.75, 100),
             mark("chair", "On the chair behind the desk", 1.32, -1.95, -20, "sit"), mark("close", "Close beside the desk", -0.22, -1.98, 75), mark("shelf", "By the bookshelf", -2.2, -0.7, 70), mark("centre", "Centre of the room", -0.3, 0.9, 0)]
    practicals = [practical("desk", "Desk lamp", [-0.12, 1.16, -0.95], [0, -1, 0], (0.24, 0.24), 850, 2700, 360),
                  practical("street", "Street light through the blinds", [2.0, 4.2, -7.2], [-0.24, -0.42, 0.87], (0.3, 0.3), 9000, 2300, 46),
                  practical("window", "Window", [0.2, 1.65, -2.72], [0, 0, 1], (2.2, 1.4), 0, 6500, 170, window=True, shadow=False)]

    def build(self, b, lib):
        low, high = (-3.2, 0, -2.8), (3.2, 2.9, 2.8)
        plaster = lib.surface("painted_plaster_wall", tint=[0.42, 0.5, 0.46], paint="walls")
        room(b, low, high, plaster, lib.surface("wood_floor_worn", tint=[0.62, 0.52, 0.46], paint="floor"), plain("ceiling", [0.5, 0.49, 0.46], 0.95),
             [("z", (-0.9, 0.95), (1.3, 2.35))], wall_tile=2.4, floor_tile=2.2)
        dark = lib.surface("dark_wooden_planks", tint=[0.5, 0.4, 0.34], paint="wood")
        skirting(b, dark, low, high, 0.16)
        # Panelling below, window frame, sill and door.
        b.boxes(dark, [((-2.05, 0.45, -2.775), (2.3, 0.9, 0.04)), ((2.25, 0.45, -2.775), (1.9, 0.9, 0.04)), ((0.2, 0.45, -2.775), (2.2, 0.9, 0.04)),
                       ((3.175, 0.45, 0), (0.04, 0.9, 5.6))], item="panelling", tile=1.2)
        b.boxes(dark, [((0.2, 0.93, -2.72), (2.4, 0.05, 0.22)), ((0.2, 2.38, -2.77), (2.4, 0.09, 0.1)), ((-0.94, 1.65, -2.77), (0.09, 1.5, 0.1)),
                       ((1.34, 1.65, -2.77), (0.09, 1.5, 0.1)), ((0.2, 1.65, -2.83), (0.05, 1.4, 0.05)), ((0.2, 1.7, -2.83), (2.2, 0.04, 0.05))], item="window frame", tile=0.8)
        b.boxes(plain("blinds", [0.62, 0.58, 0.48], 0.45), [((0.2, 1.0 + i * 0.052, -2.68), (2.16, 0.003, 0.046), 0, 34) for i in range(26)], item="blinds", baked=False)
        b.boxes(dark, [((-3.17, 1.03, 1.75), (0.06, 2.06, 0.94)), ((-3.15, 1.03, 1.22), (0.09, 2.12, 0.1)), ((-3.15, 1.03, 2.28), (0.09, 2.12, 0.1)),
                       ((-3.15, 2.12, 1.75), (0.09, 0.1, 1.16))], item="door", tile=0.9)
        b.turned(plain("door knob", [0.7, 0.52, 0.25], 0.28, 1.0), (-3.09, 1.0, 1.42), [(0.001, 0), (0.024, 0.008), (0.032, 0.03), (0.024, 0.052), (0.001, 0.06)], item="door", baked=False)

        b.place("metal_office_desk", 0.55, -0.85, yaw=180, item="desk")
        b.place("GreenChair_01", 1.35, -2.0, yaw=-20, item="desk chair")
        b.place("mid_century_lounge_chair", -1.65, 1.15, yaw=130, item="lounge chair")
        b.place("wooden_bookshelf_worn", -2.88, -0.75, yaw=90, item="bookshelf")
        for i, (y, z) in enumerate([(0.42, -1.1), (0.83, -1.05), (0.83, -0.45), (1.24, -1.12), (1.62, -0.9)]):
            b.place("book_encyclopedia_set_01", -2.86, z, y=y, yaw=90, item="books", budget=2400, scale=0.95)
        b.place("vintage_wooden_drawer_01", 2.68, -1.5, yaw=-90, item="drawers")
        b.place("sofa_02", 2.6, 0.95, yaw=-90, item="sofa")
        b.place("throw_pillows_01", 2.62, 1.1, y=0.62, yaw=-90, item="sofa", budget=3000, scale=0.7)
        b.place("mantel_clock_01", 2.66, -1.75, y=1.09, yaw=-90, item="clock", budget=5000)
        b.place("wine_bottles_01", 2.6, -1.35, y=1.09, yaw=-90, item="bottles", budget=7000)
        b.place("ceiling_fan", 0.0, 0.5, y=2.9, item="ceiling fan", budget=7000)
        b.place("filmstrip_projector_8mm", 1.2, -0.8, y=0.79, yaw=200, item="projector", budget=9000)
        b.place("binder_notebook", 0.5, -0.75, y=0.79, yaw=170, item="case file", budget=3000)
        b.place("vintage_suitcase", -2.55, 0.35, y=0.54, yaw=80, item="suitcase", budget=6000)
        b.place("side_table_tall_01", -2.55, -1.95, item="side table", budget=4000)
        b.place("brass_vase_01", -2.55, -1.95, y=0.76, item="vase", budget=3000, scale=0.6)
        b.place("fancy_picture_frame_02", 3.17, 0.95, y=1.75, yaw=-90, item="picture", budget=4000)
        b.place("hanging_picture_frame_02", -1.9, -2.78, y=1.7, item="picture", budget=3000)
        b.place("hanging_picture_frame_03", 2.3, -2.77, y=1.65, item="picture", budget=3000)
        b.place("cardboard_box_01", 2.1, -2.35, yaw=12, item="boxes", budget=2500)
        b.place("cardboard_box_01", 2.15, -2.33, y=0.34, yaw=-9, item="boxes", budget=2500)
        b.boxes(plain("rug", [0.24, 0.07, 0.055], 0.98, model="fabric", paint="rug"), [((-0.1, 0.006, 0.9), (3.0, 0.012, 2.0))], item="rug")
        table_lamp(b, -0.12, 0.79, -0.95, "desk")


class Living:
    name, note, is_exterior = "Family apartment", "A mother's living room, half packed into boxes. Big window, honest daylight.", False
    low, high, centre = [-3.3, 0.2, -2.8], [3.3, 2.6, 5.6], [0, 1.4, 0]
    probes = {"low": [-3.4, 0.2, -2.9], "high": [3.4, 2.6, 2.9], "spacing": 0.62, "rays": 144, "patch": 0.32}
    mirror = {"item": "mirror", "centre": [1.75, 1.6033, -2.9511], "normal": [0, 0, 1], "radius": 0.5}  # the glass of ornate_mirror_01
    marks = [mark("window", "At the window", -2.55, -0.4, -80), mark("sofa", "In front of the sofa", 0.6, -1.0, 0), mark("sofa.left", "On the sofa, on the left", 0.0, -2.3, 0, "sit"), mark("sofa.right", "On the sofa, on the right", 0.72, -2.3, 0, "sit"),
             mark("table", "By the round table", 1.9, 0.75, -120), mark("chair", "By the armchair", -1.0, 0.75, 60),
             mark("cabinet", "At the cabinet", 2.35, -1.55, -60), mark("centre", "Centre of the room", 0.1, 0.6, 0)]
    practicals = [practical("window", "Window", [-3.42, 1.45, -0.3], [1, 0, 0], (2.4, 1.9), 0, 6500, 170, window=True, shadow=True),
                  practical("lamp", "Side-table lamp", [2.05, 0.92, -2.25], [0, -1, 0], (0.24, 0.24), 800, 2700, 360),
                  practical("pendant", "Pendant over the table", [1.95, 1.95, 1.55], [0, -1, 0], (0.3, 0.3), 1100, 2800, 360)]

    def build(self, b, lib):
        low, high = (-3.5, 0, -3.0), (3.5, 2.75, 3.0)
        room(b, low, high, lib.surface("beige_wall_001", tint=[0.95, 0.9, 0.8], paint="walls"), lib.surface("herringbone_parquet", tint=[0.85, 0.8, 0.74], paint="floor"),
             plain("ceiling", [0.8, 0.79, 0.76], 0.95), [("x", (-1.5, 0.5), (0.9, 2.4))], wall_tile=2.0, floor_tile=1.6)
        white = plain("white trim", [0.72, 0.71, 0.67], 0.4, paint="trim")
        skirting(b, white, low, high)
        b.boxes(white, [((-3.46, 0.47, -0.3), (0.2, 0.06, 2.56)), ((-3.5, 2.44, -0.3), (0.12, 0.1, 2.56)), ((-3.5, 1.45, -1.54), (0.12, 1.96, 0.09)), ((-3.5, 1.45, 0.94), (0.12, 1.96, 0.09)),
                        ((-3.52, 1.45, -0.7), (0.05, 1.9, 0.05)), ((-3.52, 1.45, 0.1), (0.05, 1.9, 0.05)), ((-3.52, 1.75, -0.3), (0.05, 0.05, 2.4))], item="window frame")
        cloth = lib.surface("cotton_jersey", tint=[0.8, 0.76, 0.66], model="fabric", metallic=0, doubleSided=True, paint="curtains")
        for z0 in (-2.12, 0.98):
            folds = []
            xs = np.linspace(0, 0.55, 34)
            for a, c in zip(xs, xs[1:]):
                xa, xc = -3.38 + 0.045 * math.sin(a * 46), -3.38 + 0.045 * math.sin(c * 46)
                folds.append([(xc, 0.08, z0 + c), (xa, 0.08, z0 + a), (xa, 2.5, z0 + a), (xc, 2.5, z0 + c)])
            b.quads(cloth, folds, item="curtains", tile=0.5)

        b.place("Sofa_01", 0.35, -2.35, item="sofa", scale=1.18)
        b.place("throw_pillows_01", 0.25, -2.3, y=0.66, item="sofa cushions", budget=4000, scale=0.85)
        b.place("ArmChair_01", -1.75, 0.95, yaw=115, item="armchair")
        b.place("CoffeeTable_01", 0.15, -0.35, item="coffee table", budget=7000, scale=0.8)
        b.place("tea_set_01", 0.15, -0.35, y=0.415, item="tea set", budget=16000, scale=0.75)
        b.place("round_wooden_table_01", 1.95, 1.55, item="table", budget=7000, scale=0.78)
        b.place("dining_chair_02", 1.15, 1.95, yaw=120, item="dining chairs", budget=7000)
        b.place("dining_chair_02", 2.85, 1.35, yaw=-80, item="dining chairs", budget=7000)
        b.place("ceramic_vase_01", 1.95, 1.55, y=0.79, item="vase", budget=3500, scale=0.8)
        b.place("vintage_grandfather_clock_01", -2.55, -2.72, item="grandfather clock", budget=7000)
        b.place("vintage_cabinet_01", 3.2, -0.6, yaw=-90, item="cabinet", budget=16000, scale=0.92)
        b.place("side_table_01", 2.05, -2.45, item="side table")
        b.place("television_02", -1.35, -2.6, y=0.55, yaw=15, item="television")
        b.place("side_table_01", -1.35, -2.6, item="television")
        b.place("boombox", 2.95, -2.3, y=0.0, yaw=-50, item="boombox", budget=5000, scale=0.7)
        b.place("potted_plant_01", -3.0, 1.75, item="plants", budget=15000)
        b.place("potted_plant_02", -2.95, -2.05, item="plants", budget=12000, scale=0.8)
        b.place("ornate_mirror_01", 1.75, -2.96, y=1.65, item="mirror", budget=6000, scale=1.2)
        b.place("fancy_picture_frame_01", 0.4, -2.97, y=1.72, item="pictures", scale=1.35)
        b.place("fancy_picture_frame_02", -0.6, -2.99, y=1.78, item="pictures", budget=5000)
        b.place("standing_picture_frame_02", 1.86, -2.36, y=0.55, yaw=70, item="family photo")
        b.place("marble_bust_01", 3.12, 0.62, y=0.0, yaw=-90, item="bust", budget=5000)
        for x, y, z, yaw in [(-0.95, 0, 1.95, 20), (-1.42, 0, 2.05, -8), (-1.18, 0.34, 2.0, 5), (3.0, 0, 2.45, 40)]:
            b.place("cardboard_box_01", x, z, y=y, yaw=yaw, item="moving boxes", budget=3000)
        b.boxes(plain("rug", [0.33, 0.13, 0.09], 0.98, model="fabric", paint="rug"), [((0.1, 0.006, -0.5), (3.1, 0.012, 2.1))], item="rug")
        b.boxes(plain("rug border", [0.6, 0.5, 0.36], 0.98, model="fabric"), [((0.1, 0.004, -0.5), (3.3, 0.009, 2.3))], item="rug")
        table_lamp(b, 2.05, 0.55, -2.25, "lamp")
        b.boxes(plain("flex", [0.05, 0.05, 0.05], 0.6), [((1.95, 2.42, 1.55), (0.012, 0.66, 0.012))], item="pendant", baked=False)
        shade = glowing("pendant glass", [330, 210, 110], "pendant")
        b.turned(shade, (1.95, 1.8, 1.55), paper_globe(0.155, 0.3), item="pendant", casts=False, baked=False)


class Alley:
    name, note, is_exterior = "Back alley", "Brick, rust and one bad lamp. Best after rain.", True
    low, high, centre = [-2.7, 0.2, -9.5], [2.7, 6.5, 7.5], [0, 1.6, -2]
    mirror = None
    probes = {"low": [-2.7, 0.3, -10], "high": [2.7, 5.4, 6.5], "spacing": 1.0, "rays": 128, "patch": 0.55}
    marks = [mark("lamp", "Under the wall lamp", -1.3, -2.6, 60), mark("shutter", "By the shutter", 1.5, -3.6, -70),
             mark("deep", "Deep in the alley", 0.2, -7.5, 0), mark("mouth", "Mouth of the alley", 0.3, 1.6, 180),
             mark("bins", "By the bins", 1.4, -0.8, -110), mark("car", "Beside the car", -1.05, 1.2, 60)]
    practicals = [practical("wall", "Wall lamp", [-2.42, 3.02, -3.1], [0.35, -1, 0.05], (0.22, 0.22), 4200, 2500, 150),
                  practical("security", "Security light", [2.42, 4.2, -6.4], [-0.5, -1, 0.3], (0.25, 0.2), 9000, 4600, 120),
                  practical("back", "Street behind", [0, 5.0, -13.5], [0, -0.35, 1], (1.2, 0.8), 16000, 2300, 110)]

    def build(self, b, lib):
        x0, x1, z0, z1, h = -2.9, 2.9, -10.5, 9.0, 11.0
        ground = lib.surface("asphalt_02", tint=[0.6, 0.6, 0.62], model="ground", wet=1.0)
        b.quads(ground, [[(x0 - 9, 0, 14), (x1 + 9, 0, 14), (x1 + 9, 0, -22), (x0 - 9, 0, -22)]], item="ground", tile=2.4)
        brick = lib.surface("brick_wall_001", tint=[0.72, 0.62, 0.58], paint="walls")
        other = lib.surface("factory_brick", tint=[0.7, 0.62, 0.56], paint="walls")
        b.quads(brick, [[(x0, 0, z1), (x0, 0, z0), (x0, h, z0), (x0, h, z1)], [(x0, 0, z0), (x0 - 9, 0, z0), (x0 - 9, h, z0), (x0, h, z0)]], item="walls", tile=2.2)
        b.quads(other, [[(x1, 0, z0), (x1, 0, z1), (x1, h, z1), (x1, h, z0)]], item="walls", tile=2.2)
        concrete = lib.surface("concrete_wall_008", tint=[0.62, 0.61, 0.6])
        b.boxes(concrete, [((x0 + 0.14, 0.11, -0.8), (0.28, 0.22, 19.4)), ((x1 - 0.14, 0.11, -0.8), (0.28, 0.22, 19.4)),
                           ((x0 + 0.05, 4.1, -0.8), (0.12, 0.22, 19.4)), ((x1 - 0.05, 4.6, -0.8), (0.12, 0.22, 19.4))], item="kerb", tile=1.6)
        # A wall across the street closes the view. The picture house hangs in front of it.
        b.quads(lib.surface("red_brick_03", tint=[0.45, 0.4, 0.38]), [[(-12, 0, -21), (12, 0, -21), (12, 12, -21), (-12, 12, -21)]], item="street", tile=2.4)
        for y in (2.2, 5.4, 8.6):
            for z in (-8, -4.8, 0.4, 3.6):
                b.boxes(plain("dark glass", [0.012, 0.014, 0.018], 0.08), [((x1 - 0.02, y + 3.2, z), (0.06, 1.5, 0.95))], item="windows")
                b.boxes(concrete, [((x1 - 0.06, y + 2.4, z), (0.16, 0.09, 1.15))], item="windows")

        b.place("rollershutter_door", 2.86, -4.6, yaw=-90, item="shutter")
        b.place("rollershutter_door", -2.86, 3.8, yaw=90, item="shutter")
        b.place("modular_fire_escape", -2.1, -5.6, y=3.9, yaw=90, item="fire escape", budget=11000)
        b.place("industrial_wall_lamp", -2.88, -3.1, y=3.0, yaw=90, item="wall lamp", scale=1.3, casts=False)
        b.quads(glowing("wall lamp glow", [2200, 1300, 560], "wall"), [[(-2.6, 2.98, -3.02), (-2.6, 2.98, -3.18), (-2.76, 2.98, -3.18), (-2.76, 2.98, -3.02)]], item="wall lamp", casts=False, baked=False)
        b.place("security_light", 2.86, -6.4, y=4.3, yaw=-90, item="security light", casts=False)
        b.place("exterior_aircon_unit", 2.62, 0.3, y=2.9, yaw=-90, item="air conditioner", budget=9000)
        b.place("exterior_aircon_unit", 2.62, -2.0, y=3.6, yaw=-90, item="air conditioner", budget=9000)
        b.place("utility_box_01", -2.64, -0.9, yaw=90, item="utility box")
        b.place("metal_trash_can", 2.2, -1.0, yaw=-80, item="bins", budget=9000)
        b.place("trashbag", 2.35, 0.35, yaw=30, item="rubbish")
        b.place("trashbag", 1.95, 0.75, yaw=140, item="rubbish", scale=0.85)
        b.place("trashbag", -2.4, -6.2, yaw=70, item="rubbish")
        b.place("wooden_crate_01", -2.3, -7.5, yaw=80, item="crates")
        b.place("wooden_crate_02", 2.25, -7.6, yaw=8, item="crates")
        b.place("wooden_crate_01", 2.25, -7.6, y=0.46, yaw=100, item="crates")
        b.place("plastic_crate_01", 1.95, -2.5, yaw=20, item="crates", budget=4000)
        b.place("plastic_crate_01", 1.97, -2.52, y=0.26, yaw=-12, item="crates", budget=4000)
        b.place("Barrel_01", -2.4, -8.6, item="barrels")
        b.place("Barrel_01", -1.85, -9.1, yaw=50, item="barrels")
        b.place("covered_car", -1.85, 4.2, yaw=2, item="covered car")
        b.place("water_manhole_cover", 0.35, -1.9, item="manhole", budget=3000)
        b.boxes(plain("pipes", [0.16, 0.13, 0.11], 0.6, 0.4), [((-2.8, 4.5, z), (0.1, 9, 0.1)) for z in (-1.6, 1.9, -9.4)] + [((2.8, 4.5, z), (0.1, 9, 0.1)) for z in (-8.6, 2.0)], item="pipes")


def dunes(x, z):
    r = np.sqrt(x * x + z * z)
    y = 0.05 * np.sin(x * 0.9 + 0.6 * np.sin(z * 0.5)) + 0.04 * np.sin(z * 1.3 + x * 0.4)
    y = y * np.clip((r - 2) / 5, 0, 1)
    far = np.clip((r - 13) / 30, 0, 1)
    return y + far * (1.6 * np.sin(x * 0.11 + 1) * np.cos(z * 0.09) + 1.1 * np.sin(x * 0.05 - z * 0.07) + 1.0) - 0.0


class Desert:
    name, note, is_exterior = "Desert road", "Rock, scrub and a car under a tarpaulin. The sun is your key light.", True
    low, high, centre = [-9, 0.3, -9], [9, 14, 11], [0, 1.6, 0]
    mirror = None
    probes = {"low": [-9, 0.4, -9], "high": [9, 6.4, 9], "spacing": 2.0, "rays": 128, "patch": 1.0}
    marks = [mark("fire", "By the fire pit", -0.9, 0.2, 40), mark("car", "Beside the car", 1.5, -2.0, -40), mark("rock", "Against the rock", -3.3, -2.4, 60),
             mark("open", "Out in the open", 0.7, 1.5, 0), mark("far", "Far away", 1.5, -8.0, 0), mark("tree", "Under the tree", 4.0, 0.6, -90), mark("stone", "Beside the tree", 2.95, 0.45, 85)]
    practicals = [practical("fire", "Camp fire", [-1.9, 0.35, 0.9], [0, 1, 0], (0.5, 0.35), 2600, 1900, 360)]

    def build(self, b, lib):
        sand = lib.surface("dry_ground_rocks", tint=[1.0, 0.86, 0.72], model="ground")
        b.ground(sand, 70, 0.7, dunes, 3.0)
        rock = {"budget": 14000}
        b.place("namaqualand_cliff_02", -13, -17, y=-0.3, yaw=18, item="cliffs", budget=22000, scale=1.25, skirt=0.035)
        b.place("namaqualand_cliff_01", 14, -13, y=-0.2, yaw=-30, item="cliffs", budget=16000, scale=1.3, skirt=0.035)
        b.place("mountainside", -34, -40, y=-1.5, yaw=25, item="mountains", budget=12000, scale=3.4, skirt=0.05)
        b.place("mountainside", 8, -58, y=-2, yaw=-10, item="mountains", budget=12000, scale=4.2, skirt=0.05)
        b.place("mountainside", 44, -36, y=-1.5, yaw=-50, item="mountains", budget=12000, scale=3.2, skirt=0.05)
        b.place("namaqualand_boulder_03", -4.6, -3.0, yaw=30, item="boulders", **rock)
        b.place("namaqualand_boulder_02", 5.6, -4.6, yaw=-20, item="boulders", **rock)
        b.place("namaqualand_boulder_05", -3.2, 1.2, yaw=70, item="boulders", budget=8000)
        b.place("namaqualand_boulder_05", 3.4, 2.6, yaw=200, item="boulders", budget=8000, scale=0.8)
        b.place("namaqualand_boulder_02", -7.5, 4.5, yaw=120, item="boulders", **rock)
        b.place("covered_car", 2.9, -3.3, y=-0.12, yaw=-65, item="covered car")
        b.place("quiver_tree_01", 4.9, 0.4, y=0, item="trees", budget=30000, scale=1.5)
        b.place("quiver_tree_02", -7.0, -6.5, y=0, item="trees", budget=20000, scale=1.7)
        b.place("quiver_tree_01", 9.5, -9.5, y=0, yaw=100, item="trees", budget=30000, scale=1.7)
        b.place("dead_quiver_trunk", -5.6, 0.6, yaw=40, item="dead trunk", budget=6000)
        for x, z, yaw, s in [(-2.4, -4.4, 0, 1), (1.0, -5.6, 90, 0.9), (4.2, -1.6, 40, 0.8), (-5.8, 2.6, 160, 1.1), (6.5, 2.6, 220, 1), (0.6, -10, 300, 1.2), (-9, -1.5, 80, 1.1)]:
            b.place("wild_rooibos_bush", x, z, yaw=yaw, scale=s, item="scrub", budget=9000)
        b.place("stone_fire_pit", -1.9, 0.9, item="fire pit")
        flames = glowing("flames", [1100, 330, 55], "fire")
        flames["doubleSided"] = True
        tongues = []
        for k in range(9):
            a, r, h = k * 2.4, 0.05 + 0.02 * (k % 4), 0.22 + 0.06 * (k % 3)
            x, z = -1.9 + r * math.cos(a) * 1.8, 0.9 + r * math.sin(a) * 1.8
            dx, dz = 0.05 * math.cos(a + 1), 0.05 * math.sin(a + 1)
            tongues.append([(x - dx, 0.03, z - dz), (x + dx, 0.03, z + dz), (x + dx * 0.15, h, z + dz * 0.15), (x - dx * 0.15, h, z - dz * 0.15)])
        b.quads(flames, tongues, item="fire", casts=False, baked=False)
        b.boxes(plain("charred wood", [0.03, 0.022, 0.018], 0.95), [((-1.9, 0.07, 0.9), (0.6, 0.08, 0.09), 20), ((-1.9, 0.11, 0.9), (0.55, 0.08, 0.09), 100)], item="fire pit")


class Stage:
    name, note, is_exterior = "Sound stage", "An empty stage with a green screen. Anything can go behind.", False
    low, high, centre = [-5.5, 0.2, -4.5], [5.5, 5.5, 6.5], [0, 1.7, 0]
    mirror = None
    probes = {"low": [-5.6, 0.3, -4.7], "high": [5.6, 5.3, 6.5], "spacing": 1.2, "rays": 128, "patch": 0.6}
    marks = [mark("a", "Centre mark", 0, 0.6, 0), mark("b", "Left mark", -0.9, 0.6, 60), mark("c", "Right mark", 0.9, 0.6, -60), mark("deep", "Near the screen", 0, -2.2, 0)]
    practicals = [practical("work", "Work lights", [0, 5.6, 1.5], [0, -1, 0], (2.4, 1.2), 14000, 4300, 150),
                  practical("screen", "Screen lights", [0, 4.9, -1.6], [0, -0.55, -1], (3.6, 0.4), 15000, 5600, 130, shadow=False)]

    def build(self, b, lib):
        low, high = (-6, 0, -5), (6, 6, 7)
        room(b, low, high, lib.surface("concrete_wall_008", tint=[0.32, 0.33, 0.35]), lib.surface("smooth_concrete_floor", tint=[0.42, 0.42, 0.44]),
             plain("roof", [0.05, 0.05, 0.055], 0.95), wall_tile=3, floor_tile=3)
        green = plain("green screen", [0.05, 0.42, 0.09], 0.92, model="fabric", paint="screen")
        curve = [(4.4, -4.2)] + [(0.9 - 0.9 * math.sin(a), -3.3 - 0.9 * math.cos(a)) for a in np.linspace(0, math.pi / 2, 9)] + [(0.0, 0.0)]
        screen = []
        for (y0, z0), (y1, z1) in zip(curve, curve[1:]):
            screen.append([(-3.4, y1 + 0.005, z1), (3.4, y1 + 0.005, z1), (3.4, y0 + 0.005, z0), (-3.4, y0 + 0.005, z0)])

        def bend(p):
            """Flat on the wall and on the floor, round in between."""
            away = np.stack([np.zeros(len(p)), np.clip(0.905 - p[:, 1], 0, None), np.clip(-3.3 - p[:, 2], -10, None).clip(None, 0.9)], 1)
            away[p[:, 1] > 0.9] = [0, 0, 1]
            away[p[:, 2] > -3.301] = [0, 1, 0]
            return (away / np.linalg.norm(away, axis=1, keepdims=True)).astype(np.float32)

        b.quads(green, screen, item="green screen", smooth=bend)
        pipe = plain("grid pipe", [0.1, 0.1, 0.1], 0.5, 0.8)
        b.boxes(pipe, [((0, 5.7, z), (11, 0.05, 0.05)) for z in (-3, -1, 1, 3, 5)] + [((x, 5.75, 1), (0.05, 0.05, 11)) for x in (-4, -1.4, 1.4, 4)], item="lighting grid", casts=False, baked=False)
        b.boxes(pipe, [((x, 2.2, -4.25), (0.06, 4.4, 0.06)) for x in (-3.4, 3.4)] + [((0, 4.42, -4.22), (6.9, 0.06, 0.06))], item="green screen")
        b.quads(glowing("work light panel", [900, 850, 760], "work"), [[(-1.2, 5.62, 0.9), (1.2, 5.62, 0.9), (1.2, 5.62, 2.1), (-1.2, 5.62, 2.1)]], item="lighting grid", casts=False, baked=False)
        b.place("ladder_sectioned_01", -5.1, -2.2, yaw=70, item="ladder", budget=8000)
        b.place("tool_cart", 4.7, -1.8, yaw=-70, item="tool cart", budget=12000)
        b.place("modular_airduct_circular_01", -3.5, -4.6, y=4.6, item="air duct", budget=9000, casts=False)
        b.place("cardboard_box_01", 4.9, 0.4, yaw=20, item="boxes", budget=2500)
        b.place("wooden_crate_02", -4.9, 1.0, yaw=10, item="crates")
        b.place("wooden_crate_01", -4.9, 1.2, y=0.46, yaw=95, item="crates")
        b.place("dining_chair_02", -3.9, 2.6, yaw=120, item="chairs", budget=6000)
        b.place("vintage_video_camera", 4.65, -1.75, y=0.96, yaw=30, item="old camera", budget=6000)


ALL = {"office": Office(), "living": Living(), "alley": Alley(), "desert": Desert(), "stage": Stage()}
