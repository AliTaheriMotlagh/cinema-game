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


def gown(body):
    """A black dressing gown down to the knees, a white shirt and a dark silk scarf: what the Phantom wears at home."""
    n = 900
    hands = np.maximum(box(body, 0, 757 / n, 262 / n, 1), box(body, 640 / n, 757 / n, 1, 1))
    everything = 1 - hands
    trousers = np.maximum(box(body, 0, 0, 300 / n, 400 / n), box(body, 604 / n, 0, 1, 400 / n))
    opening = inside(body, [(q / n, r / n) for q, r in [(416, 438), (484, 438), (476, 500), (462, 560), (451, 600), (449, 600), (438, 560), (424, 500)]], 2)
    for shoe in ((190, 635, 380, 900), (520, 635, 645, 900)):
        part = box(body, *(v / n for v in shoe)) * (body[:, :, :3].mean(axis=2) < 0.5)
        everything = np.minimum(everything, 1 - part)
        lay(body, 0.86 * part * (1 - hands), (0.03, 0.028, 0.028))
    dye(body, np.clip(everything - trousers - opening, 0, 1), (0.062, 0.056, 0.060), 0.80), dye(body, np.minimum(trousers, everything), (0.045, 0.042, 0.045), 0.72)
    dye(body, opening, (0.84, 0.82, 0.77), 0.80)
    # The lapels are silk, and a shade lighter than the gown.
    for lapel in ([(396, 438), (418, 438), (426, 500), (440, 560), (450, 604), (446, 640), (424, 560), (404, 500)], [(504, 438), (482, 438), (474, 500), (460, 560), (450, 604), (454, 640), (476, 560), (496, 500)]):
        lay(body, 0.8 * inside(body, [(q / n, r / n) for q, r in lapel], 3), (0.115, 0.10, 0.108))
    scarf = [(428, 438), (472, 438), (466, 470), (470, 540), (450, 566), (430, 540), (434, 470)]
    lay(body, inside(body, [(q / n, r / n) for q, r in scarf], 3), (0.075, 0.062, 0.07))
    # Hands that have not seen the sun for years.
    grey = body[:, :, :3].mean(axis=2, keepdims=True)
    body[:, :, :3] += (np.array((0.74, 0.66, 0.58)) * np.clip(grey / 0.5, 0.35, 1.2) - body[:, :, :3]) * (0.72 * hands * (body[:, :, :3].mean(axis=2) > 0.12))[..., None]


def pale(head, tone, strength=1.0):
    """Skin without a beard and without brows, in one tone. The ears and the neck keep their shape."""
    n = 900
    grey = head[:, :, :3].mean(axis=2, keepdims=True)
    face = np.maximum(spot(head, 448, 290, 190, 226, 0.10), spot(head, 448, 410, 176, 130, 0.14))
    neck = np.clip(np.maximum(box(head, 0, 380 / n, 1, 585 / n), np.maximum(box(head, 190 / n, 280 / n, 262 / n, 400 / n), box(head, 632 / n, 280 / n, 706 / n, 400 / n))) - face, 0, 1)
    lay(head, strength * face, tone)
    warm = (head[:, :, 0] > head[:, :, 2] * 1.12) & (head[:, :, :3].mean(axis=2) > 0.16)
    head[:, :, :3] += (np.array(tone) * np.clip(0.55 + grey * 0.9, 0.4, 1.08) - head[:, :, :3]) * (strength * neck * np.where(warm, 1, 0.35))[..., None]
    grain = np.random.default_rng(5).normal(0, 1, head.shape[:2])
    head[:, :, :3] *= 1 + 0.012 * grain[..., None] * face[..., None]
    return face


