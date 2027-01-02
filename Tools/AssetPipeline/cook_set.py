"""Build a film set and its bounce-light data. Run inside Blender:

    blender --background --factory-startup --disable-autoexec --python cook_set.py -- CACHE_DIR OUT_DIR SET...

Layouts live in set_layouts.py and places.py. Positions are game coordinates: metres, Y up.
"""
import json
import math
import pathlib
import struct
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import film_places  # noqa: E402
import streets  # noqa: E402
import tower  # noqa: E402
import premiere  # noqa: E402
import places  # noqa: E402
import set_layouts  # noqa: E402
import stagekit as kit  # noqa: E402

SKY, BLACK = 0xFFFFFFFF, 0xFFFFFFFE


def pixels_of(path):
    loaded = bpy.data.images.load(str(path))
    loaded.colorspace_settings.name = "Non-Color"
    w, h = loaded.size
    data = np.empty(w * h * 4, np.float32)
    loaded.pixels.foreach_get(data)
    bpy.data.images.remove(loaded)
    return data.reshape(h, w, 4)


def save_png(data, path):
    h, w, _ = data.shape
    out = bpy.data.images.new("out", w, h, alpha=True)
    out.colorspace_settings.name = "Non-Color"
    out.pixels.foreach_set(np.ascontiguousarray(data, np.float32).ravel())
    out.filepath_raw, out.file_format = str(path), "PNG"
    out.save()
    bpy.data.images.remove(out)


def linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def mean_of_cooked(path):
    """The mean colour of a texture that is cooked already. Its smallest level is one block of a single colour, and that
    stands in the block as four numbers. So a new place can use what the game has without the picture it was made from."""
    data = path.read_bytes()
    at, level = 64 + struct.unpack("<I", data[60:64])[0], b""
    while at < len(data):
        size = struct.unpack("<I", data[at:at + 4])[0]
        level, at = data[at + 4:at + 4 + size], at + 4 + (size + 3) // 4 * 4
    if int.from_bytes(level[:2], "little") & 0x1FF != 0x1FC:
        raise RuntimeError(f"{path.name}: its smallest level is not one colour")
    return linear(np.array(struct.unpack("<3H", level[8:14])) / 65535)


