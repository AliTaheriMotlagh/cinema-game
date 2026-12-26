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
# What the crew does while it waits is seen in passing.
SHORTER = {"idle_look_around": 10.0, "idle_waiting": 10.0, "documents": 10.0, "documentfile": 10.0, "drink_idle": 8.0, "headphones": 10.0,
           "hold_bag": 8.0, "trolley": 8.0, "work_": 12.0, "crouch_": 10.0, "cell_phone_textmessage": 10.0, "dancing": 12.0, "claphands": 8.0,
           "cheer": 6.0, "listen_door": 8.0, "gestic_presentation": 8.0, "gestic_talk_left": 10.0, "gestic_talk_right": 10.0}
# These carry somebody somewhere else: round, down or up. The way is kept apart from the body, so the game can lead it.
STEPS = ("_turn_", "_sit_down", "_sit_stand_up")
FACE = ("Eye", "Jaw", "Lip", "Mouth", "Tongue", "Masseter", "Caninus", "lip", "Cheek", "brow", "Nose")


def conjugate(q):
    return q * np.array([-1, -1, -1, 1])


def multiply(a, b):
    ax, ay, az, aw = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    bx, by, bz, bw = b[..., 0], b[..., 1], b[..., 2], b[..., 3]
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], axis=-1)


def follow(root, rotation):
    """Takes the way over the floor and the turn out of a clip, in place, and returns them: x, z and heading of every frame."""
    ahead = np.stack([2 * (rotation[:, 0, 0] * rotation[:, 0, 2] + rotation[:, 0, 3] * rotation[:, 0, 1]),
                      1 - 2 * (rotation[:, 0, 0] ** 2 + rotation[:, 0, 1] ** 2)], axis=1)
    side = np.stack([1 - 2 * (rotation[:, 0, 1] ** 2 + rotation[:, 0, 2] ** 2),
                     2 * (rotation[:, 0, 0] * rotation[:, 0, 2] - rotation[:, 0, 3] * rotation[:, 0, 1])], axis=1)
    up = np.stack([2 * (rotation[:, 0, 0] * rotation[:, 0, 1] - rotation[:, 0, 3] * rotation[:, 0, 2]),
                   2 * (rotation[:, 0, 1] * rotation[:, 0, 2] + rotation[:, 0, 3] * rotation[:, 0, 0])], axis=1)
    # Whichever axis of the hips lies flattest tells where they point.
    axes = [ahead, side, up]
    flat = max(axes, key=lambda a: np.linalg.norm(a, axis=1).min())
    heading = np.unwrap(np.arctan2(flat[:, 0], flat[:, 1]))
    heading -= heading[0]
    way = np.stack([root[:, 0] - root[0, 0], root[:, 2] - root[0, 2], heading], axis=1)
    half = -heading / 2
    back = np.stack([np.zeros_like(half), np.sin(half), np.zeros_like(half), np.cos(half)], axis=1)
    for i in range(rotation.shape[1]):
        rotation[:, i] = multiply(back, rotation[:, i])
    root[:, 0], root[:, 2] = 0, 0
    return way


def cook(path, names, parents):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.fbx_import(filepath=str(path))
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    scene = bpy.context.scene
    start, end = bpy.data.actions[0].frame_range
    source_rate = scene.render.fps
    limit = next((v for k, v in SHORTER.items() if path.stem[2:].startswith(k)), LONGEST)
    seconds = min((end - start) / source_rate, limit)
    count = max(2, int(round(seconds * RATE)))
    rotation = np.zeros((count, len(names), 4))
    root = np.zeros((count, 3))
    feet = np.zeros((count, 2, 3))
    pose = [armature.pose.bones["Bip01 " + n] for n in names]
    recorded = {}

    def stand(frame):
        """Where every bone is in one recorded frame, and how it is turned."""
        if frame not in recorded:
            scene.frame_set(frame)
            worlds = [(kit.AXES @ (armature.matrix_world @ bone.matrix)).decompose() for bone in pose]
            recorded[frame] = np.array([tuple(w[0]) for w in worlds]), np.array([(w[1].x, w[1].y, w[1].z, w[1].w) for w in worlds])
        return recorded[frame]

    for frame in range(count):
        moment = start + frame * source_rate / RATE
        whole = int(moment)
        share = moment - whole
        places, turns = stand(whole)
        if share > 1e-6:
            # Blended here: between two keys with opposite signs Blender turns a body right round.
            later, further = stand(whole + 1)
            further = np.where(np.sum(turns * further, axis=1, keepdims=True) < 0, -further, further)
            places, turns = places + (later - places) * share, turns + (further - turns) * share
            turns = turns / np.linalg.norm(turns, axis=1, keepdims=True)
        rotation[frame] = turns
        root[frame] = places[0]
        feet[frame] = places[names.index("L Foot")], places[names.index("R Foot")]
    name = path.stem.replace(".max", "")
    steps = any(key in name for key in STEPS)
    way = follow(root, rotation) if steps else None

    local = rotation.copy()
    for i, parent in enumerate(parents):
        if parent >= 0:
            local[:, i] = multiply(conjugate(rotation[:, parent]), rotation[:, i])
    # Keep neighbouring frames on the same side of the sphere so they interpolate the short way.
    for frame in range(1, count):
        flip = np.sum(local[frame] * local[frame - 1], axis=1) < 0
        local[frame, flip] *= -1

    travels = "_walk_" in name or "_run_" in name
    speed, strikes, left = 0.0, [], []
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
                    if side == 0:
                        left.append(round(frame / RATE, 3))
    elif not steps:
        root[:, [0, 2]] -= root[:, [0, 2]].mean(axis=0)
    data = root.astype("<f4").tobytes() + np.rint(np.clip(local, -1, 1) * 32767).astype("<i2").tobytes()
    entry = {"name": name, "frames": count, "speed": round(speed, 3), "loops": travels, "strikes": sorted(strikes)}
    if left:
        entry["left"] = min(left)  # when the left foot comes down, so that two gaits can walk in step
    if steps:
        entry["way"] = [[round(float(v), 4) for v in row] for row in way]
    return entry, data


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