def crown(head, uv, vertex, world, rise, wide, colour, hair=None):
    """The round cap of this model as a dome: how high it is, how much wider than a head, and what it is made of."""
    n = 900
    grain = 0.9 + 0.2 * np.random.default_rng(3).random(head.shape[:2])
    for part in (box(head, 100 / n, 570 / n, 782 / n, 700 / n), inside(head, [((768 + 135 * np.cos(a)) / n, (775 + 135 * np.sin(a)) / n) for a in np.linspace(0, 2 * np.pi, 40)[:-1]])):
        lay(head, part, (0.0, 0.0, 0.0))
        head[:, :, :3] += (part * grain)[..., None] * np.array(colour)
    cap, _ = cap_of(uv, vertex, world)
    middle = (world[cap][:, (0, 2)].min(axis=0) + world[cap][:, (0, 2)].max(axis=0)) / 2
    away = world[cap][:, (0, 2)] - middle
    far, turn = np.maximum(np.linalg.norm(away, axis=1), 1e-6), np.arctan2(away[:, 0], away[:, 1])

    def beside(a, what):
        """The rim of the cap in one direction: how far out it is, and how high."""
        return np.array([what(np.abs(np.angle(np.exp(1j * (turn - t)))) < 0.35) for t in a])

    if hair:
        # Thin hair hangs round the back of it, in strands, and lets the skin through further up.
        corner = np.isin(vertex, cap)
        at, back = uv[corner], (middle[1] - world[vertex[corner], 2]) / 0.1
        wall = np.hypot(at[:, 0] - 768 / n, at[:, 1] - 1 + 775 / n) > 140 / n
        round_about = lambda u: np.stack([np.ones_like(u)] + [f(k * (u * n - 100) / 682 * 2 * np.pi) for k in (1, 2) for f in (np.cos, np.sin)], axis=-1)
        strip = np.linalg.lstsq(round_about(at[wall, 0]), back[wall], rcond=None)[0]
        v, u = np.mgrid[0:head.shape[0], 0:head.shape[1]]
        u, v = (u + 0.5) / head.shape[1], 1 - (v + 0.5) / head.shape[0]
        lid = np.linalg.lstsq(np.c_[at[~wall], np.ones((~wall).sum())], back[~wall], rcond=None)[0]
        low, high = at[wall, 1].min(), at[wall, 1].max()
        rising = np.clip((v - low) / (high - low), 0, 1)
        strands = np.random.default_rng(5).random(1400)
        for part, far_back, up, line in (
            (box(head, 100 / n, 570 / n, 782 / n, 700 / n), round_about(u) @ strip, rising * 0.5 - 0.8, u * 1300),
            (inside(head, [((768 + 135 * np.cos(a)) / n, (775 + 135 * np.sin(a)) / n) for a in np.linspace(0, 2 * np.pi, 40)[:-1]]), lid[0] * u + lid[1] * v + lid[2], 0.35, np.arctan2(v - at[~wall, 1].mean(), u - at[~wall, 0].mean()) * 200),
        ):
            much = part * np.clip((far_back - 0.15 - up + 0.3 * (strands[line.astype(int) % 1400] - 0.5)) * 4, 0, 1) * 0.92
            head[:, :, :3] = head[:, :, :3] * (1 - much[..., None]) + much[..., None] * np.array(hair)
    edge, foot = beside(turn, lambda k: far[k].max()), beside(turn, lambda k: world[cap[k], 1].min())
    top = float(foot.mean()) + rise
    # From the rim up the wall, and then over the lid to its middle: one way, laid on the arch of a skull.
    way = np.clip((np.minimum(world[cap, 1] - foot, 0.05) + np.maximum(edge - far, 0)) / (0.05 + edge), 0, 1) * np.pi / 2
    # The forehead went on under the cap. It has to stay under what is there now.
    below = np.setdiff1d(np.unique(vertex), cap)
    out = world[below][:, (0, 2)] - middle
    r, t = np.linalg.norm(out, axis=1), np.arctan2(out[:, 0], out[:, 1])
    low, rim = beside(t, lambda k: world[cap[k], 1].min()), beside(t, lambda k: far[k].max())
    room = rim * wide * np.cos(np.arcsin(np.clip((world[below, 1] - low) / (top - low), 0, 0.98))) ** 0.62 - 0.004
    under = (world[below, 1] > low + 0.002) & (r > 0.02)
    world[below[under][:, None], (0, 2)] = (middle + out * np.minimum(1, room / np.maximum(r, 1e-6))[:, None])[under]
    world[cap[:, None], (0, 2)] = middle + away * (edge * wide * np.cos(way) ** 0.62 / far)[:, None]
    world[cap, 1] = foot + (top - foot) * np.sin(way)


# Where the mask of papier-mache lies in the picture of the head: a place that the model leaves empty.
MASK = (345, 716, 625, 896)


