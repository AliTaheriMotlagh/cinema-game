"""Clothes for the people of real films, painted and tailored on what an actor's model came with.

A costume gets the pictures of head and body (bottom row first, as Blender reads them), the corners of the model with their
place in the picture, and the points of the model. It changes them in place. Places are fractions of the picture, from its
top left corner, the way one sees it in a picture viewer. What a model has not got at all is sewn: see SEWN.
"""
import numpy as np


def inside(pixels, points, soft=1.5):
    """How much of every pixel lies within an outline, with an edge that is `soft` pixels wide."""
    h, w = pixels.shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    x, y = (x + 0.5), (h - y - 0.5)
    p = np.asarray(points, float) * (w, h)
    odd, near = np.zeros((h, w), bool), np.full((h, w), 1e9)
    for (ax, ay), (bx, by) in zip(p, np.roll(p, -1, axis=0)):
        if ay != by:
            odd ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay) + ax)
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
        near = np.minimum(near, np.hypot(x - ax - t * dx, y - ay - t * dy))
    return np.clip(0.5 + np.where(odd, near, -near) / soft, 0, 1)


def box(pixels, x0, y0, x1, y1):
    return inside(pixels, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)])


def lay(pixels, amount, colour):
    pixels[:, :, :3] += (np.asarray(colour, float) - pixels[:, :, :3]) * amount[..., None]


def dye(pixels, amount, colour, usual):
    """Another colour, and the folds stay. `usual` is how bright the cloth was before."""
    folds = pixels[:, :, :3].mean(axis=2) / usual
    wanted = np.asarray(colour, float) * np.clip(folds, 0.25, 1.35)[..., None] ** 1.5
    pixels[:, :, :3] += (wanted - pixels[:, :, :3]) * amount[..., None]


def director(head, body, uv, vertex, world):
    """A dark tie on the white shirt."""
    n = 900
    blade = [(443, 407), (457, 407), (463, 470), (469, 560), (471, 592), (450, 622), (429, 592), (431, 560), (437, 470)]
    knot = [(434, 384), (466, 384), (459, 411), (441, 411)]
    for outline in (blade, knot):
        p = [(x / n, y / n) for x, y in outline]
        shade = inside(body, [(x + 2.2 / n, y + 2.2 / n) for x, y in p], 14)
        body[:, :, :3] *= 1 - 0.45 * shade[..., None]
        lay(body, inside(body, p, 2), (0.085, 0.06, 0.065))
    h, w = body.shape[:2]
    x = (np.arange(w) + 0.5) / w * n
    light = np.clip(1 - np.abs(x - 446) / 9, 0, 1)[None, :] * inside(body, [(q / n, r / n) for q, r in blade], 2)
    body[:, :, :3] += 0.035 * light[..., None]


def evening(head, body, uv, vertex, world):
    """A white shirt under the dark suit. The violet one that it came with belongs to nobody's grandfather."""
    r, g, b = (body[:, :, i] for i in range(3))
    dye(body, np.clip((np.minimum(r, b) - g * 1.12) / 0.03, 0, 1) * (b > 0.12), (0.90, 0.89, 0.86), 0.56)


