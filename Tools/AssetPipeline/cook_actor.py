"""Turn a Rocketbox avatar into a game actor. Run inside Blender:

    blender --background --factory-startup --disable-autoexec --python cook_actor.py -- RAW_DIR SOURCE_NAME ACTOR_ID OUT_DIR [SIZE]

SIZE is the edge of the largest texture. The crew is never seen in close-up and does with half of what the cast gets.
"""
import glob
import pathlib
import shutil
import sys

import bpy
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import costumes  # noqa: E402
import stagekit as kit  # noqa: E402

VISEMES = ["AA_VI_00_Sil", "AA_VI_01_PP", "AA_VI_02_FF", "AA_VI_03_TH", "AA_VI_04_DD", "AA_VI_05_KK", "AA_VI_06_CH",
           "AA_VI_07_SS", "AA_VI_08_nn", "AA_VI_09_RR", "AA_VI_10_aa", "AA_VI_11_E", "AA_VI_12_I", "AA_VI_13_O", "AA_VI_14_U"]
EXPRESSIONS = ["AU_01_InnerBrowRaiser", "AU_02_OuterBrowRaiser", "AU_04_BrowLowerer", "AU_05_UpperLidRaiser",
               "AU_06_CheekRaiser", "AU_07_LidTightener", "AU_09_NoseWrinkler", "AU_12_LipCornerPuller",
               "AU_15_LipCornerDepressor", "AU_17_ChinRaiser", "AU_20_LipStretcher", "AU_23_LipTightener",
               "AU_24_LipPressor", "AU_26_JawDrop", "AU_45_Blink"]
SKIN_BONES = ("Hand", "Finger", "Forearm", "UpperArm", "Clavicle", "Neck", "Spine", "Thigh", "Calf", "Foot")


def image(path):
    loaded = bpy.data.images.load(str(path))
    loaded.colorspace_settings.name = "Non-Color"
    w, h = loaded.size
    pixels = np.empty(w * h * 4, np.float32)
    loaded.pixels.foreach_get(pixels)
    bpy.data.images.remove(loaded)
    return pixels.reshape(h, w, 4)  # bottom row first, like Blender's v coordinate


def save_png(pixels, path):
    h, w, _ = pixels.shape
    out = bpy.data.images.new("out", w, h, alpha=True)
    out.colorspace_settings.name = "Non-Color"
    out.alpha_mode = "CHANNEL_PACKED"
    out.pixels.foreach_set(np.ascontiguousarray(pixels, dtype=np.float32).ravel())
    out.filepath_raw, out.file_format = str(path), "PNG"
    out.save()
    bpy.data.images.remove(out)


