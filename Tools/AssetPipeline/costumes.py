"""Clothes for the people of real films, painted and tailored on what an actor's model came with.

A costume gets the pictures of head and body (bottom row first, as Blender reads them), the corners of the model with their
place in the picture, and the points of the model. It changes them in place. Places are fractions of the picture, from its
top left corner, the way one sees it in a picture viewer. What a model has not got at all is sewn: see SEWN.
"""
import math

import numpy as np


def inside(pixels, points, soft=1.5):
    """How much of every pixel lies within an outline, with an edge that is `soft` pixels wide."""
    h, w = pixels.shape[:2]
    p, out = np.asarray(points, float) * (w, h), np.zeros((h, w))
    # Only as much of the picture as the outline can reach.
    (x0, y0), (x1, y1) = np.floor(p.min(axis=0) - soft - 1).astype(int), np.ceil(p.max(axis=0) + soft + 1).astype(int)
    x0, x1, r0, r1 = max(0, x0), min(w, x1), max(0, h - y1), min(h, h - y0)
    if x0 >= x1 or r0 >= r1:
        return out
    y, x = np.mgrid[r0:r1, x0:x1]
    x, y = (x + 0.5), (h - y - 0.5)
    odd, near = np.zeros(x.shape, bool), np.full(x.shape, 1e9)
    for (ax, ay), (bx, by) in zip(p, np.roll(p, -1, axis=0)):
        if ay != by:
            odd ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay) + ax)
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
        near = np.minimum(near, np.hypot(x - ax - t * dx, y - ay - t * dy))
    out[r0:r1, x0:x1] = np.clip(0.5 + np.where(odd, near, -near) / soft, 0, 1)
    return out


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


def papier_mache(world, *_):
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


def scalp(world, faces, _=None):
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


def grid(points, uvs, weights, turned=False, thick=0.004):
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
        "points": np.concatenate([flat, flat - normal * thick]), "normals": np.concatenate([normal, -normal]),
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


def cloak_and_brim(world, *_):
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


# Small things have their colours in a corner of the picture of the head that the model leaves empty: where each of them lies, in 900ths.
WAX, IRON, FLAME, GOLD, RIBBON, SILK, STRAW = ((340 + 80 * k, 660, 400 + 80 * k, 740) for k in range(7))


def swatches(head, colours):
    """Paints those corners, a little beyond their edge, so that the smaller copies of the picture keep their colour too."""
    n = 900
    for (x0, y0, x1, y1), colour in colours.items():
        lay(head, box(head, (x0 - 8) / n, (y0 - 8) / n, (x1 + 8) / n, (y1 + 8) / n), colour)


def white_waistcoat(body):
    """Evening dress: the suit is black, and where it is open there is a waistcoat of white pique over a starched shirt."""
    n = 900
    light = body[:, :, :3].mean(axis=2)
    cloth = np.clip((0.26 - light) / 0.06, 0, 1)
    body[:, :, :3] *= (1 - 0.55 * cloth)[..., None]
    shirt = inside(body, [(a / n, b / n) for a, b in ((398, 405), (420, 398), (480, 398), (502, 405), (502, 470), (480, 520), (452, 560), (420, 520), (398, 470))], 3)
    dye(body, shirt * np.clip((light - 0.25) / 0.1, 0, 1), (0.86, 0.85, 0.82), 0.62)
    cuffs = np.clip((light - 0.30) / 0.08, 0, 1) * (box(body, 250 / n, 110 / n, 340 / n, 275 / n) + box(body, 560 / n, 110 / n, 650 / n, 275 / n) + box(body, 270 / n, 345 / n, 352 / n, 500 / n) + box(body, 548 / n, 345 / n, 632 / n, 500 / n))
    dye(body, np.clip(cuffs, 0, 1), (0.84, 0.83, 0.80), 0.62)
    front = [(a / n, b / n) for a, b in ((430, 497), (450, 556), (470, 497), (494, 492), (501, 560), (500, 628), (482, 654), (466, 640), (451, 662), (436, 640), (420, 654), (402, 628), (400, 560), (407, 492))]
    white = inside(body, front, 3)
    h, w = body.shape[:2]
    bv, bu = np.mgrid[0:h, 0:w]
    bx, by = (bu + 0.5) / w * n, (h - bv - 0.5) / h * n
    pique = 0.84 + 0.05 * np.sin(bx * 2.6) * np.sin(by * 2.6)
    round_it = 1 - 0.30 * np.clip(np.abs(bx - 450) / 52, 0, 1) ** 3
    lay(body, white, (0, 0, 0))
    body[:, :, :3] += (white * pique * round_it)[..., None] * np.array((1.0, 0.985, 0.95))
    for edge in (lambda: np.abs(bx - 450), ):
        body[:, :, :3] *= (1 - 0.35 * white * np.clip(1 - edge() / 1.3, 0, 1) * (by > 556))[..., None]
    for k in range(4):
        body[:, :, :3] *= (1 - 0.45 * np.clip(np.hypot(bx - 456, by - 574 - 21 * k) < 3.4, 0, 1) * (np.hypot(bx - 455.4, by - 573.4 - 21 * k) > 2.2))[..., None]


def count(head, body, uv, vertex, world):
    """Count Dracula (1931): evening dress with a white waistcoat, black hair that is combed back from a point over the forehead, and a pale face."""
    n = 900
    v, u = np.mgrid[0:head.shape[0], 0:head.shape[1]]
    x, y = (u + 0.5) / head.shape[1] * n, (head.shape[0] - v - 0.5) / head.shape[0] * n
    light = head[:, :, :3].mean(axis=2)
    warm = np.clip((head[:, :, 0] - head[:, :, 2] * 1.18) / 0.06, 0, 1) * np.clip((light - 0.30) / 0.15, 0, 1)
    below = np.clip((y - 90) / 20, 0, 1) * np.clip((610 - y) / 10, 0, 1)
    # Less blood in the skin, and shadows under the cheekbones and round the eyes.
    grey = head[:, :, :3] @ np.array((0.3, 0.55, 0.15))
    for c, tone in enumerate((1.05, 0.99, 0.93)):
        head[:, :, c] += (grey * tone - head[:, :, c]) * 0.55 * below * warm
    lips = np.maximum(spot(head, 448, 372, 46, 20, 0.5), 0)
    lay(head, 0.45 * lips, (0.34, 0.11, 0.11))
    for side in (-1, 1):
        head[:, :, :3] *= (1 - 0.20 * spot(head, 448 + side * 108, 352, 46, 66, 0.9) - 0.16 * spot(head, 448 + side * 62, 268, 48, 20, 0.9))[..., None]
        brow = [(448 + side * a, b) for a, b in ((26, 240), (60, 222), (108, 219), (124, 231), (104, 228), (60, 235))]
        lay(head, 0.75 * inside(head, [(a / n, b / n) for a, b in brow], 9), (0.045, 0.032, 0.028))
    # The hair: everything that was dark up there, and the point over the forehead. Every strand runs back from it.
    hair = np.clip((0.34 - light) / 0.10, 0, 1) * np.clip((330 - y) / 12, 0, 1)
    point = inside(head, [(a / n, b / n) for a, b in ((330, 100), (372, 106), (408, 116), (432, 130), (448, 143), (464, 130), (488, 116), (524, 106), (566, 100), (566, 60), (330, 60))], 12)
    hair = np.maximum(hair, point)
    strands = np.random.default_rng(31).random(4000)
    way = np.where(np.abs(x - 448) < 150, x * 2.1, x * 1.1 + y * 1.5)
    line = (way * 2.2).astype(int) % 4000
    shade = 0.55 * strands[line] + 0.45 * strands[(way * 0.55).astype(int) % 4000]
    lay(head, hair, (0, 0, 0))
    head[:, :, :3] += (hair * (0.016 + 0.040 * shade ** 2))[..., None] * np.array((1.0, 0.93, 0.9))

    white_waistcoat(body)
    swatches(head, {WAX: (0.80, 0.74, 0.60), IRON: (0.045, 0.042, 0.04), GOLD: (0.78, 0.60, 0.30), RIBBON: (0.10, 0.014, 0.018), SILK: (0.88, 0.87, 0.84), FLAME: (1.0, 0.72, 0.34)})


def traveller(head, body, uv, vertex, world):
    """Renfield (1931): a dark tie with slanting stripes instead of the red one, and a hat of light felt in his hand."""
    n = 900
    h, w = body.shape[:2]
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * n, (h - v - 0.5) / h * n
    red = np.clip((body[:, :, 0] - body[:, :, 2] * 1.6 - 0.05) / 0.08, 0, 1) * (y > 755) * (x > 300) * (x < 560)
    folds = body[:, :, :3].mean(axis=2) / 0.30
    stripe = np.clip((np.sin((x * 0.8 + y) * 0.42) - 0.25) * 4, 0, 1)
    colour = np.array((0.055, 0.05, 0.075))[None, None] * (1 - stripe[..., None]) + np.array((0.50, 0.46, 0.40))[None, None] * stripe[..., None]
    body[:, :, :3] += (colour * np.clip(folds, 0.4, 1.3)[..., None] - body[:, :, :3]) * red[..., None]
    swatches(head, {STRAW: (0.60, 0.55, 0.46), RIBBON: (0.02, 0.018, 0.02)})


def blurred(pixels, reach):
    """The colours of a picture without what is smaller than `reach` pixels."""
    out = pixels[:, :, :3].astype(float)
    for axis in (0, 1, 0, 1):
        sums = np.cumsum(np.concatenate([np.take(out, [0] * (reach + 1), axis=axis), out, np.take(out, [-1] * reach, axis=axis)], axis=axis), axis=axis)
        k = 2 * reach + 1
        out = (np.take(sums, range(k, sums.shape[axis]), axis=axis) - np.take(sums, range(sums.shape[axis] - k), axis=axis)) / k
    return out


def maker(head, body, uv, vertex, world):
    """Henry Frankenstein (1931): a white coat over dark trousers, and a smooth, pale face that has not slept."""
    n = 900
    h, w = head.shape[:2]
    # The beard goes: skin from the forehead comes to the chin, in the shade that the chin is in.
    k, up = w / n, 252
    rows, columns = slice(int(h - 470 * k), int(h - 392 * k)), slice(int(340 * k), int(560 * k))
    higher = slice(rows.start + int(up * k), rows.stop + int(up * k))
    chin = head.copy()
    chin[rows, columns, :3] = head[higher, columns, :3][::-1] * np.array((0.80, 0.79, 0.80))
    beard = inside(head, [(a / n, b / n) for a, b in ((345, 428), (375, 418), (420, 405), (448, 417), (470, 405), (512, 418), (552, 430), (548, 452), (450, 458), (352, 452))], 16)
    lay_over = lambda amount, what: head.__setitem__((slice(None), slice(None), slice(0, 3)), head[:, :, :3] + (what[:, :, :3] - head[:, :, :3]) * amount[..., None])
    lay_over(beard, chin)
    # What was left of it on the cheeks and the neck is shaved.
    jaw = inside(head, [(a / n, b / n) for a, b in ((262, 335), (380, 345), (400, 322), (495, 322), (515, 345), (610, 350), (640, 420), (560, 500), (450, 520), (330, 500), (245, 420))], 22)
    lips = spot(head, 449, 364, 50, 20, 0.35)
    smooth = blurred(head, 9)
    shaved = jaw * (1 - lips)
    lay_over(0.82 * shaved, smooth)
    lay_over(0.45 * shaved, np.broadcast_to(np.array((0.66, 0.50, 0.41)), head[:, :, :3].shape))
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * n, (h - v - 0.5) / h * n
    light = head[:, :, :3].mean(axis=2)
    warm = np.clip((head[:, :, 0] - head[:, :, 2] * 1.18) / 0.06, 0, 1) * np.clip((light - 0.30) / 0.15, 0, 1) * np.clip((640 - y) / 10, 0, 1)
    grey = head[:, :, :3] @ np.array((0.3, 0.55, 0.15))
    for c, tone in enumerate((1.10, 1.0, 0.90)):
        head[:, :, c] += (grey * tone - head[:, :, c]) * 0.35 * warm
    for side in (-1, 1):
        head[:, :, :3] *= (1 - 0.22 * spot(head, 449 + side * 62, 272, 44, 17, 0.9) - 0.12 * spot(head, 449 + side * 105, 345, 44, 60, 0.9))[..., None]

    # Dark trousers and black shoes under the coat, and no pen in its pocket.
    h, w = body.shape[:2]
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * n, (h - v - 0.5) / h * n
    legs = np.clip(box(body, 0, 0, 262 / n, 388 / n) + box(body, 637 / n, 0, 1, 388 / n), 0, 1)
    dye(body, legs, (0.10, 0.095, 0.09), 0.80)
    shoes = np.clip(box(body, 190 / n, 750 / n, 310 / n, 1) + box(body, 592 / n, 750 / n, 711 / n, 1) + box(body, 310 / n, 797 / n, 346 / n, 1) + box(body, 554 / n, 797 / n, 592 / n, 1), 0, 1) * np.clip((body[:, :, 2] * 1.12 - body[:, :, 0]) / 0.05 + 0.5, 0, 1)
    dye(body, shoes, (0.035, 0.03, 0.028), 0.78)
    pen = box(body, 534 / n, 514 / n, 545 / n, 541 / n)
    lay(body, pen, body[int(h - 528 * h / n), int(552 * w / n), :3])


