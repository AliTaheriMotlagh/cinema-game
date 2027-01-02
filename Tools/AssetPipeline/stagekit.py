"""Helpers shared by the Blender scripts: axes, vertex packing and texture compression.

The game is Y-up and works in metres. Blender is Z-up, so (x, y, z) becomes (x, z, -y).
"""
import json
import pathlib
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from mathutils import Matrix

AXES = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
AXES3 = np.array(((1, 0, 0), (0, 0, 1), (0, -1, 0)), dtype=np.float32)


def to_game(points):
    return np.asarray(points, dtype=np.float32) @ AXES3.T


def pack_direction(vectors, sign=None):
    """Unit vectors to 10:10:10:2 unsigned integers, matching packDirection in Common.h."""
    v = np.clip(np.asarray(vectors, dtype=np.float64) * 0.5 + 0.5, 0, 1)
    q = np.rint(v * 1023).astype(np.uint32)
    packed = q[:, 0] | (q[:, 1] << 10) | (q[:, 2] << 20)
    if sign is not None:
        packed |= np.where(np.asarray(sign) < 0, 0, 3).astype(np.uint32) << 30
    return packed


def normalize(v):
    length = np.linalg.norm(v, axis=1, keepdims=True)
    return v / np.maximum(length, 1e-9)


def mesh_corners(mesh):
    """Per-corner arrays of a triangulated copy of a mesh: vertex index, normal, tangent, sign, uv, material."""
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="uv")
    mesh.calc_loop_triangles()
    count = len(mesh.loops)
    vertex = np.empty(count, np.int32)
    mesh.loops.foreach_get("vertex_index", vertex)
    normal = np.empty(count * 3, np.float32)
    if hasattr(mesh, "calc_normals_split"):  # Blender 4.0
        mesh.calc_normals_split()
        mesh.loops.foreach_get("normal", normal)
    else:
        mesh.corner_normals.foreach_get("vector", normal)
    uv = np.empty(count * 2, np.float32)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    normal, uv = normal.reshape(-1, 3), uv.reshape(-1, 2)

    triangles = np.empty(len(mesh.loop_triangles) * 3, np.int32)
    mesh.loop_triangles.foreach_get("loops", triangles)
    material = np.empty(len(mesh.loop_triangles), np.int32)
    mesh.loop_triangles.foreach_get("material_index", material)
    position = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", position)
    position = position.reshape(-1, 3)
    tangent, sign = tangents(position[vertex], normal, uv, triangles.reshape(-1, 3))
    return vertex, position, normal, tangent, sign, uv, triangles.reshape(-1, 3), material


def tangents(position, normal, uv, triangles):
    """Tangents averaged over triangles, for tangent-space normal maps."""
    a, b, c = triangles[:, 0], triangles[:, 1], triangles[:, 2]
    e1, e2 = position[b] - position[a], position[c] - position[a]
    d1, d2 = uv[b] - uv[a], uv[c] - uv[a]
    determinant = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(determinant) > 1e-12, 1.0 / np.where(determinant == 0, 1, determinant), 0)[:, None]
    along = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * r
    across = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * r
    tangent, bitangent = np.zeros_like(position), np.zeros_like(position)
    for corner in (a, b, c):
        np.add.at(tangent, corner, along)
        np.add.at(bitangent, corner, across)
    tangent = tangent - normal * np.sum(tangent * normal, axis=1, keepdims=True)
    missing = np.linalg.norm(tangent, axis=1) < 1e-8
    if missing.any():
        helper = np.where(np.abs(normal[missing, 2:3]) < 0.9, [[0, 0, 1]], [[1, 0, 0]])
        tangent[missing] = np.cross(helper, normal[missing])
    tangent = normalize(tangent)
    sign = np.where(np.sum(np.cross(normal, tangent) * bitangent, axis=1) < 0, -1.0, 1.0)
    return tangent, sign


def unique_rows(columns):
    """Collapse identical corners. Returns (first corner of each unique vertex, corner -> vertex)."""
    table = np.concatenate([np.ascontiguousarray(c).reshape(len(c), -1).astype(np.float32) for c in columns], axis=1)
    table = np.round(table, 5) + 0.0
    view = np.ascontiguousarray(table).view(np.dtype((np.void, table.dtype.itemsize * table.shape[1]))).ravel()
    _, first, inverse = np.unique(view, return_index=True, return_inverse=True)
    return first, inverse.ravel()


