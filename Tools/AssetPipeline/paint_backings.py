"""Build the views beyond the sets as models, and photograph each one by day and by night. Run inside Blender's Python:

    python3 paint_backings.py OUT_DIR [street] [cinema] [skyline] [shops]

A film studio hangs a painted or photographed backing behind a window. These are the game's: a row of town houses across
the street, a small picture house at the end of the alley, the city at night, and a row of shops as one sees them from a café.
Everything on them is modelled here, so
they carry nobody else's licence.

The day picture holds how much light every point gives back under an even sky (1 is white). The night picture holds what
glows, and what that glow falls on, as a share of the brightness that set_layouts.py gives the backing.
"""
import math
import pathlib
import random
import sys

import bpy
import numpy as np

FONT = next((p for p in ("/System/Library/Fonts/Supplemental/Futura.ttc", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf") if pathlib.Path(p).exists()), None)


def fastest():
    """The graphics chip of a Mac does in seconds what its processor does in minutes."""
    try:
        settings = bpy.context.preferences.addons["cycles"].preferences
        settings.compute_device_type = "METAL"
        settings.get_devices()
        chips = [d for d in settings.devices if d.type == "METAL"]
        for device in settings.devices:
            device.use = device.type == "METAL"
        return "GPU" if chips else "CPU"
    except (KeyError, TypeError):
        return "CPU"


class Kit:
    """Boxes and sheets, gathered by material and turned into one mesh each."""

    def __init__(self, seed):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.random = random.Random(seed)
        self.parts, self.materials, self.lamps, self.glow = {}, {}, [], []

    # Materials ----------------------------------------------------------------------------------------------------

    def material(self, name, colour=(0.5, 0.5, 0.5), rough=0.8, bricks=None, stains=0.35, wave=0.0, glow=0.0, metal=0.0, spots=0.0, relief=0.6):
        """Weathered paint, plaster, brick or metal. `glow` switches on at night."""
        if name in self.materials:
            return name
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nodes, links = m.node_tree.nodes, m.node_tree.links
        shader = nodes["Principled BSDF"]
        shader.inputs["Roughness"].default_value = rough
        shader.inputs["Metallic"].default_value = metal
        self.materials[name] = m
        if glow:
            shader.inputs["Emission Color"].default_value = (*colour, 1)
            shader.inputs["Base Color"].default_value = (*(0.55 * c + 0.05 for c in colour), 1)
            self.glow.append((shader.inputs["Emission Strength"], glow))
            return name

        place = nodes.new("ShaderNodeNewGeometry")
        split, flat = nodes.new("ShaderNodeSeparateXYZ"), nodes.new("ShaderNodeCombineXYZ")
        links.new(place.outputs["Position"], split.inputs[0])
        side = nodes.new("ShaderNodeMath")
        links.new(split.outputs["X"], side.inputs[0]), links.new(split.outputs["Y"], side.inputs[1])
        links.new(side.outputs[0], flat.inputs["X"]), links.new(split.outputs["Z"], flat.inputs["Y"])

        def noise(scale, detail=8):
            n = nodes.new("ShaderNodeTexNoise")
            n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = scale, detail
            links.new(place.outputs["Position"], n.inputs["Vector"])
            return n.outputs["Fac"]

        def mixed(a, b, factor, mode="MIX"):
            x = nodes.new("ShaderNodeMix")
            x.data_type, x.blend_type = "RGBA", mode
            for slot, value in ((6, a), (7, b), (0, factor)):
                if isinstance(value, tuple):
                    x.inputs[slot].default_value = (*value, 1)
                elif isinstance(value, float):
                    x.inputs[slot].default_value = value
                else:
                    links.new(value, x.inputs[slot])
            return x.outputs[2]

        def between(source, low, high):
            r = nodes.new("ShaderNodeMapRange")
            r.inputs[1].default_value, r.inputs[2].default_value = low, high
            links.new(source, r.inputs[0])
            return r.outputs[0]

        dark = tuple(c * 0.55 for c in colour)
        surface, height = mixed(colour, dark, between(noise(1.3), 0.35, 0.8)), noise(9)
        if bricks:
            b = nodes.new("ShaderNodeTexBrick")
            links.new(flat.outputs[0], b.inputs["Vector"])
            b.inputs["Color1"].default_value, b.inputs["Color2"].default_value = (*colour, 1), (*bricks, 1)
            b.inputs["Mortar"].default_value = (*(0.32 + 0.4 * sum(colour) / 3 for _ in range(3)), 1)
            for key, value in {"Scale": 1.0, "Brick Width": 0.24, "Row Height": 0.08, "Mortar Size": 0.008, "Mortar Smooth": 0.3, "Bias": -0.1}.items():
                b.inputs[key].default_value = value
            surface = mixed(b.outputs["Color"], dark, between(noise(0.8), 0.5, 0.95))
            height = b.outputs["Fac"]
        if stains:
            # Rain leaves soot where it cannot reach, and streaks below every ledge.
            shade = nodes.new("ShaderNodeAmbientOcclusion")
            shade.inputs["Distance"].default_value, shade.samples = 0.5, 8
            surface = mixed((0.05, 0.045, 0.04), surface, between(shade.outputs["AO"], 0.15, 0.75 + 0.2 * (1 - stains)))
            streak = nodes.new("ShaderNodeTexNoise")
            stretch = nodes.new("ShaderNodeMapping")
            stretch.inputs["Scale"].default_value = (2.4, 0.16, 1)
            links.new(flat.outputs[0], stretch.inputs[0]), links.new(stretch.outputs[0], streak.inputs["Vector"])
            streak.inputs["Scale"].default_value = 2.0
            surface = mixed(surface, tuple(c * 0.4 for c in colour), between(streak.outputs["Fac"], 0.58, 1.0 + (1 - stains)))
        links.new(surface, shader.inputs["Base Color"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = relief, 0.012
        bump.invert = bool(bricks)
        links.new(height, bump.inputs["Height"]), links.new(bump.outputs[0], shader.inputs["Normal"])
        return name

    # Shapes -------------------------------------------------------------------------------------------------------

    def box(self, material, x0, x1, z0, z1, y0=-0.05, y1=0.4):
        """y runs away from the viewer; 0 is the front of the wall."""
        points, faces = self.parts.setdefault(material, ([], []))
        k = len(points)
        points += [(x, y, z) for z in (z0, z1) for y in (y0, y1) for x in (x0, x1)]
        faces += [tuple(k + i for i in f) for f in ((0, 1, 5, 4), (3, 2, 6, 7), (2, 0, 4, 6), (1, 3, 7, 5), (4, 5, 7, 6), (2, 3, 1, 0))]

    def sheet(self, material, corners):
        points, faces = self.parts.setdefault(material, ([], []))
        k = len(points)
        points += corners
        faces.append(tuple(range(k, k + len(corners))))

    def wall(self, material, x0, x1, z0, z1, holes, depth=0.4, front=0.0):
        """A wall built round its openings, given as (x0, x1, z0, z1)."""
        xs = sorted({x0, x1, *(v for h in holes for v in h[:2] if x0 < v < x1)})
        zs = sorted({z0, z1, *(v for h in holes for v in h[2:] if z0 < v < z1)})
        for a, b in zip(xs, xs[1:]):
            start = None
            for c, d in zip(zs, zs[1:]):
                middle = ((a + b) / 2, (c + d) / 2)
                is_open = any(h[0] < middle[0] < h[1] and h[2] < middle[1] < h[3] for h in holes)
                if not is_open and start is None:
                    start = c
                if start is not None and (is_open or d == zs[-1]):
                    self.box(material, a, b, start, c if is_open else d, front, front + depth)
                    start = None

    def ball(self, material, x, y, z, r):
        points, faces = self.parts.setdefault(material, ([], []))
        k, rings, sides = len(points), 5, 8
        points += [(x, y, z - r)] + [(x + r * math.sin(math.pi * i / rings) * math.cos(2 * math.pi * s / sides), y + r * math.sin(math.pi * i / rings) * math.sin(2 * math.pi * s / sides),
                                      z - r * math.cos(math.pi * i / rings)) for i in range(1, rings) for s in range(sides)] + [(x, y, z + r)]
        for s in range(sides):
            t = (s + 1) % sides
            faces.append((k, k + 1 + t, k + 1 + s))
            faces += [(k + 1 + i * sides + s, k + 1 + i * sides + t, k + 1 + (i + 1) * sides + t, k + 1 + (i + 1) * sides + s) for i in range(rings - 2)]
            last = k + 1 + (rings - 2) * sides
            faces.append((last + s, last + t, len(points) - 1))

    def text(self, material, words, x, z, size, y, width=None):
        curve = bpy.data.curves.new(words, "FONT")
        curve.body, curve.size, curve.extrude, curve.align_x, curve.align_y = words, size, 0.012, "CENTER", "CENTER"
        if FONT:
            curve.font = bpy.data.fonts.load(FONT, check_existing=True)
        o = bpy.data.objects.new(words, curve)
        o.location, o.rotation_euler = (x, y, z), (math.pi / 2, 0, 0)
        curve.materials.append(self.materials[material])
        bpy.context.collection.objects.link(o)
        if width:
            bpy.context.view_layer.update()
            o.scale.x = width / max(o.dimensions.x, 1e-3)

    # What stands on a street --------------------------------------------------------------------------------------

    def window(self, x0, x1, z0, z1, frame, stone, lit=None, bars=(1, 2), shutters=None, sill=True, deep=0.16):
        """Sash, sill, curtains and the room behind. `lit` is the strength of the lamp at night."""
        r, t = self.random, 0.045
        for a, b, c, d in ((x0, x1, z0, z0 + t), (x0, x1, z1 - t, z1), (x0, x0 + t, z0, z1), (x1 - t, x1, z0, z1)):
            self.box(frame, a, b, c, d, deep, deep + 0.06)
        for i in range(1, bars[0]):
            x = x0 + (x1 - x0) * i / bars[0]
            self.box(frame, x - 0.014, x + 0.014, z0, z1, deep + 0.01, deep + 0.04)
        for i in range(1, bars[1]):
            z = z0 + (z1 - z0) * i / bars[1]
            self.box(frame, x0, x1, z - 0.018, z + 0.018, deep, deep + 0.05)
        if sill:
            self.box(stone, x0 - 0.08, x1 + 0.08, z0 - 0.1, z0, -0.1, 0.3)
            self.box(stone, x0 - 0.06, x1 + 0.06, z1, z1 + 0.16, -0.035, 0.3)
        if shutters:
            w = (x1 - x0) * 0.5
            for a in (x0 - w - 0.02, x1 + 0.02):
                self.box(shutters, a, a + w, z0, z1, -0.05, 0.0)
                for k in range(int((z1 - z0) / 0.07)):
                    self.box(shutters, a + 0.05, a + w - 0.05, z0 + 0.04 + k * 0.07, z0 + 0.075 + k * 0.07, -0.075, -0.05)
        # The pane gives back a little of the sky.
        self.sheet("pane", [(x0, deep + 0.03, z0), (x1, deep + 0.03, z0), (x1, deep + 0.03, z1), (x0, deep + 0.03, z1)])
        tone = r.choice(["lamplight", "lamplight", "bulb", "television"]) if lit else None
        back = f"{tone} {lit:.2f}" if lit else "dark room"
        if lit:
            colour = {"lamplight": (1, 0.56, 0.22), "bulb": (1, 0.74, 0.45), "television": (0.35, 0.55, 1)}[tone]
            self.material(back, colour, glow=lit)
        self.sheet(back, [(x0 - 0.2, 1.1, z0 - 0.2), (x1 + 0.2, 1.1, z0 - 0.2), (x1 + 0.2, 1.1, z1 + 0.2), (x0 - 0.2, 1.1, z1 + 0.2)])
        if lit and tone != "television" and r.random() < 0.6:
            # Somebody's furniture against the light.
            x, w = r.uniform(x0, x1 - 0.3), r.uniform(0.25, 0.6)
            self.box("silhouette", x, x + w, z0 - 0.1, z0 + r.uniform(0.15, 0.5) * (z1 - z0), 0.8, 0.95)
        kind = r.random()
        cloth = r.choice(["linen", "net", "green cloth", "rose cloth"])
        if kind < 0.7:
            open_to = r.uniform(0.12, 0.36) * (x1 - x0)
            for a, b in ((x0, x0 + open_to), (x1 - open_to, x1)):
                n = 14
                for k in range(n):
                    u, v = a + (b - a) * k / n, a + (b - a) * (k + 1) / n
                    self.sheet(cloth, [(u, 0.34 + 0.025 * math.sin(k * 2.1), z0), (v, 0.34 + 0.025 * math.sin(k * 2.1 + 2.1), z0), (v, 0.34 + 0.025 * math.sin(k * 2.1 + 2.1), z1), (u, 0.34 + 0.025 * math.sin(k * 2.1), z1)])
        elif kind < 0.9:
            low = z1 - r.uniform(0.25, 0.8) * (z1 - z0)
            for k in range(int((z1 - low) / 0.05)):
                self.box("blind", x0 + 0.03, x1 - 0.03, z1 - 0.05 - k * 0.05, z1 - 0.012 - k * 0.05, 0.27, 0.29)

    def common(self):
        self.material("dark room", (0.035, 0.033, 0.03), stains=0)
        self.material("silhouette", (0.02, 0.018, 0.016), stains=0)
        self.material("linen", (0.62, 0.57, 0.47), stains=0), self.material("net", (0.72, 0.72, 0.68), stains=0), self.material("blind", (0.66, 0.62, 0.52), stains=0)
        self.material("green cloth", (0.16, 0.25, 0.17), stains=0), self.material("rose cloth", (0.42, 0.18, 0.16), stains=0)
        self.material("iron", (0.05, 0.05, 0.055), 0.5, stains=0.1)
        m = bpy.data.materials.new("pane")
        m.use_nodes = True
        nodes, links = m.node_tree.nodes, m.node_tree.links
        nodes.clear()
        clear, shiny, mix, out = (nodes.new(f"ShaderNode{k}") for k in ("BsdfTransparent", "BsdfGlossy", "MixShader", "OutputMaterial"))
        clear.inputs[0].default_value = (0.86, 0.9, 0.88, 1)
        shiny.inputs["Roughness"].default_value = 0.05
        mix.inputs[0].default_value = 0.14
        links.new(clear.outputs[0], mix.inputs[1]), links.new(shiny.outputs[0], mix.inputs[2]), links.new(mix.outputs[0], out.inputs[0])
        self.materials["pane"] = m

    def railing(self, x0, x1, z, height, y0):
        self.box("iron", x0, x1, z + height, z + height + 0.04, y0 - 0.02, y0 + 0.02)
        self.box("iron", x0, x1, z + 0.06, z + 0.09, y0 - 0.012, y0 + 0.012)
        for k in range(int((x1 - x0) / 0.11) + 1):
            self.box("iron", x0 + k * 0.11, x0 + k * 0.11 + 0.016, z, z + height, y0 - 0.008, y0 + 0.008)

    def tree(self, x, z, height, spread, y=-2.5):
        """A street tree: a trunk and a few thousand leaves."""
        r = self.random
        self.material("bark", (0.16, 0.12, 0.09))
        for n, c in enumerate(((0.1, 0.19, 0.05), (0.16, 0.26, 0.07), (0.07, 0.13, 0.045))):
            self.material(f"leaf {n}", c, 0.6, stains=0)
        self.box("bark", x - 0.09, x + 0.09, z, z + height * 0.6, y - 0.09, y + 0.09)
        blobs = [(x + r.uniform(-0.6, 0.6) * spread, y + r.uniform(-0.4, 0.4) * spread, z + height * r.uniform(0.55, 0.92), spread * r.uniform(0.35, 0.6)) for _ in range(9)]
        for cx, cy, cz, size in blobs:
            for _ in range(900):
                d = np.array([r.gauss(0, 1) for _ in range(3)])
                p = np.array([cx, cy, cz]) + d / np.linalg.norm(d) * size * r.uniform(0.55, 1.0) ** 0.6
                a, b = np.array([r.gauss(0, 1) for _ in range(3)]), np.array([r.gauss(0, 1) for _ in range(3)])
                a, b = a / np.linalg.norm(a) * 0.055, b / np.linalg.norm(b) * 0.04
                self.sheet(f"leaf {r.choice((0, 0, 1, 2))}", [tuple(p - a), tuple(p + b), tuple(p + a), tuple(p - b)])

    def lamp(self, x, y, z, power, colour, size=0.2):
        light = bpy.data.lights.new("lamp", "AREA")
        light.shape, light.size, light.energy, light.color = "DISK", size, power, colour
        o = bpy.data.objects.new("lamp", light)
        o.location = (x, y, z)
        bpy.context.collection.objects.link(o)
        self.lamps.append(o)
        return o

    # Photographs --------------------------------------------------------------------------------------------------

    def finish(self):
        for name, (points, faces) in self.parts.items():
            mesh = bpy.data.meshes.new(name)
            mesh.from_pydata(points, [], faces)
            mesh.materials.append(self.materials[name])
            o = bpy.data.objects.new(name, mesh)
            bpy.context.collection.objects.link(o)

    def photograph(self, out, name, x0, x1, z0, z1, width=2048, night_sky=(0.004, 0.006, 0.013), samples=64, clear=False, eye=None):
        """`eye` is how far in front of the picture somebody stands, and how high their eyes are. Without it nothing gets
        smaller with distance, which is right for a view from an upper floor and wrong for a street one could step out into."""
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising = fastest(), samples, True
        scene.cycles.max_bounces, scene.cycles.transparent_max_bounces = 4, 12
        scene.view_settings.view_transform = "Standard"
        scene.render.resolution_x, scene.render.resolution_y = width, round(width * (z1 - z0) / (x1 - x0))
        scene.render.film_transparent = clear
        scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA" if clear else "RGB"
        camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
        camera.data.type, camera.data.ortho_scale, camera.data.clip_end = "ORTHO", x1 - x0, 200
        camera.location, camera.rotation_euler = ((x0 + x1) / 2, -60, (z0 + z1) / 2), (math.pi / 2, 0, 0)
        if eye:
            camera.data.type, camera.data.lens = "PERSP", camera.data.sensor_width * eye[0] / (x1 - x0)
            camera.data.shift_y = ((z0 + z1) / 2 - eye[1]) / (x1 - x0)
            camera.location = ((x0 + x1) / 2, -eye[0], eye[1])
        bpy.context.collection.objects.link(camera)
        scene.camera = camera
        scene.world = scene.world or bpy.data.worlds.new("sky")
        scene.world.use_nodes = True
        sky = scene.world.node_tree.nodes.get("Background") or scene.world.node_tree.nodes.new("ShaderNodeBackground")
        for time in ("day", "night"):
            sky.inputs[0].default_value = (1, 1, 1, 1) if time == "day" else (*night_sky, 1)
            for slot, strength in self.glow:
                slot.default_value = strength if time == "night" else 0
            for lamp in self.lamps:
                lamp.hide_render = time == "day"
            scene.render.filepath = str(out / f"backing_{name}_{time}.png")
            bpy.ops.render.render(write_still=True)
            print(f"PAINTED {name} by {time}")


def street(out):
    """Town houses across a residential street, seen from the second floor. x is the depth of the living room."""
    k = Kit(11)
    k.common()
    k.material("stone", (0.6, 0.57, 0.5)), k.material("white paint", (0.72, 0.7, 0.65), 0.5, stains=0.2), k.material("green paint", (0.1, 0.17, 0.13), 0.5, stains=0.2)
    k.material("slate", (0.13, 0.14, 0.16), 0.6), k.material("road", (0.09, 0.09, 0.095)), k.material("pavement", (0.35, 0.34, 0.32))
    houses = [  # left, right, roof, wall, bricks, frames, shutters, columns
        (-12.0, -6.6, 2.9, ("ochre plaster", (0.62, 0.44, 0.24)), None, "white paint", "green paint", 3),
        (-6.6, -1.4, 1.7, ("red brick", (0.38, 0.14, 0.09)), (0.5, 0.21, 0.13), "white paint", None, 3),
        (-1.4, 4.6, 3.7, ("cream plaster", (0.66, 0.6, 0.48)), None, "green paint", None, 4),
        (4.6, 12.0, 2.3, ("brown brick", (0.3, 0.17, 0.11)), (0.4, 0.25, 0.16), "white paint", "slate", 4),
    ]
    for n, (x0, x1, roof, (name, colour), bricks, frame, shutters, columns) in enumerate(houses):
        k.material(name, colour, bricks=bricks)
        holes, width = [], (x1 - x0) / columns
        floors = [z for z in (-2.75, 0.15, 3.05) if z + 1.9 < roof]
        for floor, z in enumerate(floors):
            for c in range(columns):
                middle, w, h = x0 + width * (c + 0.5), 0.92, 1.62
                door = floor == 1 and n in (0, 2) and c == columns // 2
                hole = (middle - w / 2, middle + w / 2, z - (0.62 if door else 0), z + h)
                holes.append(hole)
                lit = k.random.choice([0.35, 0.6, 0.9]) if k.random.random() < 0.42 else None
                k.window(*hole, frame, "stone", lit, bars=(2, 4 if door else 3), shutters=shutters if not door else None, sill=not door)
                if door:
                    k.box("stone", middle - 1.1, middle + 1.1, z - 0.78, z - 0.62, -0.95, 0.05)
                    k.railing(middle - 1.08, middle + 1.08, z - 0.62, 0.95, -0.92)
                    k.box("bark" if "bark" in k.materials else k.material("clay", (0.45, 0.2, 0.12)), middle - 0.9, middle - 0.55, z - 0.62, z - 0.36, -0.8, -0.5)
        # Shops on the ground floor.
        shop = (x0 + 0.5, x1 - 0.5, -6.2, -3.95)
        holes.append(shop)
        lit = 0.8 if n in (1, 2) else None
        k.window(*shop, "green paint" if n % 2 else "white paint", "stone", lit, bars=(4, 1), sill=False)
        stripe = [k.material("awning red", (0.5, 0.1, 0.07), stains=0.1), k.material("awning white", (0.75, 0.72, 0.64), stains=0.1)]
        if n in (0, 2):
            for s in range(int((x1 - x0 - 0.6) / 0.3)):
                a = x0 + 0.3 + s * 0.3
                k.sheet(stripe[s % 2], [(a, -1.3, -4.35), (a + 0.3, -1.3, -4.35), (a + 0.3, -0.02, -3.75), (a, -0.02, -3.75)])
                k.sheet(stripe[s % 2], [(a, -1.3, -4.55), (a + 0.3, -1.3, -4.55), (a + 0.3, -1.3, -4.35), (a, -1.3, -4.35)])
        else:
            k.box("green paint", x0 + 0.3, x1 - 0.3, -3.92, -3.45, -0.12, 0.02)
        k.wall(name, x0, x1, -6.5, roof - 0.35, holes)
        k.box("stone", x0 - 0.02, x1 + 0.02, -3.42, -3.24, -0.16, 0.2)
        for step, out_by in enumerate((0.12, 0.24, 0.34)):
            k.box("stone", x0 - 0.04, x1 + 0.04, roof - 0.35 + step * 0.1, roof - 0.25 + step * 0.1, -out_by, 0.4)
        for d in range(int((x1 - x0) / 0.32)):
            k.box("stone", x0 + 0.06 + d * 0.32, x0 + 0.2 + d * 0.32, roof - 0.47, roof - 0.35, -0.14, 0.05)
        k.box("iron", x1 - 0.12, x1 - 0.02, -6.5, roof - 0.4, -0.12, -0.02)
    k.box("pavement", -12, 12, -6.9, -6.38, -3, 0.2)
    for x in (-8.7, 2.4, 9.3):
        k.tree(x, -6.4, 4.6, 1.5)
    for x in (-3.6, 7.0):
        o = k.lamp(x, -2.4, -2.4, 260, (1, 0.62, 0.3), 0.3)
        o.rotation_euler = (math.radians(12), 0, 0)
        k.box("iron", x - 0.05, x + 0.05, -6.4, -2.3, -2.45, -2.35)
        k.ball(k.material("street lamp", (1, 0.7, 0.4), glow=5), x, -2.4, -2.2, 0.16)
    k.finish()
    k.photograph(out, "street", -12, 12, -6.5, 5.5, clear=True)


def cinema(out):
    """A small picture house across the street at the end of the alley."""
    k = Kit(5)
    k.common()
    k.material("stone", (0.42, 0.4, 0.37)), k.material("white paint", (0.55, 0.53, 0.48), 0.5), k.material("black paint", (0.03, 0.03, 0.032), 0.4, stains=0.1)
    k.material("red brick", (0.33, 0.12, 0.08), bricks=(0.44, 0.18, 0.11)), k.material("brown brick", (0.24, 0.15, 0.1), bricks=(0.33, 0.21, 0.14))
    k.material("plaster", (0.5, 0.44, 0.34)), k.material("deep plaster", (0.36, 0.3, 0.23)), k.material("brass", (0.6, 0.42, 0.16), 0.35, metal=0.8, stains=0.1)
    k.material("pavement", (0.26, 0.26, 0.25)), k.material("far brick", (0.13, 0.09, 0.075), bricks=(0.17, 0.12, 0.1))
    k.material("bulbs", (1, 0.72, 0.4), glow=6), k.material("sign light", (1, 0.86, 0.66), glow=1.15), k.material("red tube", (1, 0.07, 0.04), glow=4.5), k.material("blue tube", (0.12, 0.5, 1), glow=3)
    k.material("foyer", (1, 0.6, 0.28), glow=0.75), k.material("letters", (0.02, 0.02, 0.022), stains=0), k.material("red enamel", (0.34, 0.03, 0.025), 0.35, stains=0.1)

    # The picture house.
    x0, x1 = -4.5, 4.7
    doors = [(-2.3 + i * 1.18, -2.3 + i * 1.18 + 1.04, 0.15, 2.55) for i in range(4)]
    cases = [(-4.05, -2.7, 0.75, 2.6), (2.8, 4.2, 0.75, 2.6)]
    upper = [(-3.7, -2.9, 5.4, 7.9), (-2.4, -1.6, 5.4, 7.9), (1.8, 2.6, 5.4, 7.9), (3.1, 3.9, 5.4, 7.9)]
    k.wall("plaster", x0, x1, 0, 9.4, doors + cases + upper)
    for i, w in enumerate(upper):
        k.window(*w, "black paint", "stone", 0.4 if i == 2 else None, bars=(2, 5), sill=False)
    for x in (-4.45, -2.72, -1.4, 1.42, 2.78, 4.35):
        k.box("deep plaster", x - 0.1, x + 0.18, 4.5, 10.1, -0.22, 0.05)
        k.box("deep plaster", x - 0.02, x + 0.1, 4.5, 10.3, -0.32, -0.2)
    for step in range(4):
        k.box("plaster", x0 + 1.05 * step, x1 - 1.05 * step, 9.4 + 0.42 * step, 9.82 + 0.42 * step, -0.1, 0.5)
        k.box("stone", x0 + 1.05 * step - 0.05, x1 - 1.05 * step + 0.05, 9.78 + 0.42 * step, 9.86 + 0.42 * step, -0.2, 0.5)
    for d in doors:
        k.sheet("foyer", [(d[0], 1.6, d[2]), (d[1], 1.6, d[2]), (d[1], 1.6, d[3]), (d[0], 1.6, d[3])])
        for a in (d[0], d[0] + 0.5):
            for r in ((a, a + 0.05, d[2], d[3]), (a + 0.47, a + 0.52, d[2], d[3]), (a, a + 0.52, d[2], d[2] + 0.22), (a, a + 0.52, d[3] - 0.1, d[3])):
                k.box("brass", *r, 0.45, 0.5)
            k.box("brass", a + 0.4, a + 0.44, 1.0, 1.5, 0.38, 0.42)
        k.sheet("pane", [(d[0], 0.48, d[2]), (d[1], 0.48, d[2]), (d[1], 0.48, d[3]), (d[0], 0.48, d[3])])
        k.box("silhouette", d[0] + 0.2, d[0] + 0.5, 0.15, 1.3, 1.2, 1.4)
    # Posters for pictures nobody has made yet: a moon over dunes, and a door left open.
    for (a, b, c, d), (sky_colour, land, light) in zip(cases, (((0.08, 0.16, 0.34), (0.7, 0.3, 0.08), (0.95, 0.85, 0.6)), ((0.42, 0.05, 0.04), (0.05, 0.03, 0.03), (0.98, 0.75, 0.3)))):
        tag = "a" if a < 0 else "b"
        k.material(f"poster sky {tag}", sky_colour, glow=0.55), k.material(f"poster land {tag}", land, glow=0.55), k.material(f"poster light {tag}", light, glow=0.7)
        k.sheet(f"poster sky {tag}", [(a, 0.2, c), (b, 0.2, c), (b, 0.2, d), (a, 0.2, d)])
        if tag == "a":
            k.sheet("poster land a", [(a, 0.19, c + 0.35), (a + 0.5, 0.19, c + 0.75), (b, 0.19, c + 0.5), (b, 0.19, c + 0.3), (a, 0.19, c + 0.3)])
            k.sheet("poster light a", [(a + 0.9 + 0.2 * math.cos(t * math.pi / 12), 0.19, d - 0.5 + 0.2 * math.sin(t * math.pi / 12)) for t in range(24)])
        else:
            k.sheet("poster light b", [(a + 0.55, 0.19, c + 0.4), (a + 0.95, 0.19, c + 0.3), (a + 0.95, 0.19, d - 0.35), (a + 0.55, 0.19, d - 0.45)])
            k.sheet("poster land b", [(a + 0.68, 0.18, c + 0.5), (a + 0.8, 0.18, c + 0.5), (a + 0.78, 0.18, c + 1.15), (a + 0.7, 0.18, c + 1.15)])
        k.text("letters", "MOONRISE" if tag == "a" else "AJAR", (a + b) / 2, c + 0.16, 0.2, 0.17, (b - a) * 0.75)
        for r in ((a - 0.07, b + 0.07, c - 0.07, c), (a - 0.07, b + 0.07, d, d + 0.07), (a - 0.07, a, c, d), (b, b + 0.07, c, d)):
            k.box("brass", *r, -0.08, 0.2)
    # The canopy with its letters and bulbs.
    a, b, low, high = -3.7, 3.9, 3.15, 4.35
    k.box("red enamel", a, b, low, high, -2.2, 0)
    k.box("sign light", a + 0.18, b - 0.18, low + 0.2, high - 0.2, -2.24, -2.2)
    k.text("letters", "NOW SHOWING", 0.1, high - 0.42, 0.34, -2.26, 3.4), k.text("letters", "THE LAST REEL", 0.1, low + 0.42, 0.42, -2.26, 5.4)
    for z in (low + 0.1, high - 0.1):
        for i in range(int((b - a) / 0.17)):
            k.ball("bulbs", a + 0.09 + i * 0.17, -2.26, z, 0.036)
    for i in range(10):
        for j in range(3):
            k.ball("bulbs", a + 0.5 + i * 0.73, -1.8 + j * 0.6, low - 0.03, 0.05)
    # The upright sign.
    k.box("red enamel", -0.55, 0.65, 4.9, 10.6, -0.95, -0.1)
    for i, letter in enumerate("LANTERN"):
        k.text("sign light", letter, 0.05, 10.05 - i * 0.74, 0.62, -0.98)
    for x in (-0.47, 0.57):
        for i in range(33):
            k.ball("bulbs", x, -0.98, 5.0 + i * 0.17, 0.034)

    # Neighbours.
    for x0, x1, wall, roof, columns, frame in ((-12.0, -4.5, "red brick", 11.2, 4, "white paint"), (4.7, 12.0, "brown brick", 10.6, 4, "black paint")):
        holes, width = [], (x1 - x0) / columns
        for z in (4.4, 7.4):
            for c in range(columns):
                middle = x0 + width * (c + 0.5)
                hole = (middle - 0.5, middle + 0.5, z, z + 1.75)
                holes.append(hole)
                k.window(*hole, frame, "stone", k.random.choice([0.3, 0.5, 0.8]) if k.random.random() < 0.45 else None, bars=(2, 2))
        shop = (x0 + 0.7, x1 - 0.7, 0.55, 2.9)
        holes.append(shop)
        k.window(*shop, frame, "stone", 0.45 if x0 > 0 else None, bars=(3, 1), sill=False)
        k.box("black paint", x0 + 0.4, x1 - 0.4, 3.0, 3.55, -0.14, 0.02)
        k.wall(wall, x0, x1, 0, roof - 0.3, holes)
        for step in range(3):
            k.box("stone", x0, x1, roof - 0.3 + step * 0.1, roof - 0.2 + step * 0.1, -0.1 - 0.1 * step, 0.4)
        k.box("stone", x0, x1, 3.66, 3.84, -0.14, 0.2)
    k.text("red tube", "ROOMS", 5.35, 7.0, 0.42, -0.6)
    k.text("blue tube", "24 HOURS", 8.3, 3.28, 0.3, -0.18, 2.2)
    # An iron stair on the left house, and what rises behind.
    for z in (3.95, 6.95):
        k.box("iron", -9.9, -5.4, z, z + 0.05, -1.0, 0)
        k.railing(-9.9, -5.4, z, 0.9, -1.0)
        for s in range(14):
            k.box("iron", -9.3 + s * 0.2, -9.05 + s * 0.2, z + 0.1 + s * 0.2, z + 0.13 + s * 0.2, -0.75, -0.25)
    holes = [(x, x + 0.7, z, z + 1.1) for x in np.arange(-11, 11, 1.7) for z in (10.9,)]
    k.wall("far brick", -12, 12, 0, 12.5, holes, front=4)
    for h in holes:
        name = k.material("far window", (1, 0.6, 0.28), glow=0.35) if k.random.random() < 0.35 else "dark room"
        k.sheet(name, [(h[0], 4.3, h[2]), (h[1], 4.3, h[2]), (h[1], 4.3, h[3]), (h[0], 4.3, h[3])])
    k.box("pavement", -12, 12, -0.2, 0.15, -3.0, 2)
    for x in (-6.4, 7.6):
        k.box("iron", x - 0.05, x + 0.05, 0.1, 4.6, -2.85, -2.75)
        k.ball(k.material("street lamp", (1, 0.7, 0.4), glow=5), x, -2.8, 4.75, 0.17)
        o = k.lamp(x, -2.8, 4.7, 200, (1, 0.62, 0.3), 0.3)
        o.rotation_euler = (math.radians(20), 0, 0)
    k.finish()
    k.photograph(out, "cinema", -12, 12, 0, 12)


def skyline(out):
    """Rows of towers, each paler than the one in front, with rooms still lit."""
    k = Kit(23)
    r = k.random
    for n, c in enumerate(((1, 0.62, 0.3), (1, 0.78, 0.5), (0.75, 0.88, 1), (1, 0.5, 0.2))):
        for level, strength in enumerate((0.25, 0.55, 1.0)):
            k.material(f"room {n}{level}", c, glow=strength)
    k.material("beacon", (1, 0.05, 0.03), glow=6)
    rows = 6
    for row in range(rows):
        far = row / (rows - 1)
        shade = tuple(a + (b - a) * far for a, b in zip((0.1, 0.095, 0.1), (0.52, 0.56, 0.62)))
        k.material(f"tower {row}", shade, 0.7, stains=0, wave=0)
        # The glow of the streets climbs up the far towers.
        x, y = -13.5, row * 3.0
        while x < 13:
            w, h = r.uniform(1.0, 2.4) * (1 - 0.35 * far), r.uniform(1.8, 5.6) * (0.75 + 0.55 * math.sin(row * 1.7 + x * 0.35) ** 2) + far * 2.2
            steps = [(x, x + w, h)] + ([(x + w * 0.2, x + w * 0.8, h + r.uniform(0.3, 1.1))] if r.random() < 0.5 else [])
            for a, b, top in steps:
                k.box(f"tower {row}", a, b, -3, top, y, y + 1)
            top = steps[-1][2]
            if r.random() < 0.3:
                k.box(f"tower {row}", x + w / 2 - 0.015, x + w / 2 + 0.015, top, top + 0.8, y, y + 0.03)
                k.ball("beacon", x + w / 2, y, top + 0.8, 0.035)
            elif r.random() < 0.3 and row < 3:
                k.box(f"tower {row}", x + w * 0.3, x + w * 0.3 + 0.36, top + 0.16, top + 0.55, y, y + 0.3)
                for leg in (0.02, 0.3):
                    k.box(f"tower {row}", x + w * 0.3 + leg, x + w * 0.3 + leg + 0.03, top, top + 0.2, y, y + 0.03)
            # Panes, and the rooms that are lit: whole floors in an office, single rooms in a house.
            pitch, tall = r.uniform(0.13, 0.2) * (1 - 0.4 * far), r.uniform(0.2, 0.27) * (1 - 0.4 * far)
            office, share = r.random() < 0.4, r.uniform(0.12, 0.42)
            z = -2.8
            k.material(f"glass {row}", tuple(c * 0.45 for c in shade), 0.3, stains=0)
            while z < h - tall:
                floor_lit = r.random() < share
                a = x + 0.08
                while a < x + w - pitch:
                    lit = floor_lit and r.random() < 0.85 if office else r.random() < share
                    name = f"room {2 if office else r.choice((0, 0, 1, 3))}{r.choice((0, 0, 1, 1, 2))}" if lit else f"glass {row}"
                    k.sheet(name, [(a, y - 0.004, z), (a + pitch * 0.62, y - 0.004, z), (a + pitch * 0.62, y - 0.004, z + tall * 0.6), (a, y - 0.004, z + tall * 0.6)])
                    a += pitch
                z += tall
            x += w + r.uniform(-0.05, 0.35)
    # The sky itself: pale by day, and at night it keeps some of the city's light.
    m = bpy.data.materials.new("sky")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]
    place, split, spread, ramp = (nodes.new(f"ShaderNode{n}") for n in ("NewGeometry", "SeparateXYZ", "MapRange", "ValToRGB"))
    links.new(place.outputs["Position"], split.inputs[0]), links.new(split.outputs["Z"], spread.inputs[0]), links.new(spread.outputs[0], ramp.inputs[0])
    spread.inputs[1].default_value, spread.inputs[2].default_value = 0, 10
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (0.075, 0.042, 0.026, 1), (0.008, 0.011, 0.024, 1)
    shader.inputs["Base Color"].default_value = (0.86, 0.9, 0.95, 1)
    links.new(ramp.outputs[0], shader.inputs["Emission Color"])
    k.glow.append((shader.inputs["Emission Strength"], 1.0))
    k.materials["sky"] = m
    k.sheet("sky", [(-20, 40, -6), (20, 40, -6), (20, 40, 14), (-20, 40, 14)])
    k.finish()
    k.photograph(out, "skyline", -13, 13, -3, 10, night_sky=(0.01, 0.0085, 0.009))


def shops(out):
    """The other side of a small street in the evening, seen from a table at a café window."""
    k = Kit(37)
    r = k.random
    k.common()
    k.material("stone", (0.5, 0.47, 0.41)), k.material("cream paint", (0.66, 0.6, 0.47), 0.5, stains=0.2), k.material("shop green", (0.045, 0.12, 0.085), 0.35, stains=0.1)
    k.material("shop red", (0.3, 0.045, 0.035), 0.35, stains=0.1), k.material("shop blue", (0.05, 0.09, 0.17), 0.35, stains=0.1), k.material("slate", (0.13, 0.14, 0.16), 0.6), k.material("clay", (0.45, 0.2, 0.12), stains=0.1)
    k.material("pavement", (0.27, 0.26, 0.25), 0.35), k.material("road", (0.055, 0.055, 0.06), 0.24, stains=0, relief=0.05), k.material("kerb", (0.34, 0.33, 0.31), 0.5)
    k.material("shop light", (1, 0.62, 0.3), glow=0.75), k.material("cool light", (0.72, 0.9, 1), glow=0.6), k.material("letters", (1, 0.8, 0.52), glow=2.6), k.material("green cross", (0.05, 1, 0.3), glow=3.4)
    k.material("lamp glass", (1, 0.72, 0.42), glow=6), k.material("shelf", (0.2, 0.11, 0.06), stains=0), k.material("shutter", (0.3, 0.31, 0.32), 0.45, metal=0.5)
    paints = [k.material(f"spine {i}", c, 0.7, stains=0) for i, c in enumerate(((0.42, 0.06, 0.05), (0.06, 0.13, 0.28), (0.55, 0.42, 0.18), (0.08, 0.2, 0.12), (0.6, 0.55, 0.45), (0.25, 0.1, 0.2)))]
    blooms = [k.material(f"bloom {i}", c, 0.7, stains=0) for i, c in enumerate(((0.75, 0.1, 0.12), (0.85, 0.62, 0.1), (0.8, 0.45, 0.55), (0.75, 0.72, 0.68), (0.4, 0.16, 0.5)))]
    k.material("stem", (0.07, 0.18, 0.05), stains=0)

    # Behind every pane it is dark, unless somebody has left a lamp on.
    k.box("dark room", -15, 15, -0.5, 14, 3.2, 3.3), k.box("dark room", -15, 15, 3.05, 3.3, 0.45, 3.2), k.box("dark room", -15, 15, 6.35, 6.6, 0.45, 3.2), k.box("dark room", -15, 15, 9.3, 9.5, 0.45, 3.2)

    houses = [  # left, right, roof, wall, bricks, frames of the windows, how many windows a floor
        (-12.5, -4.9, 9.4, ("red brick", (0.36, 0.14, 0.09)), (0.47, 0.2, 0.12), "cream paint", 4),
        (-4.9, 2.0, 8.7, ("ochre plaster", (0.62, 0.45, 0.25)), None, "shop green", 3),
        (2.0, 12.5, 9.8, ("grey plaster", (0.42, 0.42, 0.4)), None, "cream paint", 5),
    ]
    fronts = {0: [(-10.9, -6.3)], 1: [(-2.7, 1.4)], 2: [(2.6, 5.6), (6.6, 10.8)]}
    doors = {0: [(-5.95, -5.15)], 1: [(-4.4, -3.5)], 2: []}
    for n, (x0, x1, roof, (name, colour), bricks, frame, columns) in enumerate(houses):
        k.material(name, colour, bricks=bricks)
        holes, width = [], (x1 - x0) / columns
        for z in (4.3, 7.2):
            for c in range(columns):
                middle = x0 + width * (c + 0.5)
                hole = (middle - 0.5, middle + 0.5, z, z + 1.75)
                holes.append(hole)
                k.window(*hole, frame, "stone", r.choice([0.3, 0.5, 0.8]) if r.random() < 0.5 else None, bars=(2, 3), shutters="shop green" if n == 0 else None)
        for a, b in doors[n]:
            holes.append((a, b, 0.32, 2.75))
            k.box("shop blue" if n else "shop red", a + 0.05, b - 0.05, 0.32, 2.3, 0.22, 0.28)
            k.sheet("shop light", [(a + 0.08, 0.3, 2.36), (b - 0.08, 0.3, 2.36), (b - 0.08, 0.3, 2.7), (a + 0.08, 0.3, 2.7)])
            for x, z in ((a + 0.14, 0.45), ((a + b) / 2 + 0.03, 0.45), (a + 0.14, 1.35), ((a + b) / 2 + 0.03, 1.35)):
                k.box("silhouette", x, x + (b - a) / 2 - 0.2, z, z + 0.75, 0.2, 0.22)
            for step in range(2):
                k.box("stone", a - 0.25, b + 0.25, 0.0, 0.16 * (2 - step), -0.75 + step * 0.32, 0.3)
            k.ball("lamp glass", b + 0.28, -0.16, 2.35, 0.085)
            o = k.lamp(b + 0.28, -0.3, 2.3, 26, (1, 0.66, 0.36), 0.12)
            o.rotation_euler = (math.radians(20), 0, 0)
        for a, b in fronts[n]:
            holes.append((a, b, 0.5, 2.85))
        k.wall(name, x0, x1, 0, roof, holes)
        k.box("stone", x0, x1, 3.62, 3.8, -0.16, 0.2), k.box("stone", x0, x1, roof - 0.15, roof + 0.1, -0.3, 0.4)
        k.box("iron", x1 - 0.14, x1 - 0.03, 0, roof, -0.13, -0.02)

    def front(a, b, paint, light, sign, tint):
        """A shop: a stall riser, panes between slim posts, a board with its name, and a lit room."""
        k.box(paint, a - 0.15, b + 0.15, 0, 0.5, -0.1, 0.1), k.box(paint, a - 0.15, b + 0.15, 2.85, 3.45, -0.16, 0.1)
        for x in (a - 0.15, b):
            k.box(paint, x, x + 0.15, 0, 3.45, -0.14, 0.1)
        for i in range(1, 4):
            x = a + (b - a) * i / 4
            k.box(paint, x - 0.025, x + 0.025, 0.5, 2.85, 0.0, 0.08)
        k.sheet("pane", [(a, 0.05, 0.5), (b, 0.05, 0.5), (b, 0.05, 2.85), (a, 0.05, 2.85)])
        k.sheet(light, [(a - 0.4, 2.2, 0.3), (b + 0.4, 2.2, 0.3), (b + 0.4, 2.2, 3.0), (a - 0.4, 2.2, 3.0)])
        for x in (a - 0.45, b + 0.4):
            k.box("shelf", x, x + 0.05, 0.3, 3.05, 0.1, 2.2)
        k.sheet("shelf", [(a - 0.4, 0.1, 0.5), (b + 0.4, 0.1, 0.5), (b + 0.4, 2.2, 0.5), (a - 0.4, 2.2, 0.5)])
        if sign:
            k.text("letters", sign, (a + b) / 2, 3.15, 0.36, -0.19)
        o = k.lamp((a + b) / 2, -0.35, 2.75, 60, tint, 1.2)
        o.rotation_euler = (math.radians(-28), 0, 0)

    # Books, flowers, a shutter that is down, and a chemist.
    front(-10.9, -6.3, "shop green", "shop light", "BOOKS", (1, 0.66, 0.36))
    for row, z in enumerate((0.95, 1.45, 1.95)):
        k.box("shelf", -10.8, -6.4, z - 0.03, z, 1.5, 1.8)
        x = -10.7
        while x < -6.5:
            w, h = r.uniform(0.03, 0.075), r.uniform(0.24, 0.4)
            if r.random() < 0.9:
                k.box(r.choice(paints), x, x + w, z, z + h, 1.52, 1.72)
            x += w + 0.004
    for i in range(12):
        x = -10.6 + i * 0.36
        k.box(r.choice(paints), x, x + 0.24, 0.5, 0.5 + r.uniform(0.28, 0.42), 0.3 + r.uniform(0, 0.2), 0.36 + 0.2)
    front(-2.7, 1.4, "shop red", "shop light", "FLOWERS", (1, 0.7, 0.4))
    stripe = [k.material("awning red", (0.5, 0.08, 0.06), stains=0.1), k.material("awning white", (0.75, 0.72, 0.64), stains=0.1)]
    for s in range(15):
        a = -2.85 + s * 0.295
        k.sheet(stripe[s % 2], [(a, -1.35, 2.42), (a + 0.295, -1.35, 2.42), (a + 0.295, -0.18, 2.88), (a, -0.18, 2.88)]), k.sheet(stripe[s % 2], [(a, -1.35, 2.2), (a + 0.295, -1.35, 2.2), (a + 0.295, -1.35, 2.42), (a, -1.35, 2.42)])
    for row, (y, z) in enumerate(((-0.35, 0.72), (-0.8, 0.38), (-1.2, 0.0))):
        k.box("shelf", -2.6, 1.3, z - 0.04, z, y - 0.16, y + 0.2)
        for i in range(8):
            x = -2.35 + i * 0.49 + r.uniform(-0.05, 0.05)
            k.box(r.choice(("clay", "slate", "shutter")), x - 0.1, x + 0.1, z, z + 0.24, y - 0.1, y + 0.1)
            bloom = r.choice(blooms)
            for _ in range(26):
                dx, dy, dz = r.gauss(0, 0.1), r.gauss(0, 0.07), r.uniform(0.32, 0.62)
                k.box("stem", x + dx * 0.5 - 0.004, x + dx * 0.5 + 0.004, z + 0.2, z + dz, y + dy - 0.004, y + dy + 0.004), k.ball(bloom, x + dx, y + dy, z + dz, r.uniform(0.022, 0.04))
    k.box("shop blue", 2.45, 5.75, 2.85, 3.45, -0.16, 0.1)
    k.box("iron", 2.55, 5.65, 0, 2.85, 0.05, 0.1)
    for i in range(27):
        k.box("shutter", 2.6, 5.6, 0.0 + i * 0.106, 0.0 + i * 0.106 + 0.085, -0.03 + 0.012 * (i % 2), 0.05)
    front(6.6, 10.8, "cream paint", "cool light", None, (0.8, 0.93, 1))
    for z in (0.9, 1.35, 1.8):
        k.box("cream paint", 6.7, 10.7, z - 0.03, z, 1.2, 1.5)
        for i in range(30):
            x = 6.8 + i * 0.13
            k.box(r.choice(paints + ["cream paint"]), x, x + 0.08, z, z + r.uniform(0.1, 0.22), 1.25, 1.35)
    for a, b, c, d in ((8.42, 8.59, 3.06, 3.23), (8.59, 8.76, 2.89, 3.4), (8.76, 8.93, 3.06, 3.23)):
        k.box("green cross", a, b, c, d, -0.24, -0.18)
    # The street itself, wet, and what stands on it.
    k.box("pavement", -14, 14, -0.12, 0.0, -2.3, 0.2), k.box("kerb", -14, 14, -0.16, 0.005, -2.45, -2.3), k.box("road", -14, 14, -0.3, -0.13, -9.4, -2.3)
    k.box("kerb", -14, 14, -0.16, 0.005, -9.5, -9.35), k.box("pavement", -14, 14, -0.12, 0.0, -14, -9.5)
    for x in (-4.0, 6.05):
        k.box("iron", x - 0.045, x + 0.045, 0, 3.7, -2.05, -1.96), k.box("iron", x - 0.1, x + 0.1, 0, 0.5, -2.1, -1.9), k.box("iron", x - 0.17, x + 0.17, 3.68, 3.74, -2.17, -1.83)
        k.ball("lamp glass", x, -2.0, 3.92, 0.17)
        o = k.lamp(x, -2.0, 3.66, 240, (1, 0.62, 0.3), 0.3)
        o.rotation_euler = (0, 0, 0)
    k.tree(-11.4, 0, 5.4, 1.5, y=-1.7), k.tree(10.9, 0, 5.0, 1.4, y=-1.7)
    for x in (2.1, 2.9):
        k.box("iron", x - 0.03, x + 0.03, 0, 0.8, -2.0, -1.94)
    k.finish()
    k.photograph(out, "shops", -11, 11, -3.5, 7.5, night_sky=(0.006, 0.008, 0.017), samples=96, eye=(10.5, 1.5))


if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for job in sys.argv[2:] or ("street", "cinema", "skyline", "shops"):
        {"street": street, "cinema": cinema, "skyline": skyline, "shops": shops}[job](folder)