def masked(head, body, uv, vertex, world):
    """The Phantom at his organ (1925): a dressing gown, a black cap, and a mask that somebody has painted with a gentle face."""
    n = 900
    gown(body)
    pale(head, (0.66, 0.55, 0.46))
    lay(head, 0.97 * spot(head, 448, 306, 138, 158, 0.10), (0.10, 0.08, 0.075))  # behind the mask it is dark
    crown(head, uv, vertex, world, 0.080, 1.0, (0.045, 0.042, 0.046))
    x0, y0, x1, y1 = MASK
    lay(head, box(head, x0 / n, y0 / n, x1 / n, y1 / n), (0.80, 0.735, 0.655))

    def at(u, v):
        return (x0 + u * (x1 - x0), y0 + v * (y1 - y0))

    for side in (-1, 1):
        brow = [at(0.5 + side * u, v) for u, v in ((0.10, 0.255), (0.19, 0.222), (0.30, 0.255), (0.19, 0.238))]
        lay(head, 0.62 * inside(head, [(x / n, y / n) for x, y in brow], 7), (0.30, 0.22, 0.18))
        lay(head, 0.30 * spot(head, *at(0.5 + side * 0.25, 0.51), 34, 20, 0.9), (0.78, 0.50, 0.43))  # a little red on the cheeks
        lay(head, 0.55 * spot(head, *at(0.5 + side * 0.035, 0.575), 5.5, 3.2, 0.5), (0.25, 0.16, 0.13))
        lay(head, 0.35 * (spot(head, *at(0.5 + side * 0.195, 0.325), 36, 15, 0.7)), (0.45, 0.35, 0.29))
    upper = [at(u, v) for u, v in ((0.395, 0.700), (0.465, 0.673), (0.5, 0.682), (0.535, 0.673), (0.605, 0.700), (0.5, 0.710))]
    lower = [at(u, v) for u, v in ((0.395, 0.700), (0.5, 0.710), (0.605, 0.700), (0.545, 0.742), (0.455, 0.742))]
    for lip, red in ((upper, (0.50, 0.24, 0.21)), (lower, (0.58, 0.31, 0.27))):
        lay(head, 0.8 * inside(head, [(x / n, y / n) for x, y in lip], 6), red)