def made(head, body, uv, vertex, world):
    """Whoever lies on the table in Frankenstein (1931): a dark shirt, skin without blood in it, and a seam round each wrist. The face is nobody's,
    because it lies under a cloth. Not the make-up of the film: that belongs to those who made it."""
    n = 900
    for picture in (head, body):
        light = picture[:, :, :3].mean(axis=2)
        skin = np.clip((picture[:, :, 0] - picture[:, :, 2] * 1.14) / 0.06, 0, 1) * np.clip((light - 0.22) / 0.12, 0, 1)
        grey = picture[:, :, :3] @ np.array((0.3, 0.55, 0.15))
        for c, tone in enumerate((0.98, 1.0, 0.88)):
            picture[:, :, c] += (grey * tone - picture[:, :, c]) * 0.72 * skin
    light = body[:, :, :3].mean(axis=2)
    dye(body, np.clip((body[:, :, 2] - body[:, :, 0] - 0.03) / 0.05, 0, 1) * np.clip((light - 0.2) / 0.1, 0, 1), (0.050, 0.048, 0.050), 0.60)
    h, w = body.shape[:2]
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * n, (h - v - 0.5) / h * n
    for side in (0, 1):
        across = np.abs(side * n - x)
        arm = np.clip((across - 20) / 3, 0, 1) * np.clip((222 - across) / 3, 0, 1)
        seam = 749 + 1.6 * np.sin(across * 0.17) + 0.9 * np.sin(across * 0.41 + 1) - y
        # Sore skin on both sides, a dark cut in the middle, and thread across it.
        body[:, :, :3] *= 1 - (arm * np.exp(-(seam / 5.5) ** 2))[..., None] * np.array((0.18, 0.42, 0.36))
        lay(body, 0.35 * arm * np.exp(-((np.abs(seam) - 3.4) / 1.3) ** 2), (0.72, 0.66, 0.60))
        lay(body, 0.9 * arm * np.clip(1.4 - np.abs(seam) / 0.8, 0, 1), (0.055, 0.018, 0.018))
        k = np.round(across / 8.6)
        lean = np.sin(k * 7.3) * 0.16
        thread = np.clip(1.5 - np.abs(across - k * 8.6 - lean * seam) / 0.62, 0, 1) * np.clip((5.6 + np.sin(k * 3.1) - np.abs(seam)) / 0.6, 0, 1)
        lay(body, 0.95 * arm * thread, (0.030, 0.026, 0.024))


def spun(profile, middle, swatch, weights, sides=20, tilt=None, **more):
    """A thing off a lathe: (radius, height) from below. All of it has the colour of one corner of the picture."""
    import stagekit as kit
    points, normals, _, uvs, faces = kit.lathe(profile, sides)
    if tilt is not None:
        points, normals = points @ np.asarray(tilt).T, normals @ np.asarray(tilt).T
    x0, y0, x1, y1 = swatch
    uvs = np.stack([(x0 + (x1 - x0) * uvs[:, 0]) / 900, 1 - (y0 + (y1 - y0) * np.clip((points[:, 1] - points[:, 1].min()) / max(np.ptp(points[:, 1]), 1e-6), 0, 1)) / 900], 1)
    return {"points": points + np.asarray(middle), "normals": normals, "uvs": uvs, "faces": faces, "weights": [weights] * len(points), "picture": "head", **more}


def flat(outline, middle, thick, swatch, weights, lean=0.0, **more):
    """A thing cut out of a sheet, with a rim: an outline of (left, up) round its middle, which looks ahead."""
    o = np.asarray(outline, float)
    area = np.sum(o[:, 0] * np.roll(o[:, 1], -1) - np.roll(o[:, 0], -1) * o[:, 1])
    o = o[::-1] if area < 0 else o
    k = len(o)
    c, s_ = np.cos(lean), np.sin(lean)
    place = lambda q, z: np.stack([q[:, 0], q[:, 1] * c + z * s_, z * c - q[:, 1] * s_], 1)
    front, back = place(np.vstack([[0, 0], o]), np.full(k + 1, thick / 2)), place(np.vstack([[0, 0], o]), np.full(k + 1, -thick / 2))
    ahead = place(np.zeros((1, 2)), np.array([1.0]))[0]
    rim = np.concatenate([front[1:], back[1:]])
    out = place(o, np.zeros(k))
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    points = np.concatenate([front, back, rim])
    normals = np.concatenate([np.tile(ahead, (k + 1, 1)), np.tile(-ahead, (k + 1, 1)), out, out])
    j, j2 = np.arange(k), np.roll(np.arange(k), -1)
    a, b = k + 1, 2 * (k + 1)
    faces = np.concatenate([np.stack([np.zeros(k, int), 1 + j, 1 + j2], 1), np.stack([np.full(k, a), a + 1 + j2, a + 1 + j], 1), np.stack([b + j, b + k + j, b + k + j2], 1), np.stack([b + j, b + k + j2, b + j2], 1)])
    x0, y0, x1, y1 = swatch
    span = np.ptp(points[:, :2], axis=0) + 1e-6
    uvs = np.stack([(x0 + (x1 - x0) * (points[:, 0] - points[:, 0].min()) / span[0]) / 900, 1 - (y0 + (y1 - y0) * (points[:, 1].max() - points[:, 1]) / span[1]) / 900], 1)
    return {"points": points + np.asarray(middle), "normals": normals, "uvs": uvs, "faces": faces, "weights": [weights] * len(points), "picture": "head", **more}


def bow(middle, back, swatch, weights):
    """A white tie: two wings that are thin at the knot and full at the end, with a fold in them, and the knot."""
    out = []
    for side in (-1, 1):
        u, v = np.meshgrid(np.linspace(0, 1, 13), np.linspace(-1, 1, 15))
        half = np.interp(u, [0, 0.25, 0.75, 1], [0.0065, 0.0125, 0.0195, 0.0185]) * (1 - 0.10 * np.clip((u - 0.85) / 0.15, 0, 1) * (1 - np.abs(v)))
        full = 0.0095 * np.sqrt(np.clip(1 - v ** 2, 0, 1)) * (0.65 + 0.35 * np.sin(np.clip(u * 1.15, 0, 1) * np.pi)) * (1 - 0.35 * np.exp(-(v / 0.25) ** 2) * (1 - u))
        points = np.stack([side * (0.004 + 0.043 * u), v * half, full + 0.002 - 0.010 * u ** 2], -1)
        uvs = np.stack([(swatch[0] + (swatch[2] - swatch[0]) * u) / 900, 1 - (swatch[1] + (swatch[3] - swatch[1]) * (v + 1) / 2) / 900], -1)
        piece = grid(points, uvs, [weights] * u.size, turned=side < 0)
        out.append(piece)
    a, v = np.meshgrid(np.linspace(-1.9, 1.9, 13), np.linspace(-1, 1, 9))
    points = np.stack([np.sin(a) * 0.0085, v * 0.0095, np.cos(a) * 0.0075 * (1 - 0.25 * v ** 4) + 0.006], -1)
    uvs = np.stack([(swatch[0] + 30 + 8 * a) / 900, 1 - (swatch[1] + 40 + 30 * v) / 900], -1)
    out.append(grid(points, uvs, [weights] * a.size))
    c, s_ = np.cos(back), np.sin(back)
    lean = np.array([[1, 0, 0], [0, c, s_], [0, -s_, c]]).T
    for piece in out:
        if (piece["normals"][: len(piece["normals"]) // 2, 2]).mean() < 0:
            piece["normals"], piece["faces"] = -piece["normals"], piece["faces"][:, ::-1]
        piece |= {"points": piece["points"] @ lean.T + np.asarray(middle), "normals": piece["normals"] @ lean.T, "picture": "head", "part": "things"}
    return out


def hung(points, weights, bones):
    """Takes the points of something that lies on both shoulders back to where they have to be while the arms of the model are held away from the body."""
    # Where the upper arm goes when it hangs: from the way it has in the model to one that is nearly straight down.
    flat_points = points.reshape(-1, 3)
    for side in ("L", "R"):
        shoulder, elbow = (np.array(bones[f"Bip01 {side} {part}"], float) for part in ("UpperArm", "Forearm"))
        way = (elbow - shoulder) / np.linalg.norm(elbow - shoulder)
        hang = np.array((np.sign(shoulder[0]) * 0.20, -1.0, 0.02))
        hang /= np.linalg.norm(hang)
        axis, cosine = np.cross(way, hang), way @ hang
        k = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
        rotation = np.eye(3) + k + k @ k / (1 + cosine)
        for j, bound in enumerate(weights):
            part = bound.get(f"Bip01 {side} UpperArm", 0)
            if part:
                mixed = part * rotation + (1 - part) * np.eye(3)
                flat_points[j] = np.linalg.solve(mixed, flat_points[j] - part * (shoulder - rotation @ shoulder))
    return flat_points.reshape(points.shape)


def cape(bones):
    """A cape that hangs from the neck over both shoulders and is open in front. It goes along with the arms: whoever spreads them spreads it.

    It is cut for somebody whose arms hang down. The model holds them away from the body, so every point is taken back to where it has to be
    there, in order to come out right when the arms go down."""
    n = 900
    rows = [(1.600, 0.118, 0.0), (1.560, 0.112, 0.0), (1.515, 0.102, 0.0), (1.492, 0.120, 0.02), (1.478, 0.172, 0.05), (1.462, 0.222, 0.10), (1.43, 0.258, 0.16), (1.37, 0.285, 0.26), (1.27, 0.305, 0.38), (1.14, 0.325, 0.5),
            (1.00, 0.350, 0.62), (0.84, 0.382, 0.74), (0.68, 0.414, 0.84), (0.52, 0.444, 0.92), (0.36, 0.470, 0.97), (0.20, 0.492, 1.0), (0.09, 0.505, 1.0)]
    columns = 141
    points, uvs, weights = np.zeros((len(rows), columns, 3)), np.zeros((len(rows), columns, 2)), []
    for i, (y, r, low) in enumerate(rows):
        gap = np.radians(np.interp(y, [0.09, 0.9, 1.3, 1.45, 1.49, 1.52, 1.60], [62, 60, 58, 50, 34, 42, 66]))
        a = np.linspace(gap, 2 * np.pi - gap, columns)
        folds = 1 + low * (0.080 * pleats(a) + 0.022 * np.sin(29 * a))
        depth = np.interp(y, [0.09, 1.0, 1.40, 1.48, 1.52, 1.60], [0.90, 0.78, 0.60, 0.72, 0.95, 1.0])
        points[i, :, 0], points[i, :, 1], points[i, :, 2] = np.sin(a) * r * folds, y + 0.010 * low * np.sin(5 * a), np.cos(a) * r * depth * folds - 0.022 - 0.045 * low
        if y > 1.53:  # the points of the collar lean outwards
            points[i, :, 1] -= 0.035 * np.abs(np.cos(a / 2)) ** 3 * (y - 1.53) / 0.07
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(360, 540, columns) / n, 1 - (40 + 330 * i / (len(rows) - 1)) / n
        pelvis, side = float(np.interp(y, [0.5, 1.15], [0.55, 0.0])), np.sin(a)
        share = float(np.interp(y, [0.1, 0.6, 1.15, 1.40, 1.47], [0.42, 0.55, 0.62, 0.45, 0.0])) * np.clip((np.abs(side) - 0.35) / 0.5, 0, 1) ** 1.3
        for part, on_left in zip(share, side > 0):
            if y > 1.50:
                weights.append({"Bip01 Neck": 0.35, "Bip01 Spine2": 0.65})
            else:
                rest = 1 - part
                weights.append({k: w for k, w in (("Bip01 L UpperArm" if on_left else "Bip01 R UpperArm", part), ("Bip01 Spine2", rest * (1 - pelvis)), ("Bip01 Pelvis", rest * pelvis)) if w > 1e-4})
    return grid(hung(points, weights, bones), uvs, weights)


def cape_and_candle(world, _, bones):
    """What a Count wears over his evening dress, and what he has in his hand: a cape, a white tie, a medal on a ribbon, and a candle."""
    chest = {"Bip01 Spine2": 1.0}
    neck = {"Bip01 Spine2": 0.6, "Bip01 Neck": 0.4}
    out = [cape(bones)]
    out += bow((0, 1.480, 0.090), 0.25, SILK, neck)
    out.append(flat([(-0.011, 0.030), (0.011, 0.030), (0.011, -0.018), (0, -0.030), (-0.011, -0.018)], (0, 1.432, 0.112), 0.003, RIBBON, chest, lean=-0.42, part="things"))
    star = [(r * np.sin(a), r * np.cos(a)) for k, a in enumerate(np.linspace(0, 2 * np.pi, 17)[:-1]) for r in ((0.027 if k % 4 == 0 else 0.022) if k % 2 == 0 else 0.0125,)]
    out.append(flat(star, (0, 1.384, 0.137), 0.005, GOLD, chest, lean=-0.34, part="things"))
    turned = np.array([[1, 0, 0], [0, np.cos(-0.34), np.sin(-0.34)], [0, -np.sin(-0.34), np.cos(-0.34)]]) @ np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]])
    out.append(spun([(0.001, 0.0), (0.008, 0.001), (0.0085, 0.003), (0.006, 0.0055), (0.001, 0.0062)], (0, 1.384, 0.139), RIBBON, chest, 16, tilt=turned, part="things"))

    hand = {"Carried": 1.0}
    palm = np.array(CARRIES["magnus"]["at"])
    out.append(spun([(0.001, -0.100), (0.011, -0.098), (0.016, -0.088), (0.010, -0.074), (0.0085, -0.050), (0.010, 0.0), (0.0085, 0.040), (0.012, 0.052), (0.018, 0.058), (0.012, 0.064), (0.014, 0.070), (0.036, 0.078), (0.043, 0.088), (0.041, 0.089),
                     (0.032, 0.082), (0.017, 0.080), (0.017, 0.100), (0.0145, 0.101)], palm, IRON, hand, 28, part="things"))
    drips = [(0.0145, 0.085), (0.0150, 0.120), (0.0140, 0.160), (0.0146, 0.200), (0.0138, 0.228), (0.0125, 0.2335), (0.0080, 0.2310), (0.001, 0.2295)]
    out.append(spun(drips, palm, WAX, hand, 24, part="things"))
    runs = np.random.default_rng(4)
    for a in (0.4, 1.9, 2.6, 4.1, 5.4):
        long = runs.uniform(0.03, 0.10)
        out.append(spun([(0.0005, 0.0), (0.0030, 0.003), (0.0026, 0.010), (0.0016, long), (0.0005, long + 0.003)], palm + (np.sin(a) * 0.0142, 0.228 - long, np.cos(a) * 0.0142), WAX, hand, 8, part="things"))
    out.append(spun([(0.0008, 0.0), (0.0008, 0.010), (0.0002, 0.011)], palm + (0, 0.2295, 0), IRON, hand, 6, part="things"))
    out.append(spun([(0.0005, 0.0), (0.0052, 0.006), (0.0068, 0.013), (0.0058, 0.022), (0.0034, 0.031), (0.0004, 0.041)], palm + (0, 0.234, 0), FLAME, hand, 14, part="flame"))
    return out


