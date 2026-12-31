"""Clothes for the people of real films, painted and tailored on what an actor's model came with.

A costume gets the pictures of head and body (bottom row first, as Blender reads them), the corners of the model with their
place in the picture, and the points of the model. It changes them in place. Places are fractions of the picture, from its
top left corner, the way one sees it in a picture viewer.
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
    x, y = uv[:, 0] * n, (1 - uv[:, 1]) * n
    is_cap = ((x > 100) & (x < 782) & (y > 566) & (y < 700)) | (np.hypot(x - 768, y - 775) < 140)
    cap = np.unique(vertex[is_cap])
    foot = world[cap, 1].min()
    world[cap, 1] = foot + (world[cap, 1] - foot) * 1.95


ALL = {"Business_Male_06": director, "Male_Adult_15": haji}