def unmasked(head, body, uv, vertex, world):
    """What is under it: a skull with skin on it, a nose that is hardly there, and teeth that the lips no longer hide."""
    n = 900
    gown(body)
    face = pale(head, (0.64, 0.56, 0.47))
    dark, brown, bone = (0.035, 0.024, 0.022), (0.22, 0.155, 0.12), (0.72, 0.64, 0.53)
    for side in (-1, 1):
        lay(head, 0.80 * spot(head, 448 + side * 60, 246, 66, 52, 0.75), dark)     # the sockets
        lay(head, 0.62 * spot(head, 448 + side * 104, 366, 34, 84, 0.9), brown)    # hollow cheeks
        lay(head, 0.45 * spot(head, 448 + side * 150, 196, 34, 74, 0.9), brown)    # temples
        lay(head, 0.45 * spot(head, 448 + side * 92, 300, 46, 17, 0.9), bone)      # cheekbones
        lay(head, 0.94 * spot(head, 448 + side * 13, 318, 10.5, 15, 0.45), dark)   # nostrils, seen from before
        fold = [(448 + side * u, v) for u, v in ((34, 322), (60, 352), (74, 398), (66, 400), (52, 358), (28, 330))]
        lay(head, 0.5 * inside(head, [(x / n, y / n) for x, y in fold], 10), brown)
    for v, wide in ((150, 78), (168, 92), (186, 84)):  # a forehead that has thought for a long time
        line = [(448 - wide, v + 5), (448, v), (448 + wide, v + 5), (448, v + 2.6)]
        lay(head, 0.34 * inside(head, [(x / n, y / n) for x, y in line], 5), brown)
    # The lips are drawn back, and both rows of teeth stand between them.
    mouth = [(390, 356), (420, 346), (448, 349), (476, 346), (506, 356), (512, 368), (492, 384), (448, 390), (404, 384), (384, 368)]
    lay(head, 0.97 * inside(head, [(x / n, y / n) for x, y in mouth], 6), dark)
    rng = np.random.default_rng(8)
    for top, bottom, count, half in ((352, 366, 10, 49), (370, 381, 9, 40)):
        edges = np.linspace(448 - half, 448 + half, count + 1)
        for a, b in zip(edges[:-1], edges[1:]):
            long = rng.uniform(-1.8, 1.8)
            tooth = [(a + 0.8, top), (b - 0.8, top), (b - 1.2, bottom + long), (a + 1.2, bottom + long)]
            lay(head, 0.9 * inside(head, [(x / n, y / n) for x, y in tooth], 3.5), np.array((0.70, 0.62, 0.45)) * rng.uniform(0.72, 1.0))
    # No cap. The same form is a bald head now, with the hair beginning where the cap ended.
    crown(head, uv, vertex, world, 0.066, 0.955, (0.64, 0.56, 0.47), hair=(0.055, 0.047, 0.042))
    h, w = head.shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    u, v = (x + 0.5) / w * n, (h - y - 0.5) / h * n
    strands = np.clip(0.5 + 0.5 * np.sin(u * 1.9 + 3 * np.sin(u * 0.13)) + 0.3 * np.sin(u * 5.3), 0, 1)
    away = np.clip(np.abs(u - 441) / 110 - 0.55, 0, 1)
    edge = np.clip((v - (700 - 74 * away - 26 * strands * away)) / 14, 0, 1) * (v < 702) * (u > 98) * (u < 784)
    lay(head, 0.92 * edge * np.clip(away * 3, 0, 1), (0.055, 0.045, 0.042))
    # The skin over the skull (`scalp`): bare from the forehead to behind the crown, and then a few long strands.
    x0, y0, x1, y1 = MASK
    lay(head, box(head, (x0 - 3) / n, (y0 - 3) / n, (x1 + 3) / n, (y1 + 3) / n), (0.64, 0.56, 0.47))
    across, along = np.clip((u - x0) / (x1 - x0), 0, 1), np.clip((v - y0) / (y1 - y0), 0, 1)
    behind = -np.cos((across - 0.5) * 2 * np.pi) * np.cos(np.radians(10 + 80 * along))
    strand = np.random.default_rng(11).random(1400)
    strand = (strand + np.roll(strand, 1)) / 2
    much = np.clip((behind + 0.30 + 0.30 * np.clip(1 - along / 0.16, 0, 1) - 0.62 * along + 0.42 * (strand[(across * 760).astype(int) % 1400] - 0.5)) * 3.2, 0, 1) * 0.94
    lay(head, much * (u > x0 - 3) * (u < x1 + 3) * (v > y0 - 3) * (v < y1 + 3), (0.055, 0.047, 0.042))

    # The form under the paint: the tip of the nose drawn up, and the cheeks fallen in.
    at = {k: (1 - v) * n for k, v in zip(vertex, uv[:, 1])}
    column = {k: u * n for k, u in zip(vertex, uv[:, 0])}
    for k in at:
        a, b = column[k], at[k]
        if b > 566 or not 250 < a < 650:
            continue
        tip = np.exp(-(((a - 448) / 20) ** 2 + ((b - 312) / 18) ** 2))
        world[k, 1] += 0.0075 * tip
        world[k, 2] -= 0.0055 * tip
        hollow = sum(np.exp(-(((a - 448 - s * 104) / 34) ** 2 + ((b - 366) / 52) ** 2)) for s in (-1, 1))
        world[k, 0] -= np.sign(world[k, 0]) * 0.0065 * hollow
        world[k, 2] -= 0.003 * hollow