def hat_in_hand(world, _, bones):
    """A hat that he holds by its brim, so that it hangs beside his leg."""
    hand = {"Bip01 R Hand": 1.0}
    wrist, finger = np.array(bones["Bip01 R Hand"], float), np.array(bones["Bip01 R Finger2"], float)
    ahead = (finger - wrist) / np.linalg.norm(finger - wrist)
    # The crown looks away from the palm, and the brim runs on from the fingers.
    palm = np.cross(ahead, np.cross((-1.0, 0, 0), ahead))
    up = -palm / np.linalg.norm(palm)
    beside = np.cross(up, ahead)
    frame = np.stack([beside, up, ahead], axis=1)
    middle = wrist + ahead * 0.235 - up * 0.020
    felt = [(0.142, 0.010), (0.147, 0.004), (0.138, -0.001), (0.100, 0.000), (0.084, 0.006), (0.081, 0.030), (0.078, 0.070), (0.072, 0.096), (0.060, 0.108), (0.040, 0.106), (0.018, 0.098), (0.001, 0.096)]
    under = [(0.001, 0.090), (0.055, 0.100), (0.074, 0.066), (0.079, 0.008), (0.100, -0.004), (0.138, -0.004), (0.142, 0.010)]
    band = [(0.0835, 0.007), (0.0845, 0.012), (0.0822, 0.030), (0.0805, 0.034)]
    return [spun(shape, middle, swatch, hand, 36, tilt=frame, part="things") for shape, swatch in ((felt, STRAW), (under[::-1], STRAW), (band, RIBBON))]


# What somebody holds all the time: where the hand is with it, seen from the feet (left, up, ahead), where its flame is, seen from the palm, and the light of it.
CARRIES = {"magnus": {"bone": "Carried", "at": [-0.235, 1.215, 0.335], "flame": [0.0, 0.252, 0.0], "lumens": 62}}
GLOW = [2600, 1250, 420]
# What lies in those corners: how rough it is, and whether it is metal.
STUFF = {"magnus": {WAX: (0.42, 0), IRON: (0.50, 0), FLAME: (0.9, 0), GOLD: (0.30, 1), RIBBON: (0.66, 0), SILK: (0.55, 0)}, "felix": {RIBBON: (0.60, 0), STRAW: (0.88, 0)}}
# What a costume takes off: triangles of the body whose middle lies in such a corner of its picture, and above such a height.
GONE = {"magnus": ((318, 748, 560, 900), 0.9), "conrad": ((383, 793, 562, 864), 0.9)}
# Whoever has no loose hair.
SMOOTH = {"magnus"}

# Pieces that hang on an actor besides what the model came with.
SEWN = {"erik": cloak_and_brim, "anton": papier_mache, "bare": scalp, "magnus": cape_and_candle, "felix": hat_in_hand}
ALL |= {"magnus": count, "felix": traveller, "conrad": maker, "adam": made}
CORNERS = [(*WAX[:2], *STRAW[2:])]
FELT |= {"magnus": CORNERS + [(0, 0, 900, 120)], "felix": CORNERS}
# Whoever has the body of another model under their head, with its clothes.
BODIES = {"stella": "Female_Adult_11", "caspar": "Business_Male_02"}
# Whoever is the same person in another state wears the same clothes, and needs no pictures of their own for them.
CLOTHES = {"bare": "anton"}


# What is not hair in the picture of a head whose hair cannot be told from the skin by its colour: face and shoulders, mouth and eye, and the corners in one colour.
BARE = {"stella": [
    [(318, 128), (345, 124), (400, 121), (480, 119), (530, 123), (555, 138), (590, 185), (618, 232), (640, 262), (662, 300), (672, 328), (700, 322), (735, 345), (742, 385), (800, 432), (850, 452), (900, 436), (900, 598),
     (830, 605), (770, 612), (690, 640), (620, 672), (560, 728), (480, 755), (440, 742), (330, 728), (262, 700), (220, 672), (205, 655), (130, 622), (60, 570), (0, 562), (0, 462), (100, 462), (160, 425), (176, 385), (200, 280),
     (222, 238), (250, 228), (272, 205), (290, 160)],
    [(0, 560), (62, 568), (132, 620), (225, 655), (200, 752), (195, 790), (290, 800), (310, 900), (0, 900)],
    [(574, 652), (658, 652), (658, 757), (574, 757)], [(734, 652), (818, 652), (818, 757), (734, 757)], [(0, 372), (132, 372), (136, 460), (0, 466)]]}
# The colour that their hair has in the film, and no other roots than that.
HAIR = {"stella": (0.69, 0.53, 0.345)}


def blur(values, sigma):
    reach = int(3 * sigma)
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
    kernel /= kernel.sum()
    for axis in (0, 1):
        padding = [(0, 0), (0, 0)]
        padding[axis] = (reach, reach)
        out = np.zeros_like(values)
        padded, length = np.pad(values, padding, "edge"), values.shape[axis]
        for i, k in enumerate(kernel):
            out += k * np.take(padded, range(i, i + length), axis)
        values = out
    return values


def tint_hair(pixels, amount, colour):
    """Every strand keeps its light and its shade, and the whole head has one colour. Lashes and brows stay as they are."""
    rgb = np.clip(pixels[:, :, :3], 0, 1)
    light = (np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)) @ np.array([0.2126, 0.7152, 0.0722])
    usual = blur(light * amount, 22) / np.maximum(blur(amount.astype(float), 22), 1e-3)
    wanted = np.asarray(colour, float)
    wanted = np.where(wanted <= 0.04045, wanted / 12.92, ((wanted + 0.055) / 1.055) ** 2.4)
    new = wanted * np.clip(light / np.maximum(usual, 1e-3), 0.14, 2.3)[..., None] ** 1.1
    new = np.where(new <= 0.0031308, new * 12.92, 1.055 * np.maximum(new, 0) ** (1 / 2.4) - 0.055)
    isHair = amount * np.clip((usual - 0.02) / 0.03, 0, 1)
    pixels[:, :, :3] += (np.clip(new, 0, 1) - pixels[:, :, :3]) * isHair[..., None]


def hair_of(actor, pixels, soft=10):
    """Where the painted head of somebody in BARE is hair. Bottom row first, like every picture here."""
    bare = np.zeros(pixels.shape[:2])
    for outline in BARE[actor]:
        bare = np.maximum(bare, inside(pixels, [(x / 900, y / 900) for x, y in outline], soft))
    return 1 - bare


