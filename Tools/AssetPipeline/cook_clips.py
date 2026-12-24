"""Turn Rocketbox motion capture into one compact clip library. Run inside Blender:

    blender --background --factory-startup --disable-autoexec --python cook_clips.py -- CLIP_DIR SKELETON_JSON OUT_DIR

Bone directions are copied absolutely, so a clip fits every actor that shares the skeleton.
"""
import json
import pathlib
import sys

import bpy
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import stagekit as kit  # noqa: E402

RATE = 20
LONGEST = 24.0
FACE = ("Eye", "Jaw", "Lip", "Mouth", "Tongue", "Masseter", "Caninus", "lip", "Cheek", "brow", "Nose")


def conjugate(q):
    return q * np.array([-1, -1, -1, 1])


def multiply(a, b):
    ax, ay, az, aw = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    bx, by, bz, bw = b[..., 0], b[..., 1], b[..., 2], b[..., 3]
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], axis=-1)


def cook(path, names, parents):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.fbx_import(filepath=str(path))
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    scene = bpy.context.scene
    start, end = bpy.data.actions[0].frame_range
    source_rate = scene.render.fps
    seconds = min((end - start) / source_rate, LONGEST)
    count = max(2, int(round(seconds * RATE)))
    rotation = np.zeros((count, len(names), 4))
    root = np.zeros((count, 3))
    feet = np.zeros((count, 2, 3))
    pose = [armature.pose.bones["Bip01 " + n] for n in names]
    for frame in range(count):
        moment = start + frame * source_rate / RATE
        scene.frame_set(int(moment), subframe=moment - int(moment))
        for i, bone in enumerate(pose):
            world = kit.AXES @ (armature.matrix_world @ bone.matrix)
            location, q, _ = world.decompose()
            rotation[frame, i] = (q.x, q.y, q.z, q.w)
            if i == 0:
                root[frame] = location
            if names[i] in ("L Foot", "R Foot"):
                feet[frame, 0 if names[i][0] == "L" else 1] = location
    local = rotation.copy()
    for i, parent in enumerate(parents):
        if parent >= 0:
            local[:, i] = multiply(conjugate(rotation[:, parent]), rotation[:, i])
    # Keep neighbouring frames on the same side of the sphere so they interpolate the short way.
    for frame in range(1, count):
        flip = np.sum(local[frame] * local[frame - 1], axis=1) < 0
        local[frame, flip] *= -1

    name = path.stem.replace(".max", "")
    travels = "_walk_" in name or "_run_" in name
    speed, strikes = 0.0, []
    if travels:
        duration = (count - 1) / RATE
        drift = (root[-1] - root[0]) / duration
        speed = float(np.hypot(drift[0], drift[2]))
        t = np.arange(count) / RATE
        for axis in (0, 2):
            root[:, axis] -= root[0, axis] + drift[axis] * t
        for side in range(2):
            forward = feet[:, side, 2] - drift[2] * t
            for frame in range(count - 1):
                before, after = forward[(frame - 1) % (count - 1)], forward[(frame + 1) % (count - 1)]
                if forward[frame] >= before and forward[frame] > after and forward[frame] > forward.mean():
                    strikes.append(round(frame / RATE, 3))
    else:
        root[:, [0, 2]] -= root[:, [0, 2]].mean(axis=0)
    data = root.astype("<f4").tobytes() + np.rint(np.clip(local, -1, 1) * 32767).astype("<i2").tobytes()
    return {"name": name, "frames": count, "speed": round(speed, 3), "loops": travels, "strikes": sorted(strikes)}, data


def main():
    clips, skeleton, out = (pathlib.Path(p) for p in sys.argv[sys.argv.index("--") + 1:][:3])
    bones = json.loads(skeleton.read_text())["bones"]
    body = [i for i, b in enumerate(bones) if not any(word in b["name"] for word in FACE)]
    names = [bones[i]["name"] for i in body]
    parents = [body.index(bones[i]["parent"]) if bones[i]["parent"] in body else -1 for i in body]
    entries, blobs, offset = [], [], 0
    for path in sorted(clips.glob("*.fbx")):
        entry, data = cook(path, names, parents)
        entry["offset"] = offset
        offset += len(data)
        entries.append(entry)
        blobs.append(data)
        print(f"CLIP {entry['name']}: {entry['frames'] / RATE:.1f}s speed {entry['speed']} strikes {len(entry['strikes'])}", flush=True)
    (out / "clips.bin").write_bytes(b"".join(blobs))
    kit.write_json(out / "clips.json", {"rate": RATE, "bones": names, "clips": entries})
    print(f"COOKED {len(entries)} clips, {offset / 1e6:.1f} MB, {len(names)} bones")


main()