def haji(head, body, uv, vertex, world):
    """A long black coat, open over a white shirt, and the tall felt cap that men had to wear in Iran from 1927 on."""
    n = 900
    everything = 1 - np.maximum(box(body, 0, 757 / n, 262 / n, 1), box(body, 640 / n, 757 / n, 1, 1))
    for shoe in ((190, 635, 380, 900), (520, 635, 645, 900)):
        everything = np.minimum(everything, 1 - box(body, *(v / n for v in shoe)) * (body[:, :, :3].mean(axis=2) < 0.5))
    trousers = np.maximum(box(body, 0, 0, 300 / n, 400 / n), box(body, 604 / n, 0, 1, 400 / n))
    opening = inside(body, [(q / n, r / n) for q, r in [(418, 440), (482, 440), (478, 520), (468, 610), (452, 706), (448, 706), (432, 610), (422, 520)]], 2)
    dye(body, np.clip(everything - trousers - opening, 0, 1), (0.075, 0.068, 0.066), 0.80), dye(body, np.minimum(trousers, everything), (0.17, 0.155, 0.145), 0.72)
    dye(body, opening, (0.86, 0.84, 0.79), 0.80)
    for edge in ([(414, 440), (420, 440), (424, 520), (434, 610), (450, 706), (446, 706), (429, 610), (418, 520)], [(480, 440), (486, 440), (482, 520), (471, 610), (454, 706), (450, 706), (466, 610), (476, 520)]):
        lay(body, 0.8 * inside(body, [(q / n, r / n) for q, r in edge], 3), (0.03, 0.028, 0.028))
    # The cap: a band and a lid lie by themselves in the picture of the head.
    band, lid = box(head, 100 / n, 570 / n, 782 / n, 700 / n), inside(head, [((768 + 135 * np.cos(a)) / n, (775 + 135 * np.sin(a)) / n) for a in np.linspace(0, 2 * np.pi, 40)[:-1]])
    grain = 0.9 + 0.2 * np.random.default_rng(3).random(head.shape[:2])
    for part in (band, lid):
        lay(head, part, (0.0, 0.0, 0.0))
        head[:, :, :3] += (part * grain * 0.055)[..., None]
    cap, foot = cap_of(uv, vertex, world)
    high = np.clip((world[cap, 1] - foot) / (world[cap, 1].max() - foot), 0, 1)
    world[cap, 1] = foot + 0.126 * (1 - (1 - high) ** 2.4)
    wall(world, cap, high, 0.1)


def cap_of(uv, vertex, world, n=900):
    """The points of the round cap on the head of Male_Adult_15, and how high its edge is. A few points of the neck lie in the same corner of the picture."""
    x, y = uv[:, 0] * n, (1 - uv[:, 1]) * n
    cap = np.unique(vertex[((x > 100) & (x < 782) & (y > 566) & (y < 700)) | (np.hypot(x - 768, y - 775) < 140)])
    cap = cap[world[cap, 1] > 1.65]
    return cap, world[cap, 1].min()


def wall(world, cap, high, radius):
    """Makes a drum out of a dome: whatever is not in the middle of the lid moves out to the wall."""
    middle = world[cap][:, (0, 2)].mean(axis=0)
    away = world[cap][:, (0, 2)] - middle
    r = np.maximum(np.linalg.norm(away, axis=1), 1e-6)
    wanted = np.where(high < 0.55, r, np.minimum(radius * 0.97, r * 1.28))
    world[cap[:, None], (0, 2)] = middle + away * (wanted / r)[:, None]


def spot(pixels, x, y, rx, ry, soft, n=900):
    """A round place in a picture that fades towards its edge."""
    h, w = pixels.shape[:2]
    v, u = np.mgrid[0:h, 0:w]
    d = np.hypot(((u + 0.5) / w * n - x) / rx, ((h - v - 0.5) / h * n - y) / ry)
    return np.clip((1 - d) / soft, 0, 1)