def flower_girl(head, body, uv, vertex, world):
    """The girl with the flower shop (City Lights, 1931): a dress of soft grey blue with a white collar, light stockings and dark shoes."""
    n = 900
    h, w = body.shape[:2]
    light = body[:, :, :3].mean(axis=2)
    v, u = np.mgrid[0:h, 0:w]
    y = (h - v - 0.5) / h * n
    # Wool that was brown. The skin and the hands keep their colour, and the belt becomes a sash of the same cloth.
    warm = np.clip((body[:, :, 0] - body[:, :, 2] * 1.25) / 0.12, 0, 1) * np.clip((light - 0.30) / 0.10, 0, 1)
    legs = box(body, 0, 540 / n, 300 / n, 780 / n) + box(body, 604 / n, 540 / n, 1, 780 / n)
    boots = box(body, 0, 780 / n, 300 / n, 1) + box(body, 604 / n, 780 / n, 1, 1)
    hands = box(body, 0, 0, 172 / n, 242 / n) + box(body, 732 / n, 0, 1, 242 / n)
    shoes = box(body, 130 / n, 100 / n, 302 / n, 262 / n) + box(body, 606 / n, 100 / n, 780 / n, 262 / n)
    sash = box(body, 0, 258 / n, 302 / n, 372 / n) + box(body, 604 / n, 258 / n, 1, 372 / n)
    neck = inside(body, [(a / n, b / n) for a, b in ((418, 474), (440, 458), (466, 458), (490, 474), (488, 492), (455, 548), (420, 492))], 3)
    wool = np.clip(1 - legs - boots - hands - shoes - sash - neck, 0, 1)
    dye(body, wool, (0.36, 0.42, 0.50), 0.17)
    lay(body, np.clip(sash, 0, 1), (0.24, 0.29, 0.36))
    for part in (legs, boots):
        lay(body, np.clip(part, 0, 1), (0.66, 0.52, 0.42))
    dye(body, np.clip(shoes, 0, 1), (0.07, 0.05, 0.045), 0.20)
    # The collar lies round the opening, wide at the sides and pointed in front, and its edge is scalloped.
    a = np.linspace(0, 2 * np.pi, 241)[:-1]
    wide = 1 + 0.035 * np.abs(np.sin(a * 11))
    edge = [((455 + 74 * np.sin(t) * k) / n, (492 - 62 * np.cos(t) * k + (34 * max(0, -np.cos(t)) ** 3)) / n) for t, k in zip(a, wide)]
    collar = np.clip(inside(body, edge, 2.5) - neck, 0, 1)
    shade = inside(body, [(x + 1.5 / n, y_ + 3.0 / n) for x, y_ in edge], 9)
    body[:, :, :3] *= (1 - 0.35 * np.clip(shade - collar - neck, 0, 1))[..., None]
    x = (u + 0.5) / w * n
    weave = 0.84 + 0.035 * np.sin(x * 2.4) * np.sin(y * 2.4)
    lay(body, collar, (0, 0, 0))
    body[:, :, :3] += (collar * weave)[..., None] * np.array((1.0, 0.985, 0.94))
    # No chain, no stone, and no green rings in her ears.
    hh, hw = head.shape[:2]
    hv, hu = np.mgrid[0:hh, 0:hw]
    hx, hy = (hu + 0.5) / hw * n, (hh - hv - 0.5) / hh * n
    skin = head[int(hh * (1 - 0.56)), int(hw * 0.5), :3].copy()
    chest = np.clip((hy - 500) / 30, 0, 1) * inside(head, [(a / n, b / n) for a, b in ((0, 500), (900, 500), (900, 600), (560, 712), (470, 750), (330, 715), (200, 640), (0, 560))], 8)
    grey = np.clip((0.10 - (head[:, :, 0] - head[:, :, 2])) / 0.05, 0, 1)
    stone = inside(head, [(a / n, b / n) for a, b in ((412, 630), (478, 630), (478, 705), (412, 705))], 6)
    chain = np.exp(-((hy - np.interp(hx, [0, 200, 330, 440, 560, 700, 900], [537, 548, 590, 648, 592, 550, 536])) / 9) ** 2) * (hx > 0)
    lay(head, np.clip(chest * np.maximum(np.maximum(grey, stone), chain), 0, 1), skin)
    green = np.clip((head[:, :, 1] - head[:, :, 0] - 0.03) / 0.05, 0, 1)
    lay(head, green, (0.80, 0.78, 0.72))
    tint_hair(head, hair_of("stella", head), HAIR["stella"])
    swatches(head, {SILK: (0.90, 0.85, 0.76), GOLD: (0.070, 0.125, 0.045)})


def vagabond(head, body, uv, vertex, world):
    """A man without a home (City Lights, 1931): a suit that was once black, worn through at the elbows and patched, a collar that nobody has washed."""
    n = 900
    h, w = body.shape[:2]
    light = body[:, :, :3].mean(axis=2)
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * n, (h - v - 0.5) / h * n
    cloth = np.clip((0.24 - light) / 0.06, 0, 1)
    hands = box(body, 0, 740 / n, 215 / n, 1) + box(body, 690 / n, 740 / n, 1, 1)
    cloth = np.clip(cloth * (1 - np.clip(hands, 0, 1)), 0, 1)
    dye(body, cloth, (0.135, 0.120, 0.105), 0.115)
    r = np.random.default_rng(1931)

    def cloudy(size):
        small = r.random((size, size))
        iy, ix = np.linspace(0, size - 1.001, h), np.linspace(0, size - 1.001, w)
        y0, x0 = iy.astype(int), ix.astype(int)
        fy, fx = (iy - y0)[:, None], (ix - x0)[None, :]
        return (small[y0][:, x0] * (1 - fy) + small[y0 + 1][:, x0] * fy) * (1 - fx) + (small[y0][:, x0 + 1] * (1 - fy) + small[y0 + 1][:, x0 + 1] * fy) * fx
    dust = np.clip(cloudy(9) * 0.5 + cloudy(37) * 0.35 + cloudy(150) * 0.25 - 0.52, 0, 1) * 2.2
    lay(body, np.clip(cloth * dust * 0.55, 0, 1), (0.34, 0.29, 0.23))
    # Patches of other cloth, with long stitches round them.
    for px, py, size, turn, colour in ((118, 560, 30, 0.2, (0.23, 0.19, 0.15)), (790, 600, 28, -0.3, (0.16, 0.17, 0.19)), (100, 190, 34, 0.1, (0.20, 0.17, 0.12)), (770, 250, 36, -0.15, (0.24, 0.20, 0.16)), (520, 700, 24, 0.3, (0.21, 0.18, 0.16))):
        corners = [(px + size * (a * np.cos(turn) - b * np.sin(turn)), py + size * (a * np.sin(turn) + b * np.cos(turn))) for a, b in ((-1, -0.9), (0.95, -1), (1, 0.9), (-0.9, 1))]
        patch = inside(body, [(a / n, b / n) for a, b in corners], 3)
        big = inside(body, [(px / n + (a - px) * 1.10 / n, py / n + (b - py) * 1.10 / n) for a, b in corners], 3)
        lay(body, patch * 0.9, colour)
        stitch = np.clip(big - patch, 0, 1) * (np.sin((x + y) * 1.6) > 0.1)
        lay(body, stitch * 0.8, (0.40, 0.35, 0.28))
    # The shirt is grey by now, and his tie is a string of black cloth.
    shirt = box(body, 405 / n, 385 / n, 500 / n, 520 / n) * np.clip((light - 0.25) / 0.1, 0, 1)
    sides = (box(body, 230 / n, 370 / n, 330 / n, 560 / n) + box(body, 575 / n, 370 / n, 680 / n, 560 / n) + box(body, 255 / n, 110 / n, 325 / n, 285 / n) + box(body, 580 / n, 110 / n, 650 / n, 285 / n)) * np.clip((light - 0.25) / 0.1, 0, 1)
    dye(body, np.clip(shirt + sides, 0, 1), (0.50, 0.46, 0.38), 0.66)
    lay(body, box(body, 300 / n, 765 / n, 590 / n, 1) * 0.9, (0.05, 0.045, 0.045))
    # Days without a razor, and no band round his neck.
    hh, hw = head.shape[:2]
    hv, hu = np.mgrid[0:hh, 0:hw]
    hx, hy = (hu + 0.5) / hw * n, (hh - hv - 0.5) / hh * n
    band = np.clip((0.35 - head[:, :, :3].mean(axis=2)) / 0.1, 0, 1) * np.clip((hy - 535) / 8, 0, 1) * np.clip((640 - hy) / 8, 0, 1)
    lay(head, np.clip(band * 1.6, 0, 1), head[int(hh * (1 - 0.55)), int(hw * 0.5), :3].copy())
    chin = np.clip(spot(head, 448, 430, 190, 95, 0.9) - 0.9 * spot(head, 448, 372, 60, 20, 0.7), 0, 1)
    dots = np.random.default_rng(7).random(head.shape[:2])
    head[:, :, :3] *= (1 - chin * (0.10 + 0.30 * (dots > 0.62)))[..., None]
    swatches(head, {STRAW: (0.115, 0.10, 0.085), RIBBON: (0.045, 0.04, 0.038), SILK: (0.90, 0.85, 0.76), GOLD: (0.070, 0.125, 0.045)})


def old_hat(world, _, bones):
    """A soft felt hat that has been slept on: the crown is dented, and the brim hangs where it wants."""
    head = {"Bip01 Head": 1.0}
    middle = np.array((0.0, 1.742, 0.010))
    rings = [(0.170, -0.004), (0.150, 0.000), (0.130, 0.002), (0.118, 0.006), (0.116, 0.030), (0.113, 0.060), (0.106, 0.088), (0.092, 0.106), (0.066, 0.113), (0.034, 0.108), (0.002, 0.104)]
    columns = 61
    a = np.linspace(0, 2 * np.pi, columns)
    points, uvs = np.zeros((len(rings), columns, 3)), np.zeros((len(rings), columns, 2))
    for i, (r, y) in enumerate(rings):
        high = np.clip((y - 0.05) / 0.06, 0, 1)
        out = np.clip((r - 0.118) / 0.052, 0, 1) * (i < 4)
        bent = 1 + 0.05 * high * np.sin(2 * a + 0.6) + 0.03 * out * np.sin(3 * a)
        points[i, :, 0], points[i, :, 2] = np.sin(a) * r * bent * 0.96, np.cos(a) * r * bent * 1.12
        points[i, :, 1] = y + out ** 1.3 * (0.016 * np.sin(2 * a + 1.1) + 0.008 * np.sin(5 * a) - 0.010 * np.cos(a)) - high * 0.020 * np.exp(-((points[i, :, 0]) / 0.03) ** 2) - high * 0.012 * np.clip(np.cos(a), 0, 1)
        uvs[i, :, 0] = (STRAW[0] + (STRAW[2] - STRAW[0]) * a / (2 * np.pi)) / 900
        uvs[i, :, 1] = 1 - (STRAW[1] + (STRAW[3] - STRAW[1]) * i / (len(rings) - 1)) / 900
    tilt = np.array([[1, 0, 0], [0, np.cos(0.10), np.sin(0.10)], [0, -np.sin(0.10), np.cos(0.10)]])
    out = [outward(grid(points, uvs, [head] * (len(rings) * columns)), np.array((0, 0.02, 0)))]
    band = np.zeros((2, columns, 3))
    for i, (r, y) in enumerate(((0.1195, 0.006), (0.1180, 0.028))):
        band[i, :, 0], band[i, :, 1], band[i, :, 2] = np.sin(a) * r * 0.96, y, np.cos(a) * r * 1.12
    flat_uv = np.zeros((2, columns, 2))
    flat_uv[:, :, 0], flat_uv[:, :, 1] = np.linspace(RIBBON[0] + 5, RIBBON[2] - 5, columns) / 900, 1 - np.array([[RIBBON[1] + 20], [RIBBON[3] - 20]]) / 900
    out.append(outward(grid(band, flat_uv, [head] * (2 * columns)), np.array((0, 0.02, 0))))
    for piece in out:
        piece |= {"points": piece["points"] @ tilt + middle, "normals": piece["normals"] @ tilt, "picture": "head", "part": "things"}
    return out


