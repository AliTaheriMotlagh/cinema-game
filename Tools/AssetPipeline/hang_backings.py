"""Hang the painted views behind the windows of sets that are cooked already:

    python3 hang_backings.py PICTURES_DIR CONTENT_DIR

Needs numpy, Pillow and astcenc (https://github.com/ARM-software/astc-encoder). `paint_backings.py` makes the pictures.
Cooking a set again hangs the same views, because the places are read from set_layouts.py. Running this twice changes nothing.
"""
import json
import pathlib
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

from set_layouts import BACKINGS, backing_material

VERTEX = np.dtype([("p", "<f4", 3), ("n", "<u4"), ("t", "<u4"), ("uv", "<f4", 2)])


def bleed(picture):
    """Spreads the colour of the houses into the clear sky, so their edges do not turn dark when the picture shrinks."""
    pixels = np.asarray(picture, np.float32)
    colour, cover = pixels[:, :, :3] * (pixels[:, :, 3:] / 255), pixels[:, :, 3:] / 255
    small = [(colour, cover)]
    while min(small[-1][0].shape[:2]) > 1:
        c, a = small[-1]
        h, w = c.shape[0] // 2 * 2, c.shape[1] // 2 * 2
        small.append(tuple(v[:h, :w].reshape(h // 2, 2, w // 2, 2, -1).mean((1, 3)) for v in (c, a)))
    filled = small[-1][0] / np.maximum(small[-1][1], 1e-4)
    for c, a in reversed(small[:-1]):
        up = filled.repeat(2, 0).repeat(2, 1)
        up = np.pad(up, ((0, c.shape[0] - up.shape[0]), (0, c.shape[1] - up.shape[1]), (0, 0)), "edge")
        filled = np.where(a > 0.02, c / np.maximum(a, 1e-4), up)
    return Image.fromarray(np.concatenate([np.clip(filled, 0, 255), pixels[:, :, 3:]], 2).astype(np.uint8), "RGBA")


def save_ktx(source, target):
    picture = Image.open(source).convert("RGBA")
    if picture.getextrema()[3][0] < 255:
        picture = bleed(picture)
    levels = []
    with tempfile.TemporaryDirectory() as folder:
        png, astc = pathlib.Path(folder) / "level.png", pathlib.Path(folder) / "level.astc"
        level, size = 0, picture.size
        while True:
            w, h = max(1, size[0] >> level), max(1, size[1] >> level)
            (picture if level == 0 else picture.resize((w, h), Image.LANCZOS)).save(png)
            subprocess.run(["astcenc", "-cs", str(png), str(astc), "6x6", "-thorough", "-silent"], check=True)
            levels.append(astc.read_bytes()[16:])
            if w == h == 1:
                break
            level += 1
    header = b"\xabKTX 11\xbb\r\n\x1a\n" + struct.pack("<13I", 0x04030201, 0, 1, 0, 0x93D4, 0x1908, *size, 0, 0, 1, len(levels), 0)
    target.write_bytes(header + b"".join(struct.pack("<I", len(d)) + d for d in levels))
    print(f"{target.name}: {target.stat().st_size / 1e6:.1f} MB, {len(levels)} levels")


def pack(v, sign=0):
    """A unit vector in ten bits an axis, and the side of the bitangent, like stagekit.pack_direction."""
    q = np.rint((np.asarray(v, float) * 0.5 + 0.5).clip(0, 1) * 1023).astype(np.uint32)
    return q[0] | (q[1] << 10) | (q[2] << 20) | np.uint32(sign << 30)


def hang(content, set_id, backing):
    path = content / "sets" / f"{set_id}.json"
    manifest, data = json.loads(path.read_text()), path.with_suffix(".bin").read_bytes()
    name = f"view: {backing['name']}"
    if any(m["name"] == name for m in manifest["materials"]):
        print(f"{set_id}: already hangs there")
        return
    probes = manifest.get("probes")
    split = manifest["vertexCount"] * 28
    vertices, indices, rest = data[:split], data[split:split + manifest["indexCount"] * 4], data[split + manifest["indexCount"] * 4:]
    corners = np.asarray(backing["corners"], np.float32)
    right, up = corners[1] - corners[0], corners[3] - corners[0]
    normal, right = np.cross(right, up), right / np.linalg.norm(right)
    normal /= np.linalg.norm(normal)
    fresh = np.zeros(4, VERTEX)
    fresh["p"], fresh["uv"] = corners, [[0, 1], [1, 1], [1, 0], [0, 0]]
    fresh["n"], fresh["t"] = pack(normal), pack(right, 3)
    manifest["materials"].append(backing_material(backing))
    manifest["meshes"].append({"material": len(manifest["materials"]) - 1, "vertexStart": manifest["vertexCount"], "indexStart": manifest["indexCount"], "indexCount": 6,
                               "low": [round(float(v), 4) for v in corners.min(0)], "high": [round(float(v), 4) for v in corners.max(0)]})
    # What hung there before comes down. Its geometry stays in the file, so that nothing else has to move.
    before = len(manifest["instances"])
    gone = {i for i, m in enumerate(manifest["meshes"]) if manifest["materials"][m["material"]]["name"] in backing["replaces"]}
    manifest["instances"] = [i for i in manifest["instances"] if i["mesh"] not in gone]
    print(f"{set_id}: {backing['name']} up, {before - len(manifest['instances'])} pieces down")
    manifest["instances"].append({"mesh": len(manifest["meshes"]) - 1, "transform": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], "item": backing["item"], "castsShadow": False})
    manifest["vertexCount"] += 4
    manifest["indexCount"] += 6
    if probes:
        probes["surfelOffset"] += 4 * 28 + 6 * 4
        probes["hitOffset"] += 4 * 28 + 6 * 4
    path.with_suffix(".bin").write_bytes(vertices + fresh.tobytes() + indices + np.asarray([0, 1, 2, 0, 2, 3], "<u4").tobytes() + rest)
    path.write_text(json.dumps(manifest, separators=(",", ":")))


if __name__ == "__main__":
    pictures, content = (pathlib.Path(p) for p in sys.argv[1:3])
    for set_id, backing in BACKINGS.items():
        for time in ("day", "night"):
            target = content / "textures" / f"backing_{backing['name']}_{time}.ktx"
            if not target.exists():
                save_ktx(pictures / f"backing_{backing['name']}_{time}.png", target)
        hang(content, set_id, backing)