def compress_texture(source, target, kind, quality="ASTC6x6", size=None):
    """One image to a mip-mapped ASTC texture. kind is 'color', 'data' or 'normal'."""
    if target.exists() and target.stat().st_mtime > source.stat().st_mtime:
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    if shutil.which("xcrun") is None:
        # Only a Mac has the converter. The phase `textures` of the workshop takes what waits here.
        waiting = target.parents[2] / "Tools/AssetPipeline/waiting"
        waiting.mkdir(exist_ok=True)
        shutil.copy(source, waiting / f"{target.stem}{source.suffix}")
        with (waiting / "jobs.txt").open("a") as jobs:
            jobs.write(f"{target.stem}{source.suffix} {kind} {quality} {size or 0}\n")
        return print(f"{target.name} waits for a Mac")
    command = ["xcrun", "TextureConverter", f"--compression_format={quality}", "--file_format=KTX",
               "--compression_quality=Production", "--disable_annotation", "--wrap_mode=Repeat"]
    if kind == "color":
        command += ["--gamma_in=sRGB", "--gamma_out=sRGB", "--srgb_format"]
    if kind == "normal":
        command += ["--normal_map"]
    if size:
        command += [f"--max_extent={size}"]
    result = subprocess.run([*command, f"--output={target}", str(source)], capture_output=True, text=True, check=False)
    if result.returncode != 0 or not target.exists():
        raise RuntimeError(f"{source.name}: {result.stdout[-400:]}{result.stderr[-400:]}")


def compress_all(jobs):
    # The converter is itself multithreaded; two at a time keeps an 8 GB Mac responsive.
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(lambda job: compress_texture(*job[0], **job[1]), jobs))


def write_json(path, value):
    pathlib.Path(path).write_text(json.dumps(value, separators=(",", ":"), allow_nan=False))


def lathe(profile, sides=48, crease=50):
    """A shape spun round the vertical axis from (radius, height) pairs, bottom first: positions, normals, tangents, uvs and
    triangles. Corners sharper than `crease` degrees stay sharp, the rest is round."""
    profile = np.asarray(profile, np.float64)
    steps = np.diff(profile, axis=0)
    out = np.stack([steps[:, 1], -steps[:, 0]], 1) / np.maximum(np.linalg.norm(steps, axis=1, keepdims=True), 1e-9)
    limit = np.cos(np.radians(crease))

    def shared(i, j):
        if not 0 <= j < len(out) or out[i] @ out[j] < limit:
            return out[i]
        both = out[i] + out[j]
        return both / np.linalg.norm(both)

    turn = np.linspace(0, 2 * np.pi, sides + 1)
    around = np.stack([np.cos(turn), np.zeros_like(turn), np.sin(turn)], 1)
    position, normal, tangent, uv, triangles = [], [], [], [], []
    for i in range(len(steps)):
        start = len(position) * (sides + 1)
        for end, bend in ((i, shared(i, i - 1)), (i + 1, shared(i, i + 1))):
            r, y = profile[end]
            position.append(around * r + [0, y, 0])
            normal.append(around * bend[0] + [0, bend[1], 0])
            tangent.append(np.stack([-np.sin(turn), np.zeros_like(turn), np.cos(turn)], 1))
            uv.append(np.stack([turn / (2 * np.pi), np.full(sides + 1, 1 - y)], 1))
        a = start + np.arange(sides)
        b = a + sides + 1
        triangles.append(np.concatenate([np.stack([a, b, b + 1], 1), np.stack([a, b + 1, a + 1], 1)]))
    return tuple(np.concatenate(v).astype(np.float32) for v in (position, normal, tangent, uv)) + (np.concatenate(triangles),)


def skirts(position, triangles, width, sink=0.5):
    """Strips along every open edge that reach across the crack beside it, a little behind the surface.

    Thinning out a scan pulls its texture islands apart, and the sky shows through the cracks. Gives the new corners, the
    corner each one takes its texture from, and the new triangles, which count on from the corners there are.
    """
    _, welded = np.unique(np.round(position, 5), axis=0, return_inverse=True)
    welded = welded.reshape(-1)
    edges = np.concatenate([triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]]])
    across = np.concatenate([triangles[:, 2], triangles[:, 0], triangles[:, 1]])
    pairs = np.sort(welded[edges], axis=1)
    _, where, count = np.unique(pairs[:, 0].astype(np.int64) * (welded.max() + 1) + pairs[:, 1], return_index=True, return_counts=True)
    where = where[count == 1]
    edges, across = edges[where], across[where]
    a, b, c = position[edges[:, 0]], position[edges[:, 1]], position[across]
    face, along = normalize(np.cross(b - a, c - a)), normalize(b - a)
    step = (np.cross(along, face) - face * sink) * width
    # Neighbouring strips share their outer corners, so nothing opens between them.
    outer = np.zeros((welded.max() + 1, 3))
    for side in (0, 1):
        np.add.at(outer, welded[edges[:, side]], step)
    kept, place = np.unique(edges.reshape(-1), return_inverse=True)
    place = place.reshape(-1, 2) + len(position)
    corners = position[kept] + normalize(outer[welded[kept]]) * width * np.sqrt(1 + sink * sink)
    strips = np.concatenate([np.stack([edges[:, 1], edges[:, 0], place[:, 0]], axis=1), np.stack([edges[:, 1], place[:, 0], place[:, 1]], axis=1)])
    return corners.astype(np.float32), kept, strips
