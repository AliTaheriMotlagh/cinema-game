"""People who stand behind a rope and look: whole figures in one piece, posed once, with few triangles and one small picture for all of them.

They are made from the same avatars as the actors (see manifest.json), in hats and in quiet colours, so that they belong to the thirties. Nobody
films them from near by. The game rocks each of them a little on their feet (see StageModel/Onlookers.swift).
"""
import math
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

import stagekit as kit

# The edge of the picture that they share, and of the fields that each body and each head have in it.
SHEET, BODY, HEAD = 1024, 204, 128
# The colours of hats, hands and whatever they hold.
PALETTE = {"felt": (0.16, 0.13, 0.11), "grey felt": (0.24, 0.24, 0.25), "straw": (0.52, 0.44, 0.30), "navy": (0.05, 0.06, 0.11), "wine": (0.20, 0.04, 0.05), "band": (0.03, 0.028, 0.028),
           "paper": (0.66, 0.62, 0.52), "chrome": (0.55, 0.56, 0.58), "black": (0.025, 0.025, 0.028), "cloth": (0.72, 0.70, 0.66), "bottle": (0.05, 0.12, 0.08), "camel": (0.38, 0.27, 0.17)}
# Who stands there: the model, how its clothes are dyed (a colour and how strongly), what is on their heads, and how they stand.
PEOPLE = [
    ("Business_Male_01", (0.16, 0.16, 0.19), 0.3, ("fedora", "felt"), "watch"), ("Female_Adult_11", (0.30, 0.16, 0.15), 0.4, ("cloche", "wine"), "clap"), ("Male_Adult_14", (0.25, 0.22, 0.18), 0.75, ("fedora", "grey felt"), "wave"),
    ("Business_Female_02", (0.20, 0.10, 0.10), 0.2, ("beret", "navy"), "watch"), ("Business_Male_02", (0.14, 0.13, 0.12), 0.2, ("fedora", "straw"), "hat"), ("Female_Adult_07", (0.14, 0.17, 0.24), 0.75, ("beret", "wine"), "wave"),
    ("Male_Adult_08", (0.20, 0.21, 0.24), 0.8, ("cap", "camel"), "watch"), ("Male_Adult_06", (0.27, 0.20, 0.14), 0.85, ("fedora", "felt"), "clap"), ("Female_Adult_11", (0.13, 0.22, 0.20), 0.8, ("beret", "bottle"), "lean"),
    ("Male_Adult_20", (0.17, 0.15, 0.14), 0.6, ("cap", "felt"), "lean"), ("Business_Male_03", (0.10, 0.10, 0.11), 0.1, ("fedora", "black"), "camera"), ("Business_Female_02", (0.24, 0.24, 0.30), 0.85, ("cloche", "grey felt"), "clap"),
    ("Business_Male_01", (0.26, 0.24, 0.20), 0.7, ("fedora", "grey felt"), "camera"), ("Business_Male_02", (0.30, 0.22, 0.14), 0.8, ("cap", "black"), "wave"),
]
# Where upper arm, forearm and hand point, for the right side: (away from the body, up, ahead). None leaves an arm hanging.
HANGS = ((0.16, -1, 0.02), (0.10, -1, 0.20), (0.05, -1, 0.15))
POSES = {
    "watch": (HANGS, HANGS), "wave": (((0.55, 0.62, 0.30), (0.10, 1, 0.18), (-0.25, 1, 0.1)), HANGS), "hat": (((0.45, 0.80, 0.25), (0.05, 1, 0.10), (0.2, 1, 0.1)), HANGS),
    "clap": (((0.22, -0.80, 0.45), (-0.45, 0.42, 0.75), (-0.5, 0.55, 0.55)), ((0.22, -0.82, 0.42), (-0.45, 0.36, 0.78), (-0.5, 0.5, 0.6))),
    "lean": (((0.20, -0.75, 0.62), (-0.25, -0.05, 1), (-0.6, -0.1, 0.7)), ((0.20, -0.75, 0.62), (-0.25, -0.12, 1), (-0.6, -0.1, 0.7))),
    "camera": (((0.35, -0.55, 0.62), (-0.42, 0.72, 0.52), (-0.3, 0.9, 0.2)), ((0.30, -0.60, 0.62), (-0.42, 0.66, 0.58), (-0.3, 0.9, 0.2))),
}