def phantom(head, body, uv, vertex, world):
    """The Red Death, as the Phantom comes to the masked ball in 1925: a red robe, a hat with a wide brim, and a skull for a face."""
    n = 900
    everything = 1 - np.maximum(box(body, 0, 757 / n, 262 / n, 1), box(body, 640 / n, 757 / n, 1, 1))
    for shoe in ((190, 635, 380, 900), (520, 635, 645, 900)):
        everything = np.minimum(everything, 1 - box(body, *(v / n for v in shoe)) * (body[:, :, :3].mean(axis=2) < 0.5))
    trousers = np.maximum(box(body, 0, 0, 300 / n, 400 / n), box(body, 604 / n, 0, 1, 400 / n))
    dye(body, np.clip(everything - trousers, 0, 1), RED, 0.80), dye(body, np.minimum(trousers, everything), (0.24, 0.022, 0.026), 0.72)
    body[:, :, :3] *= 1 - (box(body, 0, 757 / n, 262 / n, 1) + box(body, 640 / n, 757 / n, 1, 1))[..., None] * np.array((0.12, 0.10, 0.02))

    # No light gets into the folds of the cloak, which is cut from the cloth of the back.
    h, w = body.shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    across, down = ((x + 0.5) / w * n - 335) / 220, ((h - y - 0.5) / h * n - 30) / 350
    a = np.radians(35) + np.clip(across, 0, 1) * np.radians(290)
    valley = np.clip(0.35 - pleats(a), 0, 1.35) / 1.35 * np.clip((down - 0.22) / 0.3, 0, 1) * ((across > 0) & (across < 1) & (down > 0) & (down < 1))
    body[:, :, :3] *= 1 - 0.62 * valley[..., None]

    skin = np.maximum(spot(head, 448, 285, 200, 230, 0.12), box(head, 150 / n, 395 / n, 750 / n, 566 / n))
    grey = head[:, :, :3].mean(axis=2, keepdims=True)
    head[:, :, :3] += (np.array((0.83, 0.79, 0.69)) * np.clip(0.82 + (grey - 0.5) * 0.35, 0.6, 1.05) - head[:, :, :3]) * skin[..., None]
    dark, brown = (0.045, 0.03, 0.028), (0.30, 0.23, 0.17)
    lay(head, 0.75 * np.maximum(spot(head, 338, 388, 34, 74, 0.8), spot(head, 558, 388, 34, 74, 0.8)), brown)  # hollow cheeks
    lay(head, 0.5 * np.maximum(spot(head, 300, 190, 40, 70, 0.9), spot(head, 596, 190, 40, 70, 0.9)), brown)  # temples
    for x in (388, 508):
        lay(head, 0.97 * spot(head, x, 250, 57, 43, 0.42), dark)
    nose = [(448, 276), (420, 322), (434, 334), (448, 322), (462, 334), (476, 322)]
    lay(head, inside(head, [(x / n, y / n) for x, y in nose], 9), dark)
    # Two rows of teeth, wider than a mouth is.
    lay(head, 0.95 * inside(head, [(x / n, y / n) for x, y in [(372, 342), (524, 342), (532, 364), (516, 388), (380, 388), (364, 364)]], 14), (0.80, 0.75, 0.60))
    for x in np.arange(378, 522, 13.0):
        lay(head, 0.9 * inside(head, [((x - 1.4) / n, 345 / n), ((x + 1.4) / n, 345 / n), ((x + 1.4) / n, 386 / n), ((x - 1.4) / n, 386 / n)], 3), dark)
    lay(head, inside(head, [(368 / n, 362 / n), (528 / n, 362 / n), (528 / n, 366.5 / n), (368 / n, 366.5 / n)], 3), dark)
    lay(head, 0.9 * box(head, 0, 455 / n, 1, 566 / n), dark)  # the neck disappears

    for part in (box(head, 100 / n, 570 / n, 782 / n, 700 / n), spot(head, 768, 775, 135, 135, 0.02)):
        lay(head, part, HAT)
    cap, foot = cap_of(uv, vertex, world)
    high = np.clip((world[cap, 1] - foot) / (world[cap, 1].max() - foot), 0, 1)
    world[cap, 1] = foot + 0.11 * (1 - (1 - high) ** 2)
    wall(world, cap, high, 0.092)


RED, HAT = (0.60, 0.035, 0.04), (0.33, 0.02, 0.026)
ALL = {"kian": director, "yusef": haji, "erik": phantom, "julian": evening}
# Corners of the picture of a head, in 900ths, where felt lies on something that had a pattern.
FELT = {"yusef": [(98, 566, 784, 702), (628, 640, 900, 900)], "erik": [(98, 566, 784, 702), (628, 640, 900, 900)]}


def grid(points, uvs, weights, turned=False):
    """A cloth that is a net of points, seen from both sides. `points` is rows x columns x 3."""
    rows, columns = points.shape[:2]
    along, down = np.gradient(points, axis=1), np.gradient(points, axis=0)
    normal = np.cross(along, down).reshape(-1, 3)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    normal *= -1 if turned else 1
    k = np.arange(rows * columns).reshape(rows, columns)
    a, b, c, d = (q.reshape(-1) for q in (k[:-1, :-1], k[:-1, 1:], k[1:, 1:], k[1:, :-1]))
    faces = np.concatenate([np.stack([a, c, b], 1), np.stack([a, d, c], 1)])
    if np.sum(np.cross(points.reshape(-1, 3)[faces[0, 1]] - points.reshape(-1, 3)[faces[0, 0]], points.reshape(-1, 3)[faces[0, 2]] - points.reshape(-1, 3)[faces[0, 0]]) * normal[faces[0, 0]]) < 0:
        faces = faces[:, ::-1]
    flat, count = points.reshape(-1, 3), rows * columns
    return {
        "points": np.concatenate([flat, flat - normal * 0.004]), "normals": np.concatenate([normal, -normal]),
        "uvs": np.concatenate([uvs.reshape(-1, 2)] * 2), "faces": np.concatenate([faces, faces[:, ::-1] + count]), "weights": weights * 2,
    }