class Library:
    """Textures and prop meshes, shared by all sets cooked in one run."""

    def __init__(self, cache, out):
        self.cache, self.out = cache, out
        self.temporary = pathlib.Path(bpy.app.tempdir)
        self.jobs, self.means, self.props = {}, {}, {}

    def texture(self, source, kind, size):
        source = pathlib.Path(source)
        name = source.stem.replace("_1k", "").replace("_gl", "")
        cooked = self.out / "textures" / f"{name}.ktx"
        if not source.exists() and cooked.exists():
            if kind == "color" and name not in self.means:
                self.means[name] = mean_of_cooked(cooked)
            return name
        if name not in self.jobs:
            path = source
            if kind == "data" and "_arm" not in source.stem:
                # A bare roughness map: give it full occlusion and no metal.
                p = pixels_of(source)
                p[:, :, 1], p[:, :, 0], p[:, :, 2], p[:, :, 3] = p[:, :, 0].copy(), 1, 0, 1
                path = self.temporary / f"{name}.png"
                save_png(p, path)
            quality = {"color": "ASTC6x6", "normal": "ASTC6x6", "data": "ASTC8x8"}[kind]
            self.jobs[name] = ((path, self.out / "textures" / f"{name}.ktx", kind), {"quality": quality, "size": size})
        if kind == "color" and name not in self.means:
            self.means[name] = linear(pixels_of(source)[::8, ::8, :3]).reshape(-1, 3).mean(axis=0)
        return name

    def surface(self, name, **extra):
        """A tiling wall, floor or cloth material."""
        base = self.cache / "textures" / name
        return {"name": name, "model": "standard", "base": self.texture(f"{base}_diff.jpg", "color", 1024),
                "normal": self.texture(f"{base}_nor.jpg", "normal", 1024), "surface": self.texture(f"{base}_arm.jpg", "data", 1024),
                "tint": [1, 1, 1], "roughness": 1, "metallic": 1, **extra}

    def prop(self, name, budget, piece=None):
        """Mesh parts of a prop: (material, positions, normals, tangents, signs, uvs, triangles). `piece` takes one thing out
        of a model that is a collection of them, and stands it where the collection had its middle. It is the whole name of the
        thing, with or without the name of the model before it, or several names of parts that belong together."""
        wanted = None if piece is None else {n for p in ([piece] if isinstance(piece, str) else piece) for n in (p, f"{name}_{p}")}
        key = (name, budget, piece)
        if key in self.props:
            return self.props[key]
        folder = self.cache / "props" / name
        info = json.loads((folder / f"{name}.gltf").read_text())
        images = [i["uri"] for i in info["images"]]
        materials = {m["name"]: m for m in info["materials"]}
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        bpy.ops.import_scene.gltf(filepath=str(folder / f"{name}.gltf"))
        meshes = [o for o in bpy.data.objects if o.type == "MESH" and (wanted is None or o.name in wanted)]
        total = sum(len(o.data.polygons) for o in meshes)
        parts = []
        for o in meshes:
            if total > budget:
                modifier = o.modifiers.new("d", "DECIMATE")
                modifier.ratio = max(budget / total, 0.02)
            mesh = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
            vertex, position, normal, tangent, sign, uv, triangles, material = kit.mesh_corners(mesh)
            m = np.array(o.matrix_world, np.float32)
            turn = np.linalg.inv(m[:3, :3]).T
            world = kit.to_game(position @ m[:3, :3].T + m[:3, 3])
            n = kit.normalize(kit.to_game(normal @ turn.T))
            t = kit.normalize(kit.to_game(tangent @ m[:3, :3].T))
            uv = np.stack([uv[:, 0], 1 - uv[:, 1]], axis=1)
            for slot, holder in enumerate(o.data.materials):
                chosen = triangles[material == slot]
                source = materials.get(holder.name.split(".")[0]) if holder else None
                if source is None or not len(chosen):
                    continue
                parts.append((self.gltf_material(folder, images, info, source, name), world, vertex, n, t, -sign, uv, chosen))
            o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh_clear()
        parts = [p for p in parts if p[0] is not None]
        if piece and parts:
            low, high = np.min([p[1].min(axis=0) for p in parts], axis=0), np.max([p[1].max(axis=0) for p in parts], axis=0)
            foot = np.array([(low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2], np.float32)
            parts = [(p[0], p[1] - foot, *p[2:]) for p in parts]
        self.props[key] = parts
        return parts

    def gltf_material(self, folder, images, info, m, prop):
        name, pbr = m["name"], m.get("pbrMetallicRoughness", {})
        lower = name.lower()

        def path(slot):
            return folder / images[info["textures"][slot["index"]]["source"]] if slot else None

        if "wine_" in lower or "wine" in prop and "glass" in lower:
            tints = {"orange": [0.35, 0.12, 0.02], "yellow": [0.4, 0.3, 0.06], "green": [0.05, 0.2, 0.06], "red": [0.25, 0.02, 0.02]}
            tint = next((v for k, v in tints.items() if k in lower), [0.5, 0.5, 0.48])
            return {"name": name, "model": "standard", "tint": [v * 0.35 for v in tint], "roughness": 0.08, "metallic": 0}
        if "glass" in lower and m.get("alphaMode") == "BLEND" or lower.endswith("_film") or "unit_02" in lower or "rusted_02" in lower:
            return None
        size = 1024 if prop in set_layouts.LARGE else 512
        out = {"name": name, "model": "mirror" if "mirror" in name else "standard", "tint": [1, 1, 1], "roughness": 1, "metallic": 1}
        base = path(pbr.get("baseColorTexture"))
        if base:
            out["base"] = self.texture(base, "color", size)
        else:
            out["tint"] = pbr.get("baseColorFactor", [0.5, 0.5, 0.5])[:3]
        rough = path(pbr.get("metallicRoughnessTexture"))
        if rough:
            out["surface"] = self.texture(rough, "data", 512)
            if "_arm" not in rough.stem:
                out["metallic"] = 0
        if any(k in prop for k in ("cliff", "boulder", "mountain", "bush", "tree", "plant")):
            out["doubleSided"] = True  # thinning can leave pin-holes
        relief = path(m.get("normalTexture"))
        if relief:
            out["normal"] = self.texture(relief, "normal", size)
        if prop not in set_layouts.HARD and any(k in prop.lower() for k in ("chair_01", "sofa", "pillow", "lounge", "covered_car")):
            out["model"] = "fabric"
            out["metallic"] = 0
        return out


class Builder:
    def __init__(self, library, layout):
        self.library, self.layout = library, layout
        self.materials, self.material_index = [], {}
        self.vertices, self.indices, self.meshes, self.instances = [], [], [], []
        self.vertex_count = self.index_count = 0
        self.mesh_index = {}
        self.world_triangles, self.world_uv, self.world_material = [], [], []

    def material(self, m):
        key = json.dumps(m, sort_keys=True)
        if key not in self.material_index:
            self.material_index[key] = len(self.materials)
            self.materials.append(m)
        return self.material_index[key]

    def add_mesh(self, key, material, position, normal, tangent, sign, uv, triangles):
        if key in self.mesh_index:
            return self.mesh_index[key]
        corners = triangles.reshape(-1)
        first, remap = kit.unique_rows([position[corners], normal[corners], uv[corners], sign[corners]])
        kept = corners[first]
        packed = np.zeros(len(kept), dtype=[("p", "<f4", 3), ("n", "<u4"), ("t", "<u4"), ("uv", "<f4", 2)])
        packed["p"], packed["uv"] = position[kept], uv[kept]
        packed["n"], packed["t"] = kit.pack_direction(normal[kept]), kit.pack_direction(tangent[kept], sign[kept])
        low, high = position[kept].min(axis=0), position[kept].max(axis=0)
        self.meshes.append({"material": material, "vertexStart": self.vertex_count, "indexStart": self.index_count,
                            "indexCount": len(remap), "low": rounded(low), "high": rounded(high)})
        self.vertices.append(packed)
        self.indices.append(remap.astype("<u4"))
        self.vertex_count += len(kept)
        self.index_count += len(remap)
        self.mesh_index[key] = (len(self.meshes) - 1, position[corners].reshape(-1, 3, 3))
        return self.mesh_index[key]

    def add_instance(self, mesh, triangles, matrix, item, casts, material, baked):
        entry = {"mesh": mesh, "transform": [round(float(v), 5) for v in matrix.T.reshape(-1)], "item": item}
        if not casts:
            entry["castsShadow"] = False
        self.instances.append(entry)
        if baked:
            world = triangles @ matrix[:3, :3].T + matrix[:3, 3]
            self.world_triangles.append(world.astype(np.float32))
            self.world_material.append(np.full(len(world), material))

    def place(self, prop, x, z, y=0.0, yaw=0.0, scale=1.0, item=None, budget=9000, casts=True, tilt=0.0, only=None, skirt=0.0, piece=None, **changes):
        matrix = transform(x, y, z, yaw, tilt, scale)
        for i, (m, world, vertex, n, t, sign, uv, triangles) in enumerate(self.library.prop(prop, budget, piece)):
            if only and only not in m["name"]:
                continue
            m = {**m, **changes}
            index = self.material(m)
            position = world[vertex]
            if skirt:
                corners, source, strips = kit.skirts(position, triangles, skirt)
                position, triangles = np.concatenate([position, corners]), np.concatenate([triangles, strips])
                n, t, sign, uv = (np.concatenate([v, v[source]]) for v in (n, t, sign, uv))
            mesh, shape = self.add_mesh((prop, i, budget, piece, index), index, position, n, t, sign, uv, triangles)
            self.add_instance(mesh, shape, matrix, item or prop, casts, index, prop not in set_layouts.FOLIAGE)

    def borrow(self, place, piece, x, z, y=0.0, yaw=0.0, scale=1.0, item=None, only=None, lamps=None, casts=True, **changes):
        """A thing out of a place that is cooked already, for whoever does not have the model any more. It comes to stand with the
        middle of its foot at the point. `only` picks some of the pieces that have this name there, by their number, and `lamps`
        is the practical of this place to which its flames belong."""
        folder = self.library.out / "sets"
        there, blob = json.loads((folder / f"{place}.json").read_text()), (folder / f"{place}.bin").read_bytes()
        kind = np.dtype([("p", "<f4", 3), ("n", "<u4"), ("t", "<u4"), ("uv", "<f4", 2)])
        vertices = np.frombuffer(blob, kind, there["vertexCount"])
        indices = np.frombuffer(blob, "<u4", there["indexCount"], there["vertexCount"] * kind.itemsize)
        found = [i for i in there["instances"] if i["item"] == piece]
        parts = []
        for entry in [found[i] for i in only] if only else found:
            m, old = there["meshes"][entry["mesh"]], np.array(entry["transform"], float).reshape(4, 4).T
            triangles = indices[m["indexStart"]:m["indexStart"] + m["indexCount"]].astype(np.int64).reshape(-1, 3)
            used, triangles = np.unique(triangles, return_inverse=True)
            v = vertices[used + m["vertexStart"]]
            n, t = (np.stack([(v[key] >> shift & 1023) / 1023 * 2 - 1 for shift in (0, 10, 20)], 1) for key in ("n", "t"))
            turn = old[:3, :3] / np.linalg.norm(old[:3, 0])
            parts.append((entry, there["materials"][m["material"]], v["p"] @ old[:3, :3].T + old[:3, 3], n @ turn.T, t @ turn.T, np.where(v["t"] >> 30 > 1, 1.0, -1.0), v["uv"], triangles.reshape(-1, 3)))
        low, high = (f(np.stack([f(part[2], axis=0) for part in parts]), axis=0) for f in (np.min, np.max))
        foot = np.array([(low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2])
        matrix = transform(x, y, z, yaw, 0, scale)
        for entry, m, position, n, t, sign, uv, triangles in parts:
            m = {**m, **changes}
            if m.pop("practical", None) and lamps:
                m["practical"] = lamps
            index = self.material(m)
            mesh, shape = self.add_mesh((place, piece, len(self.meshes)), index, (position - foot).astype(np.float32), kit.normalize(n), kit.normalize(t), sign, uv, triangles)
            self.add_instance(mesh, shape, matrix, item or piece, casts and entry.get("castsShadow", True), index, m["model"] != "emissive")

    def quads(self, material, quads, item="set", tile=1.0, casts=True, smooth=None, baked=True):
        """Flat four-sided faces given counter-clockwise from the front. Textures repeat every `tile` metres."""
        q = np.asarray(quads, np.float32).reshape(-1, 4, 3)
        along = q[:, 1] - q[:, 0]
        normal = kit.normalize(np.cross(along, q[:, 3] - q[:, 0]))
        axis = kit.normalize(along)
        up = np.cross(normal, axis)
        position = q.reshape(-1, 3)
        n, t, b = (np.repeat(v, 4, axis=0) for v in (normal, axis, up))
        if tile:
            uv = np.stack([np.sum(position * t, axis=1), -np.sum(position * b, axis=1)], axis=1) / tile
        else:
            uv = np.tile(np.array([[0, 1], [1, 1], [1, 0], [0, 0]], np.float32), (len(q), 1))
        k = np.arange(len(q))[:, None] * 4
        triangles = np.concatenate([k + [0, 1, 2], k + [0, 2, 3]])
        if smooth is not None:
            n = smooth(position)
        index = self.material(material)
        mesh, shape = self.add_mesh((item, len(self.meshes)), index, position, n, t, np.ones(len(position)), uv, triangles)
        self.add_instance(mesh, shape, np.eye(4), item, casts, index, baked)

    def boxes(self, material, boxes, **options):
        """Boxes given as (centre, size) or (centre, size, yaw, tilt)."""
        quads = []
        for box in boxes:
            centre, size = np.array(box[0], float), np.array(box[1], float) / 2
            yaw, tilt = (list(box[2:]) + [0, 0])[:2]
            m = transform(*centre, yaw, tilt, 1)

            def p(x, y, z):
                return (m[:3, :3] @ (np.array([x, y, z]) * size)) + m[:3, 3]

            quads += [[p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1)], [p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1)],
                      [p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1)], [p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1)],
                      [p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1)], [p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1)]]
        self.quads(material, quads, **options)

    def turned(self, material, centre, profile, sides=48, item="set", casts=True, baked=True):
        """A shape spun round a vertical axis from (radius, height) pairs, bottom first."""
        position, normal, tangent, uv, triangles = kit.lathe(profile, sides)
        index = self.material(material)
        mesh, shape = self.add_mesh((item, len(self.meshes)), index, position + np.asarray(centre, np.float32), normal, tangent, np.full(len(position), 1.0), uv, triangles)
        self.add_instance(mesh, shape, np.eye(4), item, casts, index, baked)

    def ground(self, material, size, step, height, tile, item="ground"):
        """Uneven ground from a height function."""
        n = int(size * 2 / step)
        xs = np.linspace(-size, size, n + 1)
        x, z = np.meshgrid(xs, xs)
        y = height(x, z)
        p = np.stack([x, y, z], axis=2).astype(np.float32)
        dx, dz = np.gradient(y, xs[1] - xs[0], axis=1), np.gradient(y, xs[1] - xs[0], axis=0)
        normal = kit.normalize(np.stack([-dx, np.ones_like(y), -dz], axis=2).reshape(-1, 3))
        position = p.reshape(-1, 3)
        uv = position[:, [0, 2]] / tile
        tangent = kit.normalize(np.stack([np.ones(len(normal)), dx.ravel(), np.zeros(len(normal))], axis=1))
        i = (np.arange(n)[:, None] * (n + 1) + np.arange(n)).ravel()
        triangles = np.concatenate([np.stack([i, i + n + 1, i + n + 2], 1), np.stack([i, i + n + 2, i + 1], 1)])
        index = self.material(material)
        mesh, shape = self.add_mesh((item, len(self.meshes)), index, position, normal, tangent, np.full(len(position), -1.0), uv, triangles)
        self.add_instance(mesh, shape, np.eye(4), item, True, index, True)

    # Bounce light -------------------------------------------------------------------------------------------------

    def bake(self):
        spec = self.layout.probes
        triangles = np.concatenate(self.world_triangles)
        owner = np.concatenate(self.world_material)
        tree = BVHTree.FromPolygons([Vector(p) for p in triangles.reshape(-1, 3).tolist()],
                                    [(i * 3, i * 3 + 1, i * 3 + 2) for i in range(len(triangles))], all_triangles=True)
        albedo = np.array([self.albedo(m) for m in self.materials])
        glow = np.array([float(np.dot(m.get("emissive", [0, 0, 0]), [0.2126, 0.7152, 0.0722])) if "practical" not in m else 0 for m in self.materials])

        origin, spacing = np.array(spec["low"], float), spec["spacing"]
        count = np.maximum(np.ceil((np.array(spec["high"]) - origin) / spacing).astype(int) + 1, 2)
        rays = spec["rays"]
        i = np.arange(rays)
        y = 1 - (2 * i + 1) / rays
        r = np.sqrt(1 - y * y)
        directions = np.stack([r * np.cos(i * 2.39996323), y, r * np.sin(i * 2.39996323)], axis=1)
        vectors = [Vector(d) for d in directions.tolist()]
        grid = [(ix, iy, iz) for iz in range(count[2]) for iy in range(count[1]) for ix in range(count[0])]

        hits = np.full((len(grid), rays), SKY if self.layout.is_exterior else BLACK, np.uint32)
        clusters, sums, buried = {}, [], np.zeros(len(grid), bool)
        cell = spec["patch"]
        for p, (ix, iy, iz) in enumerate(grid):
            start = Vector((origin + np.array([ix, iy, iz]) * spacing).tolist())
            behind = 0
            for k, d in enumerate(vectors):
                place, normal, face, _ = tree.ray_cast(start, d, 200)
                if place is None:
                    continue
                if normal.dot(d) > 0:
                    behind += 1
                    hits[p, k] = BLACK
                    continue
                axis = max(range(3), key=lambda a: abs(normal[a]))
                key = (math.floor(place[0] / cell), math.floor(place[1] / cell), math.floor(place[2] / cell), axis, normal[axis] > 0, int(owner[face]))
                index = clusters.get(key)
                if index is None:
                    index = clusters[key] = len(sums)
                    sums.append([np.zeros(3), np.zeros(3), 0, int(owner[face])])
                entry = sums[index]
                entry[0] += place
                entry[1] += normal
                entry[2] += 1
                hits[p, k] = index
            buried[p] = behind > rays * 0.3
        # Probes stuck inside furniture or walls borrow from the nearest one that can see.
        places = np.array(grid) * spacing
        good = np.flatnonzero(~buried)
        for p in np.flatnonzero(buried):
            hits[p] = hits[good[np.argmin(np.sum((places[good] - places[p]) ** 2, axis=1))]]

        surfels = np.zeros((len(sums), 12), "<f4")
        for k, (place, normal, n, material) in enumerate(sums):
            surfels[k, 0:3], surfels[k, 3] = place / n, cell * cell
            surfels[k, 4:7], surfels[k, 7] = normal / max(np.linalg.norm(normal), 1e-6), glow[material]
            surfels[k, 8:11] = albedo[material]
        print(f"  bounce light: {len(grid)} probes ({buried.sum()} buried), {len(sums)} patches, {len(triangles)} triangles")
        return {"origin": rounded(origin), "spacing": spacing, "count": [int(c) for c in count], "rays": rays}, surfels, hits

    def albedo(self, m):
        if m.get("metallic", 0) == 1 and "surface" not in m:
            return np.array(m["tint"]) * 0.4
        mean = self.library.means.get(m.get("base"), np.ones(3))
        return np.clip(mean * np.array(m["tint"]), 0.01, 0.85)

    def write(self, out, name):
        probes, surfels, hits = self.bake()
        vertices, indices = np.concatenate(self.vertices).tobytes(), np.concatenate(self.indices).tobytes()
        padding = (-len(vertices) - len(indices)) % 16
        surfel_offset = len(vertices) + len(indices) + padding
        blob = vertices + indices + b"\0" * padding + surfels.tobytes() + hits.astype("<u4").tobytes()
        probes |= {"surfelCount": len(surfels), "surfelOffset": surfel_offset, "hitOffset": surfel_offset + surfels.nbytes}
        folder = out / "sets"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{name}.bin").write_bytes(blob)
        layout = self.layout
        # Which way the set looks, and on which day of the year, where the sun has to stand somewhere.
        sky = {key: getattr(layout, key) for key in ("facing", "sun", "treads") if hasattr(layout, key)}
        kit.write_json(folder / f"{name}.json", {
            "id": name, "name": layout.name, "note": layout.note, "isExterior": layout.is_exterior, "low": layout.low, "high": layout.high,
            "reflectionCentre": layout.centre, "materials": self.materials, "meshes": self.meshes, "instances": self.instances,
            "marks": layout.marks, "practicals": layout.practicals, "probes": probes, "mirror": layout.mirror, "vertexCount": self.vertex_count, "indexCount": self.index_count, **sky,
        })
        triangles = sum(self.meshes[i["mesh"]]["indexCount"] // 3 for i in self.instances)
        print(f"COOKED {name}: {len(self.instances)} pieces, {triangles} triangles, {len(self.materials)} materials, {len(blob) // 1024} KB")


def rounded(v):
    return [round(float(x), 4) for x in v]


def transform(x, y, z, yaw, tilt, scale):
    a, b = math.radians(yaw), math.radians(tilt)
    turn = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
    lean = np.array([[1, 0, 0], [0, math.cos(b), -math.sin(b)], [0, math.sin(b), math.cos(b)]])
    m = np.eye(4)
    m[:3, :3] = turn @ lean * scale
    m[:3, 3] = x, y, z
    return m


def main():
    cache, out, *names = sys.argv[sys.argv.index("--") + 1:]
    cache, out = pathlib.Path(cache), pathlib.Path(out)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    library = Library(cache, out)
    for name in names:
        layout = {**set_layouts.ALL, **places.ALL, **film_places.ALL, **streets.ALL, **tower.ALL, **premiere.ALL}[name]
        builder = Builder(library, layout)
        layout.build(builder, library)
        builder.write(out, name)
    kit.compress_all([job for job in library.jobs.values() if not job[0][1].exists()])
    print(f"COOKED {len(library.jobs)} textures")


main()