def papier_mache(world, _=None):
    """A mask that lies three millimetres before the face, from the forehead to the chin, with two holes for the eyes."""
    front = world[(world[:, 1] > 1.50) & (world[:, 1] < 1.742) & (world[:, 2] > -0.01) & (np.abs(world[:, 0]) < 0.10)]
    middle = np.array([0.0, 1.640, float(front[:, 2].max()) - 0.105])
    rows, columns = 33, 35
    way = front - middle
    reach = np.linalg.norm(way, axis=1)
    way = way / reach[:, None]
    u, v = np.meshgrid(np.linspace(0, 1, columns), np.linspace(0, 1, rows))
    hole = np.full((rows, columns), 9.0)
    for side in (-1, 1):
        # The points beside the edge of a hole move onto it, so that the hole is round.
        du, dv = (u - 0.5 - side * EYE[0]) / EYE[2], (v - EYE[1]) / EYE[3]
        q = np.maximum(np.hypot(du, dv), 1e-6)
        step = np.hypot(du / q / (columns - 1) / EYE[2], dv / q / (rows - 1) / EYE[3])
        q = np.where(np.abs(q - 1) < 0.52 * step, 1, q)
        k, old = np.minimum(q, 9), np.maximum(np.hypot(du, dv), 1e-6)
        u, v = np.where(k == 1, 0.5 + side * EYE[0] + du / old * EYE[2], u), np.where(k == 1, EYE[1] + dv / old * EYE[3], v)
        hole = np.minimum(hole, k)
    up = np.radians(53 - 100 * v)
    wide = np.radians(66) * (1 - 0.42 * np.abs(2 * v - 0.86) ** 2.6)
    turn = (2 * u - 1) * wide
    ways = np.stack([np.sin(turn) * np.cos(up), np.sin(up), np.cos(turn) * np.cos(up)], axis=2)
    form = np.zeros((rows, columns))
    for i in range(rows):
        for j in range(columns):
            # Only what lies outside counts: there is a whole mouth behind the lips.
            angle = np.arccos(np.clip(way @ ways[i, j], -1, 1))
            form[i, j] = reach[np.argsort(angle)[:6]].max()
    # A mask is smoother than a face, and nowhere does the face come through it.
    def around(f):
        q = np.pad(f, 1, mode="edge")
        return np.stack([q[a:a + rows, b:b + columns] for a in range(3) for b in range(3)])
    skin = form
    form = around(form).max(axis=0)
    for _ in range(4):
        form = np.maximum(around(form).mean(axis=0), skin + 0.002)
    points = middle + ways * (form + 0.003)[..., None]
    x0, y0, x1, y1 = MASK
    uvs = np.stack([(x0 + u * (x1 - x0)) / 900, 1 - (y0 + v * (y1 - y0)) / 900], axis=2)
    piece = grid(points, uvs, [{"Bip01 Head": 1.0}] * (rows * columns))
    half = rows * columns  # nobody looks into it
    piece = {"points": piece["points"][:half], "normals": piece["normals"][:half], "uvs": piece["uvs"][:half], "faces": piece["faces"][(piece["faces"] < half).all(axis=1)], "weights": piece["weights"][:half]}
    piece["faces"] = piece["faces"][hole.ravel()[piece["faces"]].min(axis=1) > 0.999]
    piece["picture"] = "head"
    return [outward(piece, middle)]


# The head of an old man has no edge where a cap began. This lies over it, from under the skin of the forehead to the crown.
SCALP = [0, 2, 4, 6, 8.5, 11, 13.5, 16, 19, 22, 26, 30, 35, 40, 46, 52, 58, 64, 70, 76, 82, 87, 90]