def pleats(a):
    """How a cloak falls round a body: -1 in the valley of a fold and 1 on its ridge."""
    return np.sin(13 * a + 0.8 * np.sin(3 * a))


def cloak_and_brim(world):
    """What the Red Death wears over all that: a cloak down to the ground with a collar that stands, and the brim of the hat."""
    n = 900
    rows = [(1.615, 0.150, 0.0), (1.56, 0.122, 0.0), (1.505, 0.096, 0.0), (1.480, 0.165, 0.03), (1.458, 0.230, 0.10), (1.41, 0.280, 0.22), (1.32, 0.312, 0.36), (1.18, 0.338, 0.5),
            (1.02, 0.366, 0.62), (0.86, 0.398, 0.72), (0.70, 0.430, 0.82), (0.54, 0.462, 0.9), (0.38, 0.492, 0.95), (0.22, 0.515, 1.0)]
    columns = 121
    points, uvs, weights = np.zeros((len(rows), columns, 3)), np.zeros((len(rows), columns, 2)), []
    for i, (y, r, low) in enumerate(rows):
        gap = np.radians(np.interp(y, [0.22, 1.2, 1.45, 1.50, 1.62], [40, 30, 32, 40, 74]))
        a = np.linspace(gap, 2 * np.pi - gap, columns)
        folds = 1 + low * (0.075 * pleats(a) + 0.02 * np.sin(29 * a))
        depth = np.interp(y, [0.22, 1.0, 1.44, 1.5, 1.62], [0.86, 0.72, 0.62, 0.95, 0.95])
        points[i, :, 0], points[i, :, 1], points[i, :, 2] = np.sin(a) * r * folds, y + 0.012 * low * np.sin(5 * a), np.cos(a) * r * depth * folds - 0.02 - 0.05 * low
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(335, 555, columns) / n, 1 - (30 + 350 * i / (len(rows) - 1)) / n
        pelvis = float(np.interp(y, [0.3, 1.25], [0.85, 0.0]))
        weights += [{"Bip01 Neck": 0.5, "Bip01 Spine2": 0.5} if y > 1.52 else {"Bip01 Spine2": 1 - pelvis, "Bip01 Pelvis": pelvis}] * columns
    cloak = grid(points, uvs, weights)

    head = world[(world[:, 1] > 1.69) & (world[:, 1] < 1.735) & (np.hypot(world[:, 0], world[:, 2]) > 0.07)]
    middle = (head[:, (0, 2)].min(axis=0) + head[:, (0, 2)].max(axis=0)) / 2
    rings, columns = [0.070, 0.098, 0.125, 0.155, 0.183, 0.205], 49
    points, uvs = np.zeros((len(rings), columns, 3)), np.zeros((len(rings), columns, 2))
    a = np.linspace(0, 2 * np.pi, columns)
    for i, r in enumerate(rings):
        out = i / (len(rings) - 1)
        points[i, :, 0], points[i, :, 2] = middle[0] + np.sin(a) * r, middle[1] + np.cos(a) * r * 1.06
        points[i, :, 1] = 1.735 + 0.022 * np.cos(a) - out * 0.012 + 0.030 * out ** 1.5 * np.sin(a - 0.5) ** 2
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(60, 230, columns) / n, 1 - (90 + 120 * out) / n
    brim = grid(points, uvs, [{"Bip01 Head": 1.0}] * (len(rings) * columns))
    return [cloak, brim]


# Pieces that hang on an actor besides what the model came with.
SEWN = {"erik": cloak_and_brim}