def long_skirt(world, _, bones):
    """Her skirt goes on below the knee, as skirts did in 1931: cloth that falls from the hips, with a few soft pleats, and that goes with both thighs."""
    n = 900
    heights = np.array([1.02, 0.98, 0.93, 0.87, 0.80, 0.72, 0.64, 0.56, 0.48, 0.41, 0.36, 0.345])
    columns, a = 97, np.linspace(0, 2 * np.pi, 97)
    points, uvs, weights = np.zeros((len(heights), columns, 3)), np.zeros((len(heights), columns, 2)), []
    for i, y in enumerate(heights):
        ring = world[(np.abs(world[:, 1] - y) < 0.025) & (np.abs(world[:, 0]) < 0.30)]
        low = np.clip((0.98 - y) / 0.62, 0, 1)
        middle = (ring.min(axis=0) + ring.max(axis=0)) / 2
        turn = np.arctan2(ring[:, 0], ring[:, 2] - middle[2])
        far = np.hypot(ring[:, 0], ring[:, 2] - middle[2])
        for j, t in enumerate(a):
            # As far out as the body there, and never nearer than an even fall of the cloth.
            near = np.abs(np.angle(np.exp(1j * (turn - t)))) < 0.22
            body = far[near].max() if near.any() else 0.0
            fall = np.hypot(np.sin(t) * (0.185 + 0.035 * low), np.cos(t) * (0.135 + 0.055 * low))
            r = max(body + 0.006, fall * (1 if y < 0.93 else 0)) * (1 + low * 0.045 * np.sin(11 * t + 0.5 * np.sin(2 * t)))
            points[i, j] = (np.sin(t) * r, y, middle[2] * (1 - 0.5 * low) + np.cos(t) * r)
            hip = float(np.interp(y, [0.62, 1.0], [0.25, 1.0]))
            left = float(np.clip(0.5 + np.sin(t) * 0.8, 0, 1))
            weights.append({k: w for k, w in (("Bip01 Pelvis", hip), ("Bip01 L Thigh", (1 - hip) * left), ("Bip01 R Thigh", (1 - hip) * (1 - left))) if w > 1e-3})
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(335, 570, columns) / n, 1 - (722 + 165 * i / (len(heights) - 1)) / n
    return [outward(grid(points, uvs, weights), np.array((0, 0.7, 0)))]


def rose(hand, palm):
    """A white rose with a short stem, half open: seven petals round a bud, a green cup under them, and two leaves."""
    def curve(t):
        return np.stack([0.010 * np.sin(t * 2.2) - 0.004 * t, -0.085 + 0.150 * t, 0.006 * t ** 2], -1)

    out, t, a = [], np.linspace(0, 1, 9), np.linspace(0, 2 * np.pi, 9)
    middle, top = curve(t), curve(np.array([1.0]))[0]
    corner = lambda u, v, c: np.stack([(c[0] + (c[2] - c[0]) * np.clip(u, 0, 1)) / 900, 1 - (c[1] + (c[3] - c[1]) * np.clip(v, 0, 1)) / 900], -1)
    thick = 0.0021 + 0.0008 * (np.arange(9) % 3 == 1)
    points = middle[:, None] + np.stack([np.sin(a) * thick[:, None], np.zeros((9, 9)), np.cos(a) * thick[:, None]], -1)
    out.append(outward(grid(points, corner(*np.meshgrid(a / 6.3, t), GOLD), [hand] * 81, thick=0.0004), middle.mean(axis=0)))

    for foot, way, long in ((0.30, 0.6, 0.040), (0.52, 3.9, 0.034)):
        start, ahead = curve(np.array([foot]))[0], np.array((np.sin(way), 0.55, np.cos(way)))
        ahead /= np.linalg.norm(ahead)
        across = np.cross(ahead, (0, 1, 0))
        across /= np.linalg.norm(across)
        up = np.cross(across, ahead)
        u, v = np.meshgrid(np.linspace(0, 1, 8), np.linspace(-1, 1, 5))
        half = long * 0.34 * np.sin(np.pi * np.clip(u * 0.94 + 0.06, 0, 1)) ** 0.8
        points = start + (u * long)[..., None] * ahead + (v * half)[..., None] * across + (np.abs(v) * half * 0.35 - long * 0.22 * u ** 2)[..., None] * up
        out.append(grid(points, corner(u, (v + 1) / 2, GOLD), [hand] * u.size, thick=0.0006))

    # The petals: inside they are rolled round each other, and the further out, the further they have fallen open. Each one is a bowl with a round rim.
    lean = np.array([[1, 0, 0], [0, np.cos(0.42), np.sin(0.42)], [0, -np.sin(0.42), np.cos(0.42)]])
    rings = (
        (2, 1.25, [(0.001, 0.004), (0.0055, 0.012), (0.0060, 0.024), (0.0042, 0.033)]), (3, 1.35, [(0.001, 0.002), (0.0095, 0.009), (0.0110, 0.022), (0.0085, 0.034)]),
        (4, 1.30, [(0.001, 0.0), (0.0135, 0.006), (0.0165, 0.019), (0.0160, 0.034)]), (5, 1.28, [(0.001, -0.001), (0.0165, 0.003), (0.0220, 0.015), (0.0245, 0.029), (0.0275, 0.031)]),
        (5, 1.22, [(0.001, -0.002), (0.0180, -0.001), (0.0275, 0.007), (0.0340, 0.018), (0.0385, 0.017)]),
    )
    for ring, (many, over, bowl) in enumerate(rings):
        bowl = np.array(bowl)
        steps = np.r_[0, np.cumsum(np.hypot(*np.diff(bowl, axis=0).T))]
        steps /= steps[-1]
        for k in range(many):
            way = 2 * np.pi * (k + 0.41 * ring) / many + 0.18 * np.sin(5 * k + 3 * ring)
            u, v = np.meshgrid(np.linspace(-1, 1, 13 if ring > 2 else 9), np.linspace(0, 1, 9))
            along = v * (1 - 0.24 * np.abs(u) ** 2.6) * (1 + 0.03 * np.sin(7 * k + ring))
            smooth = lambda column: np.interp(np.clip(along, 0, 1), np.linspace(0, 1, 25), np.convolve(np.pad(np.interp(np.linspace(0, 1, 25), steps, bowl[:, column]), 2, "edge"), np.ones(5) / 5, "valid"))
            r, y = smooth(0) * (1 + 0.05 * np.abs(u) ** 2), smooth(1)
            angle = way + u * over * np.pi / many * np.sin(np.pi * np.clip(0.16 + 0.62 * v, 0, 1)) ** 0.5
            points = np.stack([np.sin(angle) * r, y, np.cos(angle) * r], -1) @ lean + top
            out.append(grid(points, corner((u + 1) / 2, v, SILK), [hand] * u.size, thick=0.0005))
    cup = spun([(0.0022, -0.006), (0.0052, -0.002), (0.0072, 0.004), (0.0068, 0.009), (0.002, 0.010)], (0, 0, 0), GOLD, hand, 12, tilt=lean.T)
    out.append({**cup, "points": cup["points"] + top})
    return [{**piece, "points": piece["points"] + np.asarray(palm), "picture": "head", "part": "things"} for piece in out]


ALL |= {"stella": flower_girl, "caspar": vagabond}
SEWN |= {"stella": long_skirt, "caspar": old_hat}
STUFF |= {"stella": {SILK: (0.62, 0), GOLD: (0.55, 0)}, "caspar": {STRAW: (0.92, 0), RIBBON: (0.7, 0), SILK: (0.62, 0), GOLD: (0.55, 0)}}
FELT |= {"stella": CORNERS, "caspar": CORNERS}
# The same person with something in their hand: every picture is the one of the person without it.
SAME = {"stella_rose": "stella", "caspar_rose": "caspar"}
CARRIES |= {"stella_rose": {"bone": "Carried", "at": [-0.19, 1.14, 0.30]}, "caspar_rose": {"bone": "Carried", "at": [-0.17, 1.16, 0.28]}}
for other, person in SAME.items():
    SEWN[other] = lambda world, faces, bones, other=other, person=person: SEWN[person](world, faces, bones) + rose({"Carried": 1.0}, CARRIES[other]["at"])
    for table in (ALL, BODIES):
        table[other] = table[person]


# A Star Is Born (1937) --------------------------------------------------------------------------------------------------

# Where the picture of her body is free, because her dress hides what it showed: fur for the cape lies there, in 900ths.
FUR = (40, 492, 262, 596)
BARE["iris"] = [
    [(330, 150), (350, 138), (400, 124), (450, 117), (500, 105), (540, 104), (562, 120), (582, 155), (597, 195), (606, 240), (625, 275), (652, 292), (655, 272), (690, 266), (725, 282), (740, 330), (748, 385), (800, 425), (900, 408),
     (900, 515), (745, 552), (700, 583), (662, 598), (613, 634), (610, 684), (590, 707), (505, 727), (455, 762), (425, 757), (380, 728), (315, 712), (290, 685), (285, 634), (235, 596), (195, 582), (155, 552), (65, 530), (20, 528), (0, 505),
     (0, 412), (95, 420), (150, 398), (160, 310), (170, 278), (205, 266), (242, 283), (254, 300), (280, 275), (292, 240), (300, 205), (315, 172)],
    [(0, 535), (80, 535), (115, 590), (125, 640), (150, 715), (195, 760), (230, 757), (290, 770), (317, 840), (315, 900), (0, 900)], [(330, 800), (428, 800), (428, 900), (330, 900)], [(330, 735), (440, 765), (440, 800), (330, 800)]]
HAIR["iris"] = (0.42, 0.205, 0.115)
# Small things for her, in the free corners of the picture of her head.
DIAMOND, EMERALD, SILVER, SATIN = (322, 818, 347, 900), (350, 818, 375, 900), (378, 818, 403, 900), (334, 742, 404, 806)