def halve(pixels):
    h, w, c = pixels.shape
    return pixels.reshape(h // 2, 2, w // 2, 2, c).mean(axis=(1, 3))


def sample(pixels, uv):
    h, w, _ = pixels.shape
    x = np.clip((uv[:, 0] % 1 * w).astype(int), 0, w - 1)
    y = np.clip((uv[:, 1] % 1 * h).astype(int), 0, h - 1)
    return pixels[y, x, :3]


def refine(world, normal, tangent, sign, uv, triangles, vertex, joints, weights, deltas, chosen):
    """Split the chosen triangles in four and pull the new points onto a smooth surface (Phong tessellation), so
    heads and hands keep round outlines in close-up. Edges shared with untouched triangles stay straight."""
    count, corners = len(world), len(vertex)
    picked = triangles[chosen]
    ends = np.stack([picked, np.roll(picked, -1, axis=1)], axis=2).reshape(-1, 2)  # corner pairs, three per triangle
    pair = np.sort(vertex[ends], axis=1).astype(np.int64)
    keys, edge = np.unique(pair[:, 0] * count + pair[:, 1], return_inverse=True)
    edge = edge.ravel()
    others = triangles[~chosen]
    outside = np.sort(vertex[np.stack([others, np.roll(others, -1, axis=1)], axis=2).reshape(-1, 2)], axis=1).astype(np.int64)
    straight = np.isin(keys, outside[:, 0] * count + outside[:, 1])

    a, b = world[vertex[ends[:, 0]]], world[vertex[ends[:, 1]]]
    na, nb = normal[ends[:, 0]], normal[ends[:, 1]]
    middle = (a + b) / 2
    on_a = middle - np.sum((middle - a) * na, axis=1, keepdims=True) * na
    on_b = middle - np.sum((middle - b) * nb, axis=1, keepdims=True) * nb
    shift = ((on_a + on_b) / 2 - middle) * 0.72
    total, uses = np.zeros((len(keys), 3)), np.zeros(len(keys))
    np.add.at(total, edge, shift)
    np.add.at(uses, edge, 1)
    total[straight] = 0
    first, second = (keys // count).astype(np.int64), (keys % count).astype(np.int64)
    new_world = (world[first] + world[second]) / 2 + (total / uses[:, None]).astype(np.float32)

    # Blend bone weights of the two ends and keep the strongest four.
    dense = np.zeros((len(keys), int(joints.max()) + 1))
    rows = np.arange(len(keys))[:, None]
    np.add.at(dense, (rows, joints[first]), weights[first] / 2)
    np.add.at(dense, (rows, joints[second]), weights[second] / 2)
    new_joints = np.argsort(-dense, axis=1)[:, :4].astype(np.uint32)
    new_weights = np.take_along_axis(dense, new_joints.astype(np.int64), axis=1)
    new_weights /= new_weights.sum(axis=1, keepdims=True)
    new_joints[new_weights == 0] = 0
    new_deltas = (deltas[:, first] + deltas[:, second]) / 2

    middle_corner = corners + np.arange(len(ends)).reshape(-1, 3)
    c, m = picked, middle_corner
    split = np.stack([np.stack([c[:, 0], m[:, 0], m[:, 2]], 1), np.stack([m[:, 0], c[:, 1], m[:, 1]], 1),
                      np.stack([m[:, 2], m[:, 1], c[:, 2]], 1), np.stack([m[:, 0], m[:, 1], m[:, 2]], 1)], axis=1)
    return (
        np.concatenate([world, new_world]),
        np.concatenate([normal, kit.normalize(na + nb)]),
        np.concatenate([tangent, kit.normalize(tangent[ends[:, 0]] + tangent[ends[:, 1]] + 1e-7)]),
        np.concatenate([sign, sign[ends[:, 0]]]),
        np.concatenate([uv, (uv[ends[:, 0]] + uv[ends[:, 1]]) / 2]),
        np.concatenate([others, split.reshape(-1, 3)]),
        np.concatenate([vertex, count + edge]),
        np.concatenate([joints, new_joints]), np.concatenate([weights, new_weights]),
        np.concatenate([deltas, new_deltas], axis=1))


def read(path):
    """One model: its bones, and its body."""
    before = set(bpy.data.objects)
    if bpy.app.version >= (4, 5, 0):
        bpy.ops.wm.fbx_import(filepath=str(path))
    else:  # an older Blender reads it with its add-on, and comes to the same bones
        bpy.ops.import_scene.fbx(filepath=str(path), use_anim=False)
    new = [o for o in bpy.data.objects if o not in before]
    return next(o for o in new if o.type == "ARMATURE"), next(o for o in new if o.type == "MESH")


def dressed(raw, source, places, index):
    """The body of another model, clothes and hands, moved bone by bone to where somebody else has those bones: their corners and points, as
    `mesh_corners` gives them, and which bones they hang on. The pictures of that body lie in the folder of that model."""
    armature, body = read(raw / f"{source}_facial.fbx")
    mesh = body.data
    vertex, position, normal, tangent, sign, uv, triangles, material = kit.mesh_corners(mesh)
    to_world = np.array(body.matrix_world, dtype=np.float32)
    turn = to_world[:3, :3] / np.linalg.norm(to_world[:3, 0])
    world = kit.to_game(position @ to_world[:3, :3].T + to_world[:3, 3]).astype(float)
    normal, tangent = kit.normalize(kit.to_game(normal @ turn.T)), kit.normalize(kit.to_game(tangent @ turn.T))
    moves = {}
    for bone in armature.data.bones:
        if bone.name in places:
            here = np.array((kit.AXES @ (armature.matrix_world @ bone.matrix_local)).normalized())
            moves[bone.name] = places[bone.name] @ np.linalg.inv(here)
    names = [g.name for g in body.vertex_groups]
    joints, weights, out, spin = np.zeros((len(mesh.vertices), 4), np.uint32), np.zeros((len(mesh.vertices), 4)), np.zeros_like(world), np.zeros((len(world), 3, 3))
    for v in mesh.vertices:
        strongest = sorted((g for g in v.groups if names[g.group] in moves), key=lambda g: -g.weight)[:4]
        total = sum(g.weight for g in strongest)
        for slot, g in enumerate(strongest):
            share, move = g.weight / total, moves[names[g.group]]
            joints[v.index, slot], weights[v.index, slot] = index[names[g.group]], share
            out[v.index] += share * (move[:3, :3] @ world[v.index] + move[:3, 3])
            spin[v.index] += share * move[:3, :3]
    normal = kit.normalize(np.einsum("nij,nj->ni", spin[vertex], normal)).astype(np.float32)
    tangent = kit.normalize(np.einsum("nij,nj->ni", spin[vertex], tangent)).astype(np.float32)
    worn = next(i for i, m in enumerate(mesh.materials) if m.name.endswith("body"))
    return vertex, out.astype(np.float32), normal, tangent, sign, uv, triangles[material == worn], joints, weights, raw / mesh.materials[worn].name


def main():
    raw, source, actor, out, *rest = sys.argv[sys.argv.index("--") + 1:]
    size = int(rest[0]) if rest else 2048
    raw, out = pathlib.Path(raw), pathlib.Path(out)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    armature, body = read(raw / f"{source}_facial.fbx")
    mesh = body.data

    # Skeleton: parents first, positions in metres.
    bones, index, frames = [], {}, {}
    for bone in armature.data.bones:
        world = kit.AXES @ (armature.matrix_world @ bone.matrix_local)
        frames[bone.name] = np.array(world.normalized())
        location, rotation, _ = world.decompose()
        index[bone.name] = len(bones)
        bones.append({
            "name": bone.name.replace("Bip01 ", ""),
            "parent": index[bone.parent.name] if bone.parent else -1,
            "position": [round(v, 6) for v in location],
            "rotation": [round(v, 7) for v in (rotation.x, rotation.y, rotation.z, rotation.w)],
        })
    if actor in costumes.CARRIES:
        carries = costumes.CARRIES[actor]
        index[carries["bone"]] = len(bones)
        bones.append({"name": carries["bone"], "parent": index["Bip01 R Hand"], "position": carries["at"], "rotation": [0, 0, 0, 1]})
    parents = [b["parent"] for b in bones]
    assert all(p < i for i, p in enumerate(parents))

    vertex, position, normal, tangent, sign, uv, triangles, material = kit.mesh_corners(mesh)
    to_world = np.array(body.matrix_world, dtype=np.float32)
    turn = to_world[:3, :3] / np.linalg.norm(to_world[:3, 0])
    world = kit.to_game(position @ to_world[:3, :3].T + to_world[:3, 3])
    normal, tangent = kit.normalize(kit.to_game(normal @ turn.T)), kit.normalize(kit.to_game(tangent @ turn.T))

    # Four strongest bones per vertex.
    groups = [index.get(g.name, 0) for g in body.vertex_groups]
    joints, weights = np.zeros((len(mesh.vertices), 4), np.uint32), np.zeros((len(mesh.vertices), 4), np.float64)
    for v in mesh.vertices:
        strongest = sorted(v.groups, key=lambda g: -g.weight)[:4]
        for slot, g in enumerate(strongest):
            joints[v.index, slot], weights[v.index, slot] = groups[g.group], g.weight
    weights /= np.maximum(weights.sum(axis=1, keepdims=True), 1e-9)
    strongest = joints[:, 0]

    # Split the source materials into what they are made of.
    names = [m.name for m in mesh.materials]
    prefix = names[0].rsplit("_", 1)[0]
    textures = {part: raw / f"{prefix}_{part}" for part in ("head", "body", "opacity")}
    if actor in costumes.BODIES:
        other = costumes.BODIES[actor]
        vertex_b, world_b, normal_b, tangent_b, sign_b, uv_b, triangles_b, joints_b, weights_b, textures["body"] = dressed(raw.parent / other, other, frames, index)
    head_color = image(f"{textures['head']}_color.tga")
    body_color = image(f"{textures['body']}_color.tga")
    head_index = next(i for i, n in enumerate(names) if n.endswith("head"))
    body_index = next(i for i, n in enumerate(names) if n.endswith("body"))
    if actor in costumes.BODIES:
        # The head stays, and under it goes the other body.
        kept = material != body_index
        triangles, material = np.concatenate([triangles[kept], triangles_b + len(vertex)]), np.concatenate([material[kept], np.full(len(triangles_b), body_index, material.dtype)])
        vertex, world = np.concatenate([vertex, vertex_b + len(world)]), np.concatenate([world, world_b])
        normal, tangent, sign, uv = np.concatenate([normal, normal_b]), np.concatenate([tangent, tangent_b]), np.concatenate([sign, sign_b]), np.concatenate([uv, uv_b])
        joints, weights = np.concatenate([joints, joints_b]), np.concatenate([weights, weights_b])
    if actor in costumes.ALL:
        # Only the corners of the head look at its picture.
        of_head = np.zeros(len(vertex), bool)
        of_head[triangles[material == head_index].reshape(-1)] = True
        before = world.copy()
        costumes.ALL[actor](head_color, body_color, uv[of_head], vertex[of_head], world)
        costumes.turn(world, normal, vertex, triangles, np.linalg.norm(world - before, axis=1) > 2e-3)
    if actor in costumes.GONE:
        (x0, y0, x1, y1), high = costumes.GONE[actor]
        at, tall = uv[triangles].mean(axis=1) * 900, world[vertex[triangles], 1].mean(axis=1)
        stays = ~((material == body_index) & (at[:, 0] > x0) & (at[:, 0] < x1) & (900 - at[:, 1] > y0) & (900 - at[:, 1] < y1) & (tall > high))
        triangles, material = triangles[stays], material[stays]
    if actor in costumes.WITHOUT:
        stays = ~np.isin(material, [i for i, m in enumerate(names) if costumes.WITHOUT[actor] in m])
        triangles, material = triangles[stays], material[stays]
    loose = next((i for i, m in enumerate(names) if m.endswith("opacity")), len(names))
    if actor in costumes.LASHES:
        # Of the loose hair only the lashes stay.
        x0, y0, x1, y1 = costumes.LASHES[actor]
        at = uv[triangles].mean(axis=1) * 900
        stays = (material != loose) | ((at[:, 0] > x0) & (at[:, 0] < x1) & (900 - at[:, 1] > y0) & (900 - at[:, 1] < y1))
        triangles, material = triangles[stays], material[stays]
    # Small things and flames are numbered behind the materials of the model.
    things, flame = len(names), len(names) + 1
    places, own = {name: bones[i]["position"] for name, i in index.items()}, len(vertex)
    for piece in costumes.SEWN[actor](world, vertex[triangles[material == head_index]], places) if actor in costumes.SEWN else []:
        points, normals, uvs, faces = (np.asarray(piece[k], t) for k, t in (("points", np.float32), ("normals", np.float32), ("uvs", np.float32), ("faces", np.int32)))
        along, turned = kit.tangents(points, normals, uvs, faces)
        triangles, material = np.concatenate([triangles, faces + len(vertex)]), np.concatenate([material, np.full(len(faces), {"things": things, "flame": flame, "loose": loose}.get(piece.get("part"), head_index if piece.get("picture") == "head" else body_index), material.dtype)])
        vertex = np.concatenate([vertex, np.arange(len(points), dtype=vertex.dtype) + len(world)])
        world, normal, tangent = np.concatenate([world, points]), np.concatenate([normal, normals]), np.concatenate([tangent, along])
        sign, uv = np.concatenate([sign, turned]), np.concatenate([uv, uvs])
        slots, shares = np.zeros((len(points), 4), np.uint32), np.zeros((len(points), 4))
        for i, bound in enumerate(piece["weights"]):
            for slot, (name, share) in enumerate(sorted(bound.items(), key=lambda b: -b[1])):
                slots[i, slot], shares[i, slot] = index[name], share
        joints, weights = np.concatenate([joints, slots]), np.concatenate([weights, shares])
    strongest = joints[:, 0]
    eyes = [index[n] for n in ("Bip01 LEye", "Bip01 REye")]
    corner_vertex = vertex[triangles]
    is_eye = np.isin(strongest[corner_vertex], eyes).all(axis=1)
    centre_uv = uv[triangles].mean(axis=1)

    skin_bones = [i for n, i in index.items() if any(key in n for key in SKIN_BONES)]
    face_triangles = (material == head_index) & ~is_eye
    face_colors = sample(head_color, centre_uv[face_triangles & (triangles < own).all(axis=1)])
    bright = face_colors[face_colors.sum(axis=1) > np.percentile(face_colors.sum(axis=1), 55)]
    tone = np.median(bright, axis=0)
    body_colors = sample(body_color, centre_uv)
    chroma = body_colors / np.maximum(body_colors.sum(axis=1, keepdims=True), 1e-3)
    close = np.linalg.norm(chroma - tone / tone.sum(), axis=1) < 0.034
    close &= np.abs(body_colors.sum(axis=1) / tone.sum() - 1) < 0.42
    hands = [i for n, i in index.items() if "Hand" in n or "Finger" in n]
    is_hand = np.isin(strongest[corner_vertex], hands).all(axis=1)
    is_skin = (material == body_index) & (is_hand | (np.isin(strongest[corner_vertex], skin_bones).any(axis=1) & close))

    part = np.select(
        [material == things, material == flame, is_eye, material == head_index, is_skin, material == body_index], [5, 6, 0, 1, 2, 3], default=4)
    if actor in costumes.SMOOTH:
        part[part == 4] = -1
    parts = [("eye", "eye", "head"), ("face", "skin", "head"), ("skin", "skin", "body"),
             ("wardrobe", "fabric", "body"), ("hair", "hair", "opacity"), ("things", "standard", "head"), ("flame", "emissive", "head")]

    keys = {k.name: k for k in mesh.shape_keys.key_blocks}
    basis = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.shape_keys.reference_key.data.foreach_get("co", basis)
    deltas = []
    for name in VISEMES + EXPRESSIONS:
        moved = np.empty_like(basis)
        keys[name].data.foreach_get("co", moved)
        deltas.append(kit.to_game((moved - basis).reshape(-1, 3) @ to_world[:3, :3].T))
    deltas = np.stack(deltas)
    # No face moves what was sewn on.
    deltas = np.concatenate([deltas, np.zeros((len(deltas), len(world) - deltas.shape[1], 3), deltas.dtype)], axis=1)
    # What was sewn on has as many corners as it needs.
    smooth = np.isin(part, [1, 2, 4]) & ~((triangles >= own).all(axis=1) & bool(costumes.FINE.get(actor)))
    world, normal, tangent, sign, uv, triangles, vertex, joints, weights, deltas = refine(
        world, normal, tangent, sign, uv, triangles, vertex, joints, weights, deltas, smooth)
    part = np.concatenate([part[~smooth], np.repeat(part[smooth], 4)])

    corners = triangles.reshape(-1)
    corner_part = np.repeat(part, 3)
    first, remap = kit.unique_rows([vertex[corners], normal[corners], uv[corners], sign[corners], corner_part])
    kept = corners[first]

    # Vertices that a face shape can move come first, so the GPU only looks at those.
    movable = np.abs(deltas).max(axis=(0, 2)) > 2e-5
    order = np.argsort(~movable[vertex[kept]], kind="stable")
    place = np.empty_like(order)
    place[order] = np.arange(len(order))
    kept, remap = kept[order], place[remap]
    morph_count = int(movable[vertex[kept]].sum())

    source_vertex = vertex[kept]
    count = len(kept)
    packed = np.zeros(count, dtype=[("p", "<f4", 3), ("n", "<u4"), ("t", "<u4"), ("uv", "<f4", 2), ("j", "<u4"), ("w", "<u4")])
    packed["p"], packed["n"] = world[source_vertex], kit.pack_direction(normal[kept])
    packed["t"] = kit.pack_direction(tangent[kept], -sign[kept])  # the v axis is flipped below
    packed["uv"] = np.stack([uv[kept][:, 0], 1 - uv[kept][:, 1]], axis=1)
    j = joints[source_vertex]
    q = np.rint(weights[source_vertex] * 255).astype(np.int64)
    q[:, 0] += 255 - q.sum(axis=1)
    q = q.astype(np.uint32)
    packed["j"] = j[:, 0] | (j[:, 1] << 8) | (j[:, 2] << 16) | (j[:, 3] << 24)
    packed["w"] = q[:, 0] | (q[:, 1] << 8) | (q[:, 2] << 16) | (q[:, 3] << 24)

    indices, submeshes = [], []
    faces = remap.reshape(-1, 3)
    offset = 0
    for number, (name, model, texture) in enumerate(parts):
        chosen = faces[part == number]
        if not len(chosen):
            continue
        submeshes.append({"name": name, "model": model, "texture": f"{costumes.SAME.get(actor) or (costumes.CLOTHES.get(actor, actor) if texture == 'body' else actor)}_{texture}",
                          "indexStart": offset, "indexCount": int(chosen.size)} | ({"glow": costumes.GLOW} if name == "flame" else {}))
        indices.append(chosen.reshape(-1))
        offset += chosen.size
    indices = np.concatenate(indices).astype("<u4")
    morphs = deltas[:, source_vertex[:morph_count]].astype("<f2")

    folder = out / "actors"
    folder.mkdir(parents=True, exist_ok=True)
    blob = packed.tobytes() + indices.tobytes() + morphs.tobytes()
    (folder / f"{actor}.bin").write_bytes(blob)
    top = float(world[:, 1].max())
    kit.write_json(folder / f"{actor}.json", {
        "id": actor, "source": source, "height": round(top, 3), "bones": bones, "submeshes": submeshes,
        "vertexCount": count, "indexCount": int(len(indices)), "morphCount": morph_count,
        "morphNames": [n.split("_", 3 if n.startswith("AA") else 2)[-1] for n in VISEMES + EXPRESSIONS],
        "skinTone": [round(float(v), 4) for v in tone],
    } | ({"carries": costumes.CARRIES[actor]} if actor in costumes.CARRIES else {}))

    # Textures: gloss maps become roughness, everything goes to ASTC.
    temporary = pathlib.Path(bpy.app.tempdir)
    jobs = []
    for name in ("head", "body") if actor not in costumes.SAME else ():  # cook_hair.py makes the cut-out hair
        if name == "body" and actor in costumes.CLOTHES:
            continue
        stem = str(textures[name])
        color = {"head": head_color, "body": body_color}[name]
        color[:, :, 3] = 1
        png = temporary / f"{actor}_{name}_base.png"
        save_png(color, png)
        if name == "head" and actor in costumes.STUFF:  # cook_hair.py needs to see the hair as it is now
            shutil.copy(png, pathlib.Path(stem).parent / f"{actor}_head_painted.png")
        jobs.append(((png, out / "textures" / f"{actor}_{name}_base.ktx", "color"), {"size": size}))
        gloss = halve(image(f"{stem}_specular.tga"))[:, :, :3].mean(axis=2)
        felt = costumes.FELT.get(actor, []) if name == "head" else []
        for x0, y0, x1, y1 in felt:
            gloss *= 1 - costumes.box(gloss[..., None], x0 / 900, y0 / 900, x1 / 900, y1 / 900)
        for (x0, y0, x1, y1), shine in costumes.GLOSS.get(actor, []) if name == "body" else ():
            gloss += (shine - gloss) * costumes.box(gloss[..., None], x0 / 900, y0 / 900, x1 / 900, y1 / 900)
        rough = np.clip(0.80 - 0.95 * gloss, 0.40, 0.84) if name == "head" else np.clip(0.93 - 1.5 * gloss, 0.22, 0.95)
        surface = np.stack([np.ones_like(rough), rough, np.zeros_like(rough), np.ones_like(rough)], axis=2)
        png = temporary / f"{actor}_{name}_surface.png"
        save_png(surface, png)
        jobs.append(((png, out / "textures" / f"{actor}_{name}_surface.ktx", "data"), {"quality": "ASTC8x8", "size": size // 2}))
        relief = image(glob.glob(f"{stem}_normal.tga")[0])
        for x0, y0, x1, y1 in felt:
            costumes.lay(relief, costumes.box(relief, x0 / 900, y0 / 900, x1 / 900, y1 / 900), (0.5, 0.5, 1))
        if name == "body":
            relief = halve(relief)
        png = temporary / f"{actor}_{name}_normal.png"
        save_png(relief, png)
        jobs.append(((png, out / "textures" / f"{actor}_{name}_normal.ktx", "normal"), {"quality": "ASTC6x6", "size": size}))
    kit.compress_all(jobs)
    print(f"COOKED {actor}: {count} vertices, {len(indices) // 3} triangles, {morph_count} moving, {len(blob) // 1024} KB, "
          f"parts {[(s['name'], s['indexCount'] // 3) for s in submeshes]}, tone {np.round(tone, 2)}")


main()
