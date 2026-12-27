"""Works out where no light gets into a head: the inside of the mouth, the nostrils, the folds behind the lids.

    Blender --background --factory-startup --disable-autoexec --python cook_mouths.py -- CONTENT_DIR [ACTOR ...]

Every point of a face looks round with a handful of rays while the mouth is half open. The share that gets out is kept in
the two spare bits of its normal, 0 for open skin up to 3 for the back of the throat, and the shader takes that much of the
light of the room away. Without it the sky shines on people's teeth from inside. Run it after cook_actor.py; running it
twice does no harm.
"""
import json
import pathlib
import sys

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

VERTEX = np.dtype([("p", "<f4", 3), ("n", "<u4"), ("t", "<u4"), ("uv", "<f4", 2), ("j", "<u4"), ("w", "<u4")])
REACH = 0.09        # metres that a ray looks ahead: further than a mouth is deep, less than the way to the chest
RAYS = 48


def directions(count):
    """Rays spread like light that falls on a surface, more of them near its normal."""
    k = np.arange(count) + 0.5
    r, a = np.sqrt(k / count), k * 2.39996323
    return np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - k / count)], axis=1)


def cook(folder, actor):
    info = json.loads((folder / f"{actor}.json").read_text())
    raw = bytearray((folder / f"{actor}.bin").read_bytes())
    count, indices, moving = info["vertexCount"], info["indexCount"], info["morphCount"]
    vertices = np.frombuffer(raw, VERTEX, count).copy()
    order = np.frombuffer(raw, "<u4", indices, count * VERTEX.itemsize)
    shapes = np.frombuffer(raw, "<f2", offset=count * VERTEX.itemsize + indices * 4).reshape(-1, moving, 3)

    position = vertices["p"].astype(np.float64)
    for name, amount in (("aa", 0.55), ("JawDrop", 0.35)):
        position[:moving] += shapes[info["morphNames"].index(name)] * amount
    q = np.stack([vertices["n"] & 1023, vertices["n"] >> 10 & 1023, vertices["n"] >> 20 & 1023], axis=1)
    normal = q / 1023 * 2 - 1
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)

    head = [s for s in info["submeshes"] if s["model"] in ("skin", "eye")]
    faces = np.concatenate([order[s["indexStart"]:s["indexStart"] + s["indexCount"]] for s in head]).reshape(-1, 3)
    tree = BVHTree.FromPolygons([Vector(p) for p in position], faces.tolist(), all_triangles=True)
    face = next(s for s in info["submeshes"] if s["name"] == "face")
    chosen = np.unique(order[face["indexStart"]:face["indexStart"] + face["indexCount"]])

    rays, shut = directions(RAYS), np.zeros(count, np.uint32)
    for v in chosen:
        n = Vector(normal[v])
        across = n.orthogonal().normalized()
        along = n.cross(across)
        start = Vector(position[v]) + n * 0.0008
        free = sum(tree.ray_cast(start, across * r[0] + along * r[1] + n * r[2], REACH)[0] is None for r in rays) / RAYS
        light = min(max((free - 0.04) / 0.4, 0), 1)
        shut[v] = round(3 * (1 - light))
    vertices["n"] = vertices["n"] & 0x3FFFFFFF | shut << 30
    raw[:count * VERTEX.itemsize] = vertices.tobytes()
    (folder / f"{actor}.bin").write_bytes(raw)
    print(f"SHUT {actor}: {len(chosen)} points of the face, {[int((shut[chosen] == k).sum()) for k in range(4)]} from open to dark", flush=True)


arguments = sys.argv[sys.argv.index("--") + 1:]
actors = pathlib.Path(arguments[0]) / "actors"
for name in arguments[1:] or sorted(p.stem for p in actors.glob("*.json")):
    cook(actors, name)