def famous(head, body, uv, vertex, world):
    """Esther on the last night of A Star Is Born (1937): red hair in waves, and a dress of ivory satin under a short cape of white fur."""
    n = 900
    h, w = body.shape[:2]
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * n, (h - v - 0.5) / h * n
    light = body[:, :, :3].mean(axis=2)
    blue = np.clip((body[:, :, 2] - body[:, :, 0] - 0.06) / 0.06, 0, 1) * (x > 280) * (x < 620)
    grey = np.clip((0.07 - (body[:, :, 0] - body[:, :, 2])) / 0.04, 0, 1) * np.clip((light - 0.30) / 0.1, 0, 1) * (x > 295) * (x < 605) * (y < 760)
    satin = np.clip(np.maximum(blue, grey), 0, 1)
    smooth = blurred(np.repeat(light[..., None], 3, 2), 7)[:, :, 0]
    # The folds of a cotton shirt are small and hard. Satin has few, wide and soft ones.
    shade = np.clip(1 + (smooth - 0.74) * 0.55, 0.82, 1.08)
    body[:, :, :3] += (shade[..., None] * np.array((0.885, 0.845, 0.775)) - body[:, :, :3]) * satin[..., None]
    skirt = inside(body, [(a / n, b / n) for a, b in ((326, 604), (574, 604), (574, 684), (326, 684))], 6)
    lay(body, skirt, (0.885, 0.845, 0.775))
    # Where her trousers were, there is fur: short strokes of white, cream and grey, all combed the same way.
    r = np.random.default_rng(1937)
    x0, y0, x1, y1 = FUR
    fur = box(body, (x0 - 8) / n, (y0 - 6) / n, (x1 + 8) / n, (y1 + 6) / n)
    strokes = r.random((h // 6 + 2, w + 8))
    lean = (u + (v * 0.28).astype(int)) % w
    at = strokes[(v + (strokes[0, lean] * 31).astype(int)) // 6 % (h // 6), lean] * 0.6 + strokes[(v // 11) % (h // 6), (lean // 3)] * 0.4
    cloud = blurred(np.repeat(r.random((h, w, 1)), 3, 2), 5)[:, :, 0]
    tone = 0.70 + 0.26 * at + 1.6 * (cloud - 0.5)
    lay(body, fur, (0, 0, 0))
    body[:, :, :3] += (fur * np.clip(tone, 0.45, 0.97))[..., None] * np.array((1.0, 0.975, 0.93))
    # The boots are gone under the dress. Shoes of the same satin.
    lay(body, np.clip(box(body, 100 / n, 90 / n, 300 / n, 270 / n) + box(body, 600 / n, 90 / n, 800 / n, 270 / n), 0, 1) * np.clip((light - 0.45) / 0.1, 0, 1) * np.clip((0.12 - (body[:, :, 0] - body[:, :, 2])) / 0.04, 0, 1), (0.84, 0.80, 0.73))

    # The face for the lamps of Technicolor: even skin, red lips, and brows that are a thin line.
    hh, hw = head.shape[:2]
    hv, hu = np.mgrid[0:hh, 0:hw]
    hx, hy = (hu + 0.5) / hw * n, (hh - hv - 0.5) / hh * n
    face = np.clip(spot(head, 450, 300, 210, 190, 0.5) - spot(head, 388, 252, 44, 30, 0.6) - spot(head, 512, 252, 44, 30, 0.6) - spot(head, 450, 318, 46, 18, 0.7) - spot(head, 450, 368, 52, 26, 0.5), 0, 1) * (1 - hair_of("iris", head))
    soft = blurred(head, 7)
    head[:, :, :3] += (soft - head[:, :, :3]) * (0.62 * face)[..., None]
    for side in (-1, 1):
        brow = [(450 + side * a, b) for a, b in ((20, 231), (26, 219), (62, 214), (104, 232), (100, 236), (62, 224), (28, 233))]
        over = inside(head, [(a / n, b / n) for a, b in brow], 6)
        lay(head, over, soft[int(hh * (1 - 205 / n)), int(hw * (450 + side * 62) / n)])
        thin = [(450 + side * a, b) for a, b in ((27, 224), (62, 213), (92, 218), (114, 231), (92, 222), (62, 217), (29, 228))]
        lay(head, 0.72 * inside(head, [(a / n, b / n) for a, b in thin], 3), (0.25, 0.125, 0.07))
        # No red studs in her ears.
        ear = spot(head, 450 + side * 220, 347, 9, 9, 0.4)
        lay(head, ear, soft[int(hh * (1 - 362 / n)), int(hw * (450 + side * 220) / n)])
        lay(head, 0.20 * spot(head, 450 + side * 92, 318, 46, 34, 0.95), (0.80, 0.36, 0.31))
        lay(head, 0.22 * spot(head, 450 + side * 62, 236, 40, 16, 0.9), (0.42, 0.27, 0.22))
    lips = np.clip((head[:, :, 0] - head[:, :, 1] * 1.33) / 0.10, 0, 1) * spot(head, 450, 368, 56, 26, 0.25)
    shine = head[:, :, :3].mean(axis=2) / 0.55
    head[:, :, :3] += (np.clip(shine, 0.4, 1.3)[..., None] * np.array((0.66, 0.145, 0.135)) - head[:, :, :3]) * (0.86 * lips)[..., None]
    # Clips and plastic bands out of her hair, and all of it in the red of the film.
    hair = hair_of("iris", head)
    for bx0, by0, bx1, by1 in ((145, 128, 172, 218), (700, 138, 738, 224), (655, 698, 752, 770), (722, 788, 782, 898)):
        patch = box(head, bx0 / n, by0 / n, bx1 / n, by1 / n)
        lay(head, patch * hair, (0.14, 0.085, 0.055))
    # It was nearly black. Red needs some light in it first.
    head[:, :, :3] *= (1 + 1.1 * hair)[..., None]
    tint_hair(head, hair, HAIR["iris"])
    swatches(head, {DIAMOND: (0.93, 0.94, 0.96), EMERALD: (0.015, 0.20, 0.085), SILVER: (0.80, 0.81, 0.83), SATIN: (0.90, 0.865, 0.80)})


def waves(world, faces):
    """Her hair, as it was worn in 1937: away from the forehead, in waves over the ears, and rolled under at the neck. It lies on the painted hair of
    the model and hides the bun."""
    skull = world[np.unique(faces)]
    skull = skull[(skull[:, 1] > 1.44) & (skull[:, 1] < 1.80)]
    rows, columns = 24, 79
    top = skull[:, 1].max()
    heights = np.linspace(top - 0.016, 1.478, rows)
    points, uvs = np.zeros((rows, columns, 3)), np.zeros((rows, columns, 2))
    middle = np.array((0.0, 0.0, 0.5 * (skull[skull[:, 1] > 1.66][:, 2].min() + skull[skull[:, 1] > 1.66][:, 2].max())))
    angle, far = np.arctan2(skull[:, 0], skull[:, 2] - middle[2]), np.hypot(skull[:, 0], skull[:, 2] - middle[2])
    for i, y in enumerate(heights):
        low = i / (rows - 1)
        # The line of the hair beside the face: from the temple back over the ear, and forward again below it.
        front = math.radians(float(np.interp(y, [1.478, 1.53, 1.58, 1.62, 1.66, 1.70, top - 0.016], [74, 66, 72, 82, 76, 64, 56])))
        a = np.linspace(front, 2 * math.pi - front, columns)
        near = np.abs(skull[:, 1] - y) < 0.014
        for j, t in enumerate(a):
            beside = near & (np.abs(np.angle(np.exp(1j * (angle - t)))) < 0.16)
            r = np.percentile(far[beside], 80) if beside.sum() > 1 else (0.0 if y > 1.65 else 0.05)
            edge = min(1.0, min(t - front, 2 * math.pi - front - t) / 0.42)
            thick = float(np.interp(y, [1.478, 1.50, 1.54, 1.60, 1.66, 1.70, top - 0.016], [0.020, 0.034, 0.036, 0.026, 0.017, 0.007, -0.010]))
            fall = float(np.interp(y, [1.478, 1.50, 1.54, 1.60, 1.66], [0.080, 0.100, 0.106, 0.098, 0.0])) * (1.0 + 0.10 * abs(math.cos(t / 2)) ** 2)
            wave = float(np.interp(y, [1.50, 1.56, 1.69, 1.73], [0.35, 1, 1, 0]))
            r = max(r + thick * (0.25 + 0.75 * edge), fall * (0.90 + 0.10 * edge)) + wave * 0.0062 * math.sin((1.748 - y) * 2 * math.pi / 0.062 + 1.1 * math.sin(2 * t) + 0.9 * abs(t - math.pi))
            r *= 1 + 0.016 * math.sin(23 * t + 9 * low) * (0.3 + low)
            points[i, j] = (math.sin(t) * r, y, middle[2] + math.cos(t) * r)
        swing = np.abs((np.linspace(0, 6, columns) + 1) % 2 - 1)
        uvs[i, :, 0], uvs[i, :, 1] = (22 + 118 * swing) / 900, 1 - (150 + 232 * low) / 900
    # The ends roll in towards the neck.
    for i in range(rows - 5, rows):
        k = (i - (rows - 6)) / 5
        points[i, :, 1] = points[rows - 6, :, 1] - 0.020 * math.sin(k * math.pi * 0.85)
        inward = points[rows - 6] - (0, 0, middle[2])
        inward[:, 1] = 0
        inward /= np.linalg.norm(inward, axis=1, keepdims=True)
        points[i, :, (0, 2)] = (points[rows - 6] - inward * 0.034 * (1 - math.cos(k * math.pi * 0.85)) / 2)[:, (0, 2)].T
    weights = [{"Bip01 Head": float(np.clip((p[1] - 1.47) / 0.07, 0.35, 1))} for p in points.reshape(-1, 3)]
    weights = [{"Bip01 Head": w["Bip01 Head"], **({"Bip01 Neck": 1 - w["Bip01 Head"]} if w["Bip01 Head"] < 0.999 else {})} for w in weights]
    return outward(grid(points, uvs, weights, thick=0.006), middle + (0, 1.62, 0)) | {"picture": "head"}


def short_cape(bones):
    """A cape of white fur that ends above the elbow, with a collar that stands up a little. Under it the fur lies in rounds, as the pelts were sewn."""
    rows = [(1.535, 0.092, 0.0), (1.520, 0.106, 0.05), (1.498, 0.130, 0.1), (1.482, 0.168, 0.15), (1.470, 0.206, 0.2), (1.452, 0.238, 0.3), (1.42, 0.264, 0.4), (1.38, 0.283, 0.55), (1.34, 0.297, 0.65), (1.30, 0.308, 0.75), (1.26, 0.317, 0.85), (1.22, 0.323, 0.95), (1.185, 0.322, 1.0), (1.165, 0.306, 1.0), (1.170, 0.288, 1.0)]
    columns = 97
    points, uvs, weights = np.zeros((len(rows), columns, 3)), np.zeros((len(rows), columns, 2)), []
    x0, y0, x1, y1 = FUR
    for i, (y, r, low) in enumerate(rows):
        gap = np.radians(np.interp(y, [1.165, 1.30, 1.42, 1.465, 1.50, 1.535], [26, 20, 12, 9, 22, 46]))
        a = np.linspace(gap, 2 * np.pi - gap, columns)
        folds = 1 + low * 0.035 * np.sin(9 * a + 0.6 * np.sin(2 * a)) + 0.022 * np.sin(y * 2 * np.pi / 0.085 + 0.5 * np.sin(5 * a)) * np.clip((1.47 - y) / 0.05, 0, 1)
        depth = np.interp(y, [1.165, 1.38, 1.47, 1.50, 1.535], [0.70, 0.62, 0.70, 0.92, 1.0])
        points[i, :, 0], points[i, :, 1], points[i, :, 2] = np.sin(a) * r * folds, y + 0.006 * np.sin(7 * a) * low, np.cos(a) * r * depth * folds - 0.012 - 0.020 * low
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(x0, x1, columns) / 900, 1 - (y0 + (y1 - y0) * i / (len(rows) - 1)) / 900
        side = np.sin(a)
        share = float(np.interp(y, [1.16, 1.30, 1.42, 1.47], [0.66, 0.62, 0.42, 0.0])) * np.clip((np.abs(side) - 0.35) / 0.5, 0, 1) ** 1.3
        for part, on_left in zip(share, side > 0):
            weights.append({"Bip01 Neck": 0.3, "Bip01 Spine2": 0.7} if y > 1.49 else {k: w for k, w in (("Bip01 L UpperArm" if on_left else "Bip01 R UpperArm", part), ("Bip01 Spine2", 1 - part)) if w > 1e-4})
    return points, uvs, weights


def tufts(points, weights, bones, rows, seed=3, many=900, long=(0.030, 0.052), cells=None):
    """Hair that stands out of a fur: small cards with a few strands on each, rooted in its skin and combed down."""
    r = np.random.default_rng(seed)
    along, down = np.gradient(points, axis=1), np.gradient(points, axis=0)
    normal = np.cross(along, down)
    normal /= np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-9)
    if (normal * (points - points.mean(axis=(0, 1)))).sum() < 0:
        normal = -normal
    area = np.linalg.norm(along, axis=2) * np.linalg.norm(down, axis=2)
    area[:rows[0]] = 0
    area[rows[1]:] = 0
    chosen = r.choice(area.size, many, p=area.reshape(-1) / area.sum())
    p, n, uv, f, w = [], [], [], [], []
    flat = weights
    for c in chosen:
        i, j = divmod(int(c), points.shape[1])
        at, out = points[i, j] + along[i, j] * r.uniform(-0.5, 0.5) + down[i, j] * r.uniform(-0.5, 0.5), normal[i, j]
        fall = down[i, j] / max(np.linalg.norm(down[i, j]), 1e-9)
        way = fall * r.uniform(0.7, 1.0) + out * r.uniform(0.35, 0.95) + np.cross(out, fall) * r.uniform(-0.35, 0.35)
        way /= np.linalg.norm(way)
        side = np.cross(way, out)
        side /= max(np.linalg.norm(side), 1e-9)
        size, wide, k = r.uniform(*long), r.uniform(0.030, 0.046) / 2, len(p)
        foot = at - out * 0.004
        bend = foot + way * size * 0.55 + out * 0.002
        tip = foot + way * size - out * size * 0.10 + fall * size * 0.10
        cell = int(r.integers(8))
        u0, v0, u1, v1 = cells[cell % len(cells)] if cells else ((cell % 4) * 0.25 + 0.01, (cell // 4) * 0.25 + 0.01, (cell % 4) * 0.25 + 0.24, (cell // 4) * 0.25 + 0.24)
        for row, q in enumerate((foot, bend, tip)):
            for s in (-1, 1):
                p.append(q + side * s * wide), uv.append((u0 + (u1 - u0) * (s + 1) / 2, 1 - (v0 + (v1 - v0) * row / 2))), w.append(flat[c])
                n.append(out * 0.8 + way * 0.35)
        f += [[k, k + 1, k + 3], [k, k + 3, k + 2], [k + 2, k + 3, k + 5], [k + 2, k + 5, k + 4]]
    n = np.array(n)
    return {"points": np.array(p), "normals": n / np.linalg.norm(n, axis=1, keepdims=True), "uvs": np.array(uv), "faces": np.array(f), "weights": w, "part": "loose"}


def jewels(places, sizes, swatch, weights, sides=10):
    """Small cut stones in one piece: eight-sided, flat on top, so that each side catches another lamp."""
    import stagekit as kit
    shape, normal, _, _, faces = kit.lathe([(0.001, -0.9), (0.62, -0.42), (1.0, 0.0), (0.62, 0.42), (0.001, 0.46)], sides, 1)
    p, n, f = [], [], []
    for at, size, way in zip(places, sizes, weights["ways"]):
        way = np.asarray(way, float) / np.linalg.norm(way)
        side = np.cross((0.0, 1.0, 0.0) if abs(way[1]) < 0.9 else (1.0, 0, 0), way)
        side /= np.linalg.norm(side)
        frame = np.stack([side, way, np.cross(side, way)], 1)
        f.append(faces + sum(len(q) for q in p)), p.append(shape @ frame.T * size + at), n.append(normal @ frame.T)
    points = np.concatenate(p)
    uv = np.tile(((swatch[0] + swatch[2]) / 1800, 1 - (swatch[1] + swatch[3]) / 1800), (len(points), 1))
    return {"points": points, "normals": np.concatenate(n), "uvs": uv, "faces": np.concatenate(f), "weights": [weights["bones"]] * len(points), "picture": "head", "part": "things"}


def ball_gown(world, where):
    """A skirt down to the ground. It falls from the waist in a few long folds and spreads behind her. `where` is the corner of the picture of the body with its cloth."""
    heights = np.array([1.06, 1.02, 0.97, 0.91, 0.84, 0.75, 0.64, 0.52, 0.40, 0.28, 0.17, 0.08, 0.025])
    columns, a = 109, np.linspace(-np.pi, np.pi, 109)
    points, uvs, weights = np.zeros((len(heights), columns, 3)), np.zeros((len(heights), columns, 2)), []
    for i, y in enumerate(heights):
        ring = next(r for r in (world[(np.abs(world[:, 1] - y) < reach) & (np.abs(world[:, 0]) < 0.30)] for reach in (0.025, 0.05, 0.10, 0.2)) if len(r) > 3)
        low = float(np.clip((1.0 - y) / 0.98, 0, 1))
        middle = (ring.min(axis=0) + ring.max(axis=0)) / 2
        turn, far = np.arctan2(ring[:, 0], ring[:, 2] - middle[2]), np.hypot(ring[:, 0], ring[:, 2] - middle[2])
        for j, t in enumerate(a):
            near = np.abs(np.angle(np.exp(1j * (turn - t)))) < 0.22
            body = far[near].max() if near.any() else 0.0
            fall = np.hypot(np.sin(t) * (0.178 + 0.125 * low ** 1.5), np.cos(t) * (0.135 + (0.135 + 0.10 * (np.cos(t) < 0)) * low ** 1.5))
            r = max(body + (0.007 if i else -0.010), fall * (1 if y < 0.95 else 0)) * (1 + low ** 1.3 * 0.060 * np.sin(9 * t + 0.7 * np.sin(2 * t)))
            points[i, j] = (np.sin(t) * r, y, middle[2] * (1 - 0.6 * low) + np.cos(t) * r)
            hip = float(np.interp(y, [0.58, 1.0], [0.28, 1.0]))
            knee = float(np.interp(y, [0.12, 0.55], [0.55, 0.0]))
            left = float(np.clip(0.5 + np.sin(t) * 0.75, 0, 1))
            bound = {"Bip01 Pelvis": hip * (1 - knee * 0.3), "Bip01 L Thigh": (1 - hip) * left * (1 - knee), "Bip01 R Thigh": (1 - hip) * (1 - left) * (1 - knee), "Bip01 L Calf": (1 - hip) * left * knee, "Bip01 R Calf": (1 - hip) * (1 - left) * knee}
            total = sum(bound.values())
            bound = dict(sorted(bound.items(), key=lambda b: -b[1])[:4])
            total = sum(bound.values())
            weights.append({k: w / total for k, w in bound.items() if w / total > 1e-3})
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(where[0], where[2], columns) / 900, 1 - (where[1] + (where[3] - where[1]) * i / (len(heights) - 1)) / 900
    return outward(grid(points, uvs, weights), np.array((0, 0.6, 0))) | {"picture": "body"}


def gown_and_fur(world, faces, bones):
    """What she wears over the dress: a skirt down to the ground, the cape, a necklace with a green stone, and a clip of diamonds in her hair."""
    out = [waves(world, faces)]
    out.append(ball_gown(world, (345, 614, 555, 674)))
    points, uvs, weights = short_cape(bones)
    fur = tufts(hung(points.copy(), weights, bones), weights, bones, (1, 13))
    out.append(outward(grid(hung(points, weights, bones), uvs, weights, thick=0.012), np.array((0, 1.35, -0.02))) | {"picture": "body"})
    out.append(fur)
    # A bow of satin holds it together in front.
    row = points[np.argmin(np.abs(points[:, :, 1].mean(1) - 1.365))]
    chest_front = row[np.argmax(row[:, 2])][2]
    for piece in bow((0, 0, 0), 0.30, SATIN, {"Bip01 Spine2": 1.0}):
        out.append({**piece, "points": piece["points"] * (1.25, 1.45, 1.2) + (0, 1.350, chest_front + 0.022)})

    # Stones round the neck, on the skin of the model, and a green one in front.
    chest = {"Bip01 Spine2": 0.55, "Bip01 Neck": 0.45}
    skin = world[np.unique(faces)]
    places, ways, sizes = [], [], []
    for t in np.linspace(-2.5, 2.5, 47):
        y = 1.486 - 0.040 * math.cos(t / 2) ** 6 - 0.006 * math.cos(t) + 0.014 * (abs(t) / 2.5)
        way = np.array((math.sin(t), 0.0, math.cos(t)))
        ring = skin[np.abs(skin[:, 1] - y) < 0.014]
        facing = ring[:, (0, 2)] @ way[[0, 2]]
        beside = np.abs(ring[:, 0] * way[2] - ring[:, 2] * way[0]) < 0.020
        r = facing[beside & (facing > 0)].max() if (beside & (facing > 0)).any() else 0.06
        places.append(way * (r + 0.0035) + (0, y, 0)), ways.append(way + (0, 0.25, 0)), sizes.append(0.0042 + 0.0016 * math.cos(t / 2) ** 4)
    out.append(jewels(places, sizes, DIAMOND, {"bones": chest, "ways": ways}))
    front = np.array(places[23])
    ring = [front + (0.0105 * math.sin(t), -0.014 + 0.0125 * math.cos(t), 0.0012) for t in np.linspace(0, 2 * math.pi, 15)[:-1]]
    out.append(jewels(ring, [0.0026] * 14, DIAMOND, {"bones": chest, "ways": [(0, 0.2, 1)] * 14}))
    out.append(jewels([front + (0, -0.014, 0.0015)], [0.0092], EMERALD, {"bones": chest, "ways": [(0, 0.2, 1)]}, sides=8))
    # The clip sits in the waves over her left temple.
    hair = out[0]["points"]
    spot_ = hair[np.argmin(np.linalg.norm(hair - np.array((0.088, 1.690, 0.035)), axis=1))]
    way = np.array((0.93, 0.25, 0.28))
    along, across = np.array((-0.10, -0.80, 0.55)), np.cross(way, (-0.10, -0.80, 0.55))
    clip = [spot_ + way * 0.004 + along * 0.0085 * (k - 2) + across * 0.0085 * (q - 0.5) for k in range(5) for q in range(2)]
    out.append(jewels(clip, [0.0046] * 10, DIAMOND, {"bones": {"Bip01 Head": 1.0}, "ways": [way] * 10}))
    drops = [world[np.argmin(np.linalg.norm(world - np.array((s * 0.074, 1.598, -0.004)), axis=1))] + (s * 0.004, -0.004, 0.002) for s in (-1, 1)]
    out.append(jewels(drops, [0.0058] * 2, DIAMOND, {"bones": {"Bip01 Head": 1.0}, "ways": [(s, 0, 0.5) for s in (-1, 1)]}))
    return out


def fur_strands(size=1024, colour=(0.93, 0.905, 0.86), seed=11):
    """Eight tufts of fur on a clear ground, in the upper half of a picture: strands that start together at the top and part towards their tips."""
    r, out = np.random.default_rng(seed), np.zeros((size, size, 4))
    out[:, :, :3] = np.array(colour) * 0.9
    cell = size // 4
    for k in range(8):
        x0, y0 = (k % 4) * cell, (k // 4) * cell
        for _ in range(46):
            start, lean, bend, long = r.uniform(0.18, 0.82), r.normal(0, 0.16), r.normal(0, 0.14), r.uniform(0.55, 0.97)
            tone = np.array(colour) * r.uniform(0.80, 1.06)
            t = np.linspace(0, long, int(cell * 1.4))
            x = (start + lean * t + bend * t ** 2) * cell
            wide = 2.3 * (1 - (t / long) ** 1.6) + 0.55
            for dx in range(-2, 3):
                px, py = (x + dx).astype(int), (t * cell).astype(int)
                fine = (px >= 4) & (px < cell - 4) & (py < cell - 2)
                cover = np.clip(wide - np.abs(x + dx - (x + dx).astype(int) + dx * 0.9) + 0.2, 0, 1)
                q = out[y0 + py[fine], x0 + px[fine]]
                c = cover[fine][:, None]
                q[:, :3] += (tone * (0.72 + 0.28 * np.minimum(1, t[fine] / 0.35))[:, None] - q[:, :3]) * c
                q[:, 3] = np.maximum(q[:, 3], c[:, 0])
                out[y0 + py[fine], x0 + px[fine]] = q
    return np.clip(out, 0, 1)


ALL |= {"iris": famous}
SEWN |= {"iris": gown_and_fur}
BODIES |= {"iris": "Female_Party_01"}
STUFF |= {"iris": {DIAMOND: (0.10, 0), EMERALD: (0.06, 0), SILVER: (0.20, 1), SATIN: (0.34, 0)}}
# Which triangles of the loose hair stay: those whose corner of the picture is the one with the lashes. Everything else there is made anew by LOOSE.
LASHES = {"iris": (690, 600, 900, 715)}
LOOSE = {"iris": fur_strands}
# Whose sewn pieces are fine enough already, so that they are not split again with the skin.
FINE = {"iris": True}
# How much cloth shines, where it is not what the model wore: corners of the picture of the body, and a gloss.
GLOSS = {"iris": [((295, 0, 605, 760), 0.40), ((0, 485, 290, 606), 0.02)]}


def dinner_hair(head, hair, colour, part=0.0):
    """Hair combed back flat with a little oil in it, as men wore it then. `part` is where it is divided, in 900ths from the middle."""
    n = 900
    v, u = np.mgrid[0:head.shape[0], 0:head.shape[1]]
    x, y = (u + 0.5) / head.shape[1] * n, (head.shape[0] - v - 0.5) / head.shape[0] * n
    strands = np.random.default_rng(37).random(4000)
    way = np.where(np.abs(x - 450) < 150, (x - part) * 2.1 + 0.35 * y * np.sign(x - 450 - part), x * 1.1 + y * 1.5)
    shade = 0.5 * strands[(way * 2.1).astype(int) % 4000] + 0.5 * strands[(way * 0.5).astype(int) % 4000]
    light = np.clip(head[:, :, :3].mean(axis=2) / 0.22, 0.5, 1.5)
    lay(head, hair, (0, 0, 0))
    head[:, :, :3] += (hair * (0.45 + 0.9 * shade ** 2) * light)[..., None] * np.asarray(colour)


def shaved(head, tone, amount=0.8):
    """Cheeks and chin of somebody who has been at the barber's an hour ago."""
    n = 900
    jaw = inside(head, [(a / n, b / n) for a, b in ((262, 318), (380, 345), (400, 322), (500, 322), (520, 345), (640, 318), (665, 420), (570, 500), (450, 525), (330, 500), (235, 420))], 24)
    lips = spot(head, 449, 364, 52, 20, 0.35)
    smooth, keep = blurred(head, 10), jaw * (1 - lips)
    head[:, :, :3] += (smooth - head[:, :, :3]) * (amount * keep)[..., None]
    lay(head, 0.5 * amount * keep, tone)


def announcer(head, body, uv, vertex, world):
    """The man with the microphone (A Star Is Born, 1937): a dinner jacket, and hair that lies flat."""
    n = 900
    shaved(head, (0.71, 0.53, 0.44), 0.9)
    # His side whiskers end where the ear begins.
    for side in (-1, 1):
        lay(head, 0.95 * inside(head, [((450 + side * a) / n, b / n) for a, b in ((158, 296), (202, 300), (200, 392), (160, 392))], 12), (0.72, 0.52, 0.43))
    light = head[:, :, :3].mean(axis=2)
    above = inside(head, [(a / n, b / n) for a, b in ((0, 0), (900, 0), (900, 440), (760, 430), (700, 262), (640, 280), (600, 262), (585, 200), (565, 148), (510, 118), (450, 112), (390, 120), (335, 148), (315, 200), (300, 262), (250, 280), (200, 262), (140, 430), (0, 440))], 10)
    dinner_hair(head, above * np.clip((0.47 - light) / 0.10, 0, 1), (0.105, 0.070, 0.050), part=62)
    light = body[:, :, :3].mean(axis=2)
    cloth = np.clip((0.26 - light) / 0.06, 0, 1)
    body[:, :, :3] *= (1 - 0.50 * cloth)[..., None]
    shirt = np.clip((light - 0.27) / 0.08, 0, 1) * (1 - box(body, 0, 735 / n, 1, 1))
    dye(body, shirt, (0.87, 0.86, 0.83), 0.62)
    for b in (455, 482, 510):  # studs in the shirt
        body[:, :, :3] *= (1 - 0.75 * spot(body, 450, b, 2.6, 2.6, 0.5))[..., None]
    # The lapels are of silk, and a handkerchief looks out of the pocket.
    lay(body, 0.9 * inside(body, [(a / n, b / n) for a, b in ((514, 470), (548, 468), (545, 482), (532, 487), (516, 482))], 2), (0.86, 0.85, 0.82))
    swatches(head, {SILK: (0.88, 0.87, 0.84), RIBBON: (0.018, 0.017, 0.018)})


def producer(head, body, uv, vertex, world):
    """Oliver Niles, who runs the studio (A Star Is Born, 1937): tails, a white tie, a top hat and yellow gloves."""
    n = 900
    shaved(head, (0.74, 0.53, 0.42), 0.55)
    white_waistcoat(body)
    light = body[:, :, :3].mean(axis=2)
    hands = (box(body, 0, 744 / n, 232 / n, 1) + box(body, 672 / n, 744 / n, 1, 1)) * np.clip((light - 0.20) / 0.08, 0, 1)
    dye(body, np.clip(hands, 0, 1), (0.80, 0.60, 0.27), 0.68)
    swatches(head, {SILK: (0.90, 0.89, 0.86), IRON: (0.020, 0.019, 0.021), RIBBON: (0.045, 0.043, 0.046), WAX: (0.93, 0.92, 0.88)})


def top_hat(world, faces, bones):
    """A hat of black silk, and a white tie."""
    head = {"Bip01 Head": 1.0}
    lean = np.array([[1, 0, 0], [0, np.cos(0.07), np.sin(0.07)], [0, -np.sin(0.07), np.cos(0.07)]]) @ np.diag((0.90, 1.0, 1.10))
    skull = world[np.unique(faces)]
    skull = skull[(skull[:, 1] > 1.66) & (np.abs(skull[:, 0]) < 0.11)]
    middle = np.array((0.0, skull[:, 1].max() - 0.074, (skull[:, 2].min() + skull[:, 2].max()) / 2))
    crown = [(0.1035, 0.0), (0.1020, 0.030), (0.0985, 0.085), (0.1030, 0.140), (0.1060, 0.152), (0.1040, 0.157), (0.060, 0.159), (0.001, 0.159)]
    brim = [(0.1035, 0.004), (0.1180, 0.000), (0.1340, 0.004), (0.1450, 0.013), (0.1475, 0.017), (0.1450, 0.0165), (0.1330, 0.001), (0.1170, -0.004), (0.0900, -0.003)]
    band = [(0.1046, 0.001), (0.1032, 0.030)]
    out = [spun(crown, middle, IRON, head, 40, tilt=lean, part="things"), spun(brim[::-1], middle, IRON, head, 40, tilt=lean, part="things"), spun(band, middle, RIBBON, head, 40, tilt=lean, part="things")]
    # The sides of the brim are rolled up a little.
    points = out[1]["points"]
    points[:, 1] += 0.020 * np.clip((np.hypot(points[:, 0], points[:, 2] - middle[2]) - 0.10) / 0.045, 0, 1) ** 1.5 * np.clip(np.abs(points[:, 0]) / 0.13, 0, 1) ** 2
    out += bow((0, 1.480, 0.090), 0.25, SILK, {"Bip01 Spine2": 0.6, "Bip01 Neck": 0.4})
    return out


def black_bow(world, faces, bones):
    return bow((0, 1.480, 0.090), 0.25, RIBBON, {"Bip01 Spine2": 0.6, "Bip01 Neck": 0.4})


BARE["hattie"] = [
    [(300, 205), (318, 168), (345, 140), (400, 128), (450, 122), (510, 118), (560, 138), (585, 190), (600, 245), (628, 290), (655, 296), (700, 296), (712, 390), (735, 455), (900, 450), (900, 545), (700, 560), (600, 620), (300, 620), (200, 560), (0, 545), (0, 450), (150, 462), (186, 400), (190, 300),
     (215, 270), (245, 300), (272, 295), (288, 250)],
    [(0, 535), (80, 535), (115, 590), (125, 640), (150, 715), (195, 760), (230, 757), (290, 770), (317, 840), (315, 900), (0, 900)]]
HAIR["hattie"] = (0.60, 0.585, 0.56)


def grandmother(head, body, uv, vertex, world):
    """Lettie (A Star Is Born, 1937): white hair, a long dress and a cape of dark red velvet, with a collar of grey fox."""
    n = 900
    h, w = body.shape[:2]
    light = body[:, :, :3].mean(axis=2)
    skin = (box(body, 0, 0, 182 / n, 240 / n) + box(body, 718 / n, 0, 1, 240 / n)) * np.clip((light - 0.35) / 0.1, 0, 1)
    dye(body, np.clip(1 - skin, 0, 1), (0.235, 0.018, 0.034), 0.27)
    lay(body, inside(body, [(a / n, b / n) for a, b in ((345, 20), (556, 20), (556, 384), (345, 384))], 8) * 0.85, (0.215, 0.016, 0.030))
    x0, y0, x1, y1 = FUR
    r = np.random.default_rng(8)
    fur = box(body, (x0 - 8) / n, (y0 - 6) / n, (x1 + 8) / n, (y1 + 6) / n)
    v, u = np.mgrid[0:h, 0:w]
    strokes = r.random((h // 7 + 2, w + 8))
    at = strokes[(v + (strokes[0, u] * 31).astype(int)) // 7 % (h // 7), u] * 0.65 + strokes[(v // 13) % (h // 7), u // 3] * 0.35
    bands = 0.5 + 0.5 * np.sin(u / w * n * 2 * np.pi / 37)
    lay(body, fur, (0, 0, 0))
    body[:, :, :3] += (fur * (0.10 + 0.62 * at ** 1.6 * (0.45 + 0.55 * bands)))[..., None] * np.array((1.0, 0.985, 0.97))
    # Seventy years: less blood in the lips, lines beside the mouth and under the eyes.
    grey = head[:, :, :3] @ np.array((0.3, 0.55, 0.15))
    hair = hair_of("hattie", head)
    for c, tone in enumerate((1.14, 0.985, 0.86)):
        head[:, :, c] += (grey * tone - head[:, :, c]) * 0.35 * (1 - hair)
    lay(head, 0.6 * spot(head, 450, 366, 52, 24, 0.5), (0.58, 0.33, 0.29))
    for side in (-1, 1):
        for a, b, c, d, wide in ((40, 318, 66, 372, 5), (44, 272, 84, 276, 4), (40, 284, 80, 292, 4), (112, 250, 134, 244, 3), (112, 256, 134, 262, 3), (30, 398, 52, 420, 4)):
            lay(head, 0.34 * inside(head, [((450 + side * a) / n, b / n), ((450 + side * c) / n, d / n), ((450 + side * c) / n, (d + wide) / n), ((450 + side * a) / n, (b + wide) / n)], 7), (0.42, 0.25, 0.20))
    tint_hair(head, hair, HAIR["hattie"])


def fox_and_velvet(world, faces, bones):
    """Her long dress, the cape over it, and round her shoulders a collar of fur as thick as an arm."""
    out = [ball_gown(world, (350, 30, 550, 330)), cape(bones) | {"picture": "body"}]
    rows, columns = 13, 73
    gap = 0.34
    a, b = np.linspace(gap, 2 * np.pi - gap, columns), np.linspace(-0.4, 2 * np.pi - 0.4, rows)
    points, uvs, weights = np.zeros((rows, columns, 3)), np.zeros((rows, columns, 2)), []
    for i, t in enumerate(b):
        thick = 0.050 * (1 + 0.10 * np.sin(11 * a)) * np.clip((a - gap + 0.25) / 0.5, 0.35, 1) * np.clip((2 * np.pi - gap + 0.25 - a) / 0.5, 0.35, 1)
        r, y = 0.150 + 0.012 * np.cos(a) + thick * np.cos(t), 1.492 + 0.022 * (1 - np.cos(a)) / 2 - 0.055 * np.clip(np.cos(a), 0, 1) ** 2 + thick * 0.95 * np.sin(t)
        points[i] = np.stack([np.sin(a) * r * 1.12, y, np.cos(a) * r * 0.86 - 0.015], -1)
        uvs[i, :, 0], uvs[i, :, 1] = np.linspace(FUR[0], FUR[2], columns) / 900, 1 - (FUR[1] + (FUR[3] - FUR[1]) * i / (rows - 1)) / 900
        weights += [{"Bip01 Neck": 0.25, "Bip01 Spine2": 0.75}] * columns
    out.append(outward(grid(points, uvs, weights, thick=0.006), np.array((0, 1.49, -0.015))) | {"picture": "body"})
    strands = [(0.262, 0.175, 0.322, 0.36), (0.322, 0.175, 0.385, 0.36), (0.148, 0.20, 0.205, 0.40)]
    out.append(tufts(points, weights, bones, (0, rows), seed=5, many=700, long=(0.034, 0.060), cells=strands))
    return out


ALL |= {"hugo": announcer, "edgar": producer, "hattie": grandmother}
SEWN |= {"hugo": black_bow, "edgar": top_hat, "hattie": fox_and_velvet}
BODIES |= {"hugo": "Business_Male_03", "edgar": "Business_Male_03"}
GONE |= {"hugo": GONE["magnus"], "edgar": GONE["magnus"]}
FINE |= {"hugo": True, "edgar": True, "hattie": True}
STUFF |= {"hugo": {RIBBON: (0.42, 0), SILK: (0.55, 0)}, "edgar": {IRON: (0.24, 0), RIBBON: (0.55, 0), SILK: (0.55, 0), WAX: (0.7, 0)}}
# Glasses and whatever else of a model nobody wore then: parts of it whose name holds this word.
WITHOUT = {"hattie": "glasses"}