def scalp(world, faces):
    """One skin over forehead and skull: it comes out of the forehead so slowly that nobody sees where."""
    high = world[:, 1].max()
    top = world[(world[:, 1] > high - 0.09) & (np.hypot(world[:, 0], world[:, 2]) < 0.16)]
    middle = np.array([0.0, high - 0.105, (top[:, 2].min() + top[:, 2].max()) / 2])
    near = faces[(world[faces][:, :, 1] > high - 0.16).all(axis=1)]
    a, ab, ac = world[near[:, 0]], world[near[:, 1]] - world[near[:, 0]], world[near[:, 2]] - world[near[:, 0]]

    def reach(way):
        """How far it is from the middle of the head to its outermost skin."""
        p = np.cross(way, ac)
        d = np.einsum("ij,ij->i", ab, p)
        d = np.where(np.abs(d) < 1e-12, 1e-12, d)
        s = middle - a
        u = np.einsum("ij,ij->i", s, p) / d
        q = np.cross(s, ab)
        v, t = q @ way / d, np.einsum("ij,ij->i", ac, q) / d
        hit = (u > -1e-4) & (v > -1e-4) & (u + v < 1.0001) & (t > 0.02)
        return t[hit].max() if hit.any() else np.nan

    around = np.linspace(-np.pi, np.pi, 73)
    # In front it begins high on the forehead, behind it goes down to where the hair is thick.
    first = np.radians(np.interp(np.abs(around), np.radians([0, 50, 90, 130, 180]), SCALP_FOOT))
    share = np.array(SCALP) / 90
    up = first[None, :] + (np.pi / 2 - first)[None, :] * share[:, None]
    ways = np.stack([np.sin(around) * np.cos(up), np.sin(up), np.cos(around) * np.cos(up)], axis=2)
    skin = np.array([[reach(w) for w in row] for row in ways])
    for row in skin:
        gone = np.isnan(row)
        row[gone] = np.interp(around[gone], around[~gone], row[~gone])
    form = skin.copy()
    for _ in range(60):
        wide = np.concatenate([form[:, -2:-1], form, form[:, 1:2]], axis=1)
        form[1:-1] = 0.3 * (form[:-2] + form[2:]) + 0.1 * (wide[1:-1, :-2] + wide[1:-1, 2:]) + 0.2 * form[1:-1]
        form[-1] = form[-2].mean()
        # It may lie higher than the skin and never lower, but for its edge.
        form = np.maximum(form, skin + np.minimum(0.0012, 0.0002 * np.arange(len(skin)))[:, None])
        form[0], form[1], form[2] = skin[0] - 0.0024, skin[1] - 0.0010, skin[2] + 0.0001
    points = middle + ways * form[..., None]
    x0, y0, x1, y1 = MASK
    u, v = np.meshgrid(np.linspace(0, 1, len(around)), share)
    uvs = np.stack([(x0 + 2 + u * (x1 - x0 - 4)) / 900, 1 - (y0 + 2 + v * (y1 - y0 - 4)) / 900], axis=2)
    piece = grid(points, uvs, [{"Bip01 Head": 1.0}] * points[:, :, 0].size)
    half = points[:, :, 0].size
    piece = {"points": piece["points"][:half], "normals": piece["normals"][:half], "uvs": piece["uvs"][:half], "faces": piece["faces"][(piece["faces"] < half).all(axis=1)], "weights": piece["weights"][:half]}
    outward(piece, middle)
    rows = piece["normals"].reshape(points.shape)
    rows[-1] = (0, 1, 0)
    rows[:, 0] = rows[:, -1] = rows[:, 0] + rows[:, -1]
    rows /= np.linalg.norm(rows, axis=2, keepdims=True)
    piece["normals"], piece["picture"] = rows.reshape(-1, 3), "head"
    return [piece]


# How many degrees above the middle of the head it begins: in front, half aside, at the side, and behind.
SCALP_FOOT = (20, 19, 9, -4, -13)


def turn(world, normal, vertex, triangles, moved):
    """Whatever a costume has given another form takes the light as that form does."""
    corners = vertex[triangles]
    flat = np.cross(world[corners[:, 1]] - world[corners[:, 0]], world[corners[:, 2]] - world[corners[:, 0]])
    smooth = np.zeros_like(world)
    for k in range(3):
        np.add.at(smooth, corners[:, k], flat)
    smooth /= np.maximum(np.linalg.norm(smooth, axis=1, keepdims=True), 1e-12)
    smooth *= np.sign((smooth[vertex] * normal).sum()) or 1
    normal[moved[vertex]] = smooth[vertex][moved[vertex]]


# Where the holes for the eyes are in it, and how large: two of them, as wide as an eye.
EYE = (0.195, 0.325, 0.095, 0.046)


RED, HAT = (0.60, 0.035, 0.04), (0.33, 0.02, 0.026)
ALL = {"kian": director, "yusef": haji, "erik": phantom, "julian": evening, "anton": masked, "bare": unmasked}
# Corners of the picture of a head, in 900ths, where felt lies on something that had a pattern.
FELT = {"yusef": [(98, 566, 784, 702), (628, 640, 900, 900)], "erik": [(98, 566, 784, 702), (628, 640, 900, 900)], "anton": [(98, 566, 784, 702), (628, 640, 900, 900), MASK], "bare": [(98, 566, 784, 702), (628, 640, 900, 900), MASK]}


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


def outward(piece, middle):
    """The light falls on what looks away from the middle of the head."""
    if np.einsum("ij,ij->i", piece["normals"], piece["points"] - middle).mean() < 0:
        piece["normals"], piece["faces"] = -piece["normals"], piece["faces"][:, ::-1]
    return piece


def pleats(a):
    """How a cloak falls round a body: -1 in the valley of a fold and 1 on its ridge."""
    return np.sin(13 * a + 0.8 * np.sin(3 * a))


def cloak_and_brim(world, _=None):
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
SEWN = {"erik": cloak_and_brim, "anton": papier_mache, "bare": scalp}
# Whoever is the same person in another state wears the same clothes, and needs no pictures of their own for them.
CLOTHES = {"bare": "anton"}