def field(k):
    """The corner of the picture that belongs to body number `k`, from the top left, and the one of its head."""
    return (k % 5 * BODY, k // 5 * BODY), (k % 8 * HEAD, 620 + k // 8 * HEAD)


def swatch(name):
    k = list(PALETTE).index(name)
    return (k * 40 + 20) / SHEET, 950 / SHEET


class Crowd:
    def __init__(self, lib):
        self.lib = lib
        self.picture = np.zeros((SHEET, SHEET, 4), np.float32)
        self.picture[:, :, 3] = 1
        self.figures = []
        for k, (name, dye, strength, hat, pose) in enumerate(PEOPLE):
            self.figures.append(self.figure(k, name, dye, strength, hat, pose))
        self.paint_palette()
        path = lib.temporary / "painted_crowd.png"
        out = bpy.data.images.new("crowd", SHEET, SHEET, alpha=True)
        out.colorspace_settings.name = "Non-Color"
        out.pixels.foreach_set(self.picture[::-1].ravel())
        out.filepath_raw, out.file_format = str(path), "PNG"
        out.save()
        self.material = {"name": "painted crowd", "model": "standard", "tint": [1, 1, 1], "roughness": 0.82, "metallic": 0, "base": lib.texture(path, "color", SHEET)}

    def paint_palette(self):
        for k, colour in enumerate(PALETTE.values()):
            self.picture[900:1000, k * 40:k * 40 + 40, :3] = np.asarray(colour) ** (1 / 2.2)

    def load(self, path, size):
        loaded = bpy.data.images.load(str(path))
        loaded.colorspace_settings.name = "Non-Color"
        w, h = loaded.size
        p = np.empty(w * h * 4, np.float32)
        loaded.pixels.foreach_get(p)
        bpy.data.images.remove(loaded)
        p = p.reshape(h, w, 4)[::-1, :, :3]
        for axis, long in enumerate((h, w)):
            cuts = np.linspace(0, long, size + 1).astype(int)
            p = np.add.reduceat(p, cuts[:-1], axis=axis) / np.diff(cuts).reshape((-1, 1, 1) if axis == 0 else (1, -1, 1))
        return p

    def figure(self, k, name, dye, strength, hat, pose):
        folder = self.lib.cache / "actors" / name
        before = set(bpy.data.objects)
        if bpy.app.version >= (4, 5, 0):
            bpy.ops.wm.fbx_import(filepath=str(folder / f"{name}_facial.fbx"))
        else:
            bpy.ops.import_scene.fbx(filepath=str(folder / f"{name}_facial.fbx"), use_anim=False)
        new = [o for o in bpy.data.objects if o not in before]
        armature, body = next(o for o in new if o.type == "ARMATURE"), next(o for o in new if o.type == "MESH")
        prefix = body.data.materials[0].name.rsplit("_", 1)[0]
        self.stand(armature, pose, random.Random(k * 31 + 5))
        places = {b: np.array(kit.AXES @ (armature.matrix_world @ armature.pose.bones[b].head)) for b in ("Bip01 Head", "Bip01 R Hand", "Bip01 L Hand", "Bip01 R Finger2", "Bip01 Neck")}
        turn = np.array((kit.AXES.to_3x3() @ (armature.matrix_world @ armature.pose.bones["Bip01 Head"].matrix).to_3x3()).normalized()) @ np.linalg.inv(np.array((kit.AXES.to_3x3() @ (armature.matrix_world @ armature.data.bones["Bip01 Head"].matrix_local).to_3x3()).normalized()))

        # The picture: the clothes in quiet colours, and the face as it is.
        (bx, by), (hx, hy) = field(k)
        cloth, face = self.load(folder / f"{prefix}_body_color.tga", BODY), self.load(folder / f"{prefix}_head_color.tga", HEAD)
        light = cloth.mean(axis=2)
        warm = np.clip((cloth[:, :, 0] - cloth[:, :, 2] * 1.25) / 0.10, 0, 1) * np.clip((light - 0.36) / 0.10, 0, 1)
        usual = max(0.12, np.median(light[light > 0.05]))
        dyed = np.asarray(dye) ** (1 / 2.2) * np.clip(light / usual, 0.35, 1.5)[..., None]
        cloth += (dyed - cloth) * (strength * (1 - warm))[..., None]
        self.picture[by:by + BODY, bx:bx + BODY, :3], self.picture[hy:hy + HEAD, hx:hx + HEAD, :3] = np.clip(cloth, 0, 1), face

        for key in (body.data.shape_keys.key_blocks if body.data.shape_keys else []):
            key.value = 0
        evaluated = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mesh = bpy.data.meshes.new_from_object(evaluated)
        names = [m.name.split(".")[0] for m in mesh.materials]  # a second copy comes with a number behind its name
        loose = [i for i, n in enumerate(names) if not n.endswith(("head", "body"))]
        other = bpy.data.objects.new("figure", mesh)
        bpy.context.collection.objects.link(other)
        other.matrix_world = body.matrix_world
        fewer = other.modifiers.new("fewer", "DECIMATE")
        fewer.ratio = min(1.0, 1150 / max(1, sum(len(p.vertices) - 2 for p in mesh.polygons)))
        bpy.context.view_layer.update()
        small = bpy.data.meshes.new_from_object(other.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        vertex, position, normal, tangent, _, uv, triangles, material = kit.mesh_corners(small)
        world_matrix = np.array(body.matrix_world)
        spin = world_matrix[:3, :3] / np.linalg.norm(world_matrix[:3, 0])
        world = kit.to_game(position @ world_matrix[:3, :3].T + world_matrix[:3, 3]).astype(float)
        normal, tangent = kit.normalize(kit.to_game(normal @ spin.T)), kit.normalize(kit.to_game(tangent @ spin.T))
        keep = ~np.isin(material, loose)
        triangles, material = triangles[keep], material[keep]
        uv = np.stack([np.clip(uv[:, 0] % 1.0, 0.004, 0.996), np.clip(1 - uv[:, 1] % 1.0, 0.004, 0.996)], 1)
        of_head = np.zeros(len(uv), bool)
        of_head[triangles[np.isin(material, [i for i, n in enumerate(names) if n.endswith("head")])].reshape(-1)] = True
        uv = np.where(of_head[:, None], (uv * HEAD + (hx, hy)) / SHEET, (uv * BODY + (bx, by)) / SHEET)
        parts = [(world[vertex], normal, tangent, uv, triangles)]
        parts += self.hat(places["Bip01 Head"], turn, *hat, world) if pose != "hat" else self.raised(places, *hat)
        if pose == "camera":
            parts += self.press_camera((places["Bip01 R Hand"] + places["Bip01 L Hand"]) / 2)
        for o in [*new, other]:
            bpy.data.objects.remove(o)
        out, count = [[] for _ in range(5)], 0
        for p, n, t, q, f in parts:
            out[0].append(p), out[1].append(n), out[2].append(t), out[3].append(q), out[4].append(np.asarray(f) + count)
            count += len(p)
        return tuple(np.concatenate(v) for v in out)

    @staticmethod
    def stand(armature, pose, r):
        """Lets the arms point where the pose says, and turns the head a little."""
        bones = armature.pose.bones
        to_arm = armature.matrix_world.to_3x3().inverted() @ kit.AXES.to_3x3().inverted()

        def turn(name, rotation):
            b = bones[name]
            at = b.matrix.translation.copy()
            b.matrix = Matrix.Translation(at) @ rotation.to_matrix().to_4x4() @ Matrix.Translation(-at) @ b.matrix
            bpy.context.view_layer.update()

        def point(name, child, way):
            here = bones[child].matrix.translation - bones[name].matrix.translation
            turn(name, here.rotation_difference((to_arm @ Vector(way)).normalized()))

        for side, way in zip("RL", POSES[pose]):
            out = -1 if side == "R" else 1
            for (a, c), (x, y, z) in zip((("UpperArm", "Forearm"), ("Forearm", "Hand"), ("Hand", "Finger2")), way):
                j = lambda: r.uniform(-0.09, 0.09)
                point(f"Bip01 {side} {a}", f"Bip01 {side} {c}", (out * x + j(), y + j(), z + j()))
        up, across = (to_arm @ Vector((0, 1, 0))).normalized(), (to_arm @ Vector((1, 0, 0))).normalized()
        from mathutils import Quaternion
        turn("Bip01 Spine1", Quaternion(across, r.uniform(0.0, 0.10) + (0.16 if pose == "lean" else 0)))
        turn("Bip01 Head", Quaternion(up, r.uniform(-0.45, 0.45)) @ Quaternion(across, r.uniform(-0.12, 0.05)))

    def spun(self, profile, colour, turn, middle, sides=14, squash=(1, 1)):
        p, n, t, _, f = kit.lathe(profile, sides)
        p = p * (squash[0], 1, squash[1])
        n = kit.normalize(n / (squash[0], 1, squash[1]))
        return (p @ np.asarray(turn).T + np.asarray(middle), n @ np.asarray(turn).T, t @ np.asarray(turn).T, np.tile(swatch(colour), (len(p), 1)), f)

    def hat(self, head, turn, kind, colour, world):
        """What people had on their heads when they went out in 1937. Never without it."""
        near = world[(np.hypot(world[:, 0] - head[0], world[:, 2] - head[2]) < 0.17) & (world[:, 1] < head[1] + 0.32)]
        top = near[:, 1].max() if len(near) else head[1] + 0.18
        middle = np.asarray(head) + np.asarray(turn) @ np.array((0, top - head[1] - 0.125, 0.012))
        if kind == "fedora":
            crown = [(0.168, 0.012), (0.160, 0.004), (0.112, 0.006), (0.110, 0.050), (0.104, 0.090), (0.082, 0.116), (0.040, 0.112), (0.001, 0.104)]
            band = [(0.1125, 0.008), (0.1120, 0.032)]
            return [self.spun(crown, colour, turn, middle, 18, (0.92, 1.12)), self.spun([(0.001, 0.002), (0.112, 0.002), (0.160, 0.001), (0.168, 0.010)][::-1], colour, turn, middle, 18, (0.92, 1.12)), self.spun(band, "band", turn, middle, 18, (0.92, 1.12))]
        if kind == "cap":
            crown = [(0.108, -0.005), (0.120, 0.020), (0.132, 0.050), (0.118, 0.078), (0.060, 0.090), (0.001, 0.092)]
            peak = [(0.001, 0.0), (0.112, 0.0), (0.118, -0.004), (0.112, -0.008)]
            ahead = np.asarray(middle) + np.asarray(turn) @ np.array((0, 0.004, 0.052))
            return [self.spun(crown, colour, turn, middle, 16, (0.92, 1.08)), self.spun(peak, colour, turn, ahead, 16, (0.80, 1.05))]
        if kind == "beret":
            lean = np.asarray(turn) @ np.array(Matrix.Rotation(0.30, 3, "Z"))
            return [self.spun([(0.105, 0.0), (0.145, 0.030), (0.142, 0.052), (0.090, 0.076), (0.001, 0.080)], colour, lean, np.asarray(middle) + (0, 0.010, -0.012), 18)]
        bell = [(0.140, -0.050), (0.122, -0.028), (0.112, 0.010), (0.108, 0.060), (0.086, 0.098), (0.040, 0.112), (0.001, 0.114)]
        return [self.spun(bell, colour, turn, np.asarray(middle) + (0, 0.008, -0.004), 18, (0.95, 1.08)), self.spun([(0.1145, 0.004), (0.1120, 0.034)], "band", turn, np.asarray(middle) + (0, 0.008, -0.004), 18, (0.95, 1.08))]

    def raised(self, places, kind, colour):
        """He waves with his hat."""
        hand = np.asarray(places["Bip01 R Finger2"])
        lean = np.array(Matrix.Rotation(1.15, 3, "X") @ Matrix.Rotation(0.4, 3, "Z"))
        return self.hat(hand + np.array((0, 0.10, 0)), lean, kind, colour, np.zeros((0, 3)))

    def press_camera(self, middle):
        """A camera for the newspapers, with its flash beside it."""
        out = []
        for centre, size, colour in (((0, 0.03, 0.05), (0.15, 0.14, 0.07), "black"), ((0, 0.03, 0.10), (0.07, 0.07, 0.06), "black"), ((0, 0.03, 0.135), (0.045, 0.045, 0.012), "chrome"), ((0.105, 0.02, 0.05), (0.026, 0.20, 0.026), "chrome")):
            c, half = np.asarray(centre) + middle, np.asarray(size) / 2
            p, n, t, f = [], [], [], []
            for axis in range(3):
                for s in (-1, 1):
                    a, b = (axis + 1) % 3, (axis + 2) % 3
                    u, v, w = np.eye(3)[a], np.eye(3)[b], np.eye(3)[axis] * s
                    k = len(p)
                    p += [c + half * (w + x * u + y * v) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                    n += [w] * 4
                    t += [u] * 4
                    f += [[k, k + 1, k + 2], [k, k + 2, k + 3]] if s > 0 else [[k, k + 2, k + 1], [k, k + 3, k + 2]]
            out.append((np.array(p), np.array(n), np.array(t), np.tile(swatch(colour), (len(p), 1)), np.array(f)))
        bowl = np.array(Matrix.Rotation(math.pi / 2, 3, "X"))
        out.append(self.spun([(0.012, 0.0), (0.045, 0.012), (0.066, 0.040), (0.062, 0.041), (0.040, 0.016), (0.001, 0.012)], "chrome", bowl, np.asarray(middle) + (0.105, 0.15, 0.03), 16))
        return out

    def stand_at(self, b, spots, item="crowd"):
        """`spots`: (which figure, x, z, the way they look in degrees, how tall, how high they stand)."""
        index = b.material(self.material)
        for who, x, z, yaw, scale, y in spots:
            p, n, t, uv, f = self.figures[who % len(self.figures)]
            mesh, corners = b.add_mesh(("crowd", who % len(self.figures)), index, p.astype(np.float32), n.astype(np.float32), kit.normalize(t).astype(np.float32), np.ones(len(p)), uv.astype(np.float32), f)
            a = math.radians(yaw)
            m = np.eye(4)
            m[:3, :3] = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]) * scale
            m[:3, 3] = x, y, z
            b.add_instance(mesh, corners, m, f"waving {item}" if PEOPLE[who % len(PEOPLE)][4] in ("wave", "hat") else item, True, index, False)
