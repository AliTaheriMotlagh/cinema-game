"""Pictures for the sets, painted with arithmetic: a rug, glazed tiles, coloured glass, chalk on a blackboard, children's
drawings and two signs. They are made here from scratch, so they carry nobody else's licence.

A picture is a sheet of colour as wide as `w / h` and one high, with its corner at the top left.
"""
import math
import pathlib
import random

import bpy
import numpy as np

CREAM, NAVY, MADDER, GOLD, ROSE, TEAL = (0.86, 0.79, 0.64), (0.075, 0.09, 0.19), (0.45, 0.07, 0.065), (0.72, 0.5, 0.2), (0.75, 0.42, 0.36), (0.13, 0.33, 0.35)


class Picture:
    def __init__(self, w, h, colour, seed=1):
        self.w, self.h, self.random, self.dice = w, h, random.Random(seed), np.random.default_rng(seed)
        self.p = np.tile(np.asarray(colour, np.float64), (h, w, 1))
        y, x = np.mgrid[0:h, 0:w]
        self.x, self.y = (x + 0.5) / h, (y + 0.5) / h

    def cover(self, amount, colour):
        """Paint of one colour, thick where `amount` is 1."""
        self.p += (np.asarray(colour, float) - self.p) * np.clip(amount, 0, 1)[..., None]

    def edge(self, distance, soft=1.2):
        """1 inside of a shape (where the distance to its rim is negative), 0 outside."""
        return np.clip(0.5 - distance * self.h / soft, 0, 1)

    def near(self, points, reach):
        """The part of the sheet round some points."""
        xs, ys = [p[0] for p in points], [p[1] for p in points]
        return (slice(max(0, int((min(ys) - reach) * self.h)), max(0, int((max(ys) + reach) * self.h) + 1)),
                slice(max(0, int((min(xs) - reach) * self.h)), max(0, int((max(xs) + reach) * self.h) + 1)))

    def line(self, points, width, colour, rough=0.0, soft=1.2):
        """A stroke through points. `rough` lets the paper show, as chalk and crayon do."""
        for a, b in zip(points, points[1:]):
            window = self.near((a, b), width)
            x, y = self.x[window], self.y[window]
            if not x.size:
                continue
            dx, dy = b[0] - a[0], b[1] - a[1]
            t = np.clip(((x - a[0]) * dx + (y - a[1]) * dy) / max(dx * dx + dy * dy, 1e-12), 0, 1)
            cover = np.clip(0.5 - (np.hypot(x - a[0] - t * dx, y - a[1] - t * dy) - width / 2) * self.h / soft, 0, 1)
            if rough:
                cover = cover * (self.dice.random(cover.shape) > rough)
            self.p[window] += (np.asarray(colour, float) - self.p[window]) * cover[..., None]

    def curve(self, f, steps=40):
        return [f(i / steps) for i in range(steps + 1)]

    def ring(self, cx, cy, r, width, colour, rough=0.0, start=0.0, turn=1.0, squash=1.0):
        self.line([(cx + r * math.cos((start + turn * i / 40) * 2 * math.pi), cy + r * squash * math.sin((start + turn * i / 40) * 2 * math.pi)) for i in range(41)], width, colour, rough)

    def disc(self, cx, cy, r, colour, squash=1.0, soft=1.2):
        window = self.near(((cx - r, cy - r * squash), (cx + r, cy + r * squash)), 0.01)
        x, y = self.x[window], self.y[window]
        cover = np.clip(0.5 - (np.hypot(x - cx, (y - cy) / squash) - r) * self.h / soft, 0, 1)
        self.p[window] += (np.asarray(colour, float) - self.p[window]) * cover[..., None]

    def shape(self, points, colour, amount=1.0):
        """A filled outline."""
        window = self.near(points, 0.002)
        x, y = self.x[window], self.y[window]
        inside = np.zeros(x.shape, bool)
        for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
            if ay != by:
                inside ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay) + ax)
        self.p[window] += (np.asarray(colour, float) - self.p[window]) * (inside * amount)[..., None]

    def scribble(self, points, colour, pitch=0.012, width=0.007, rough=0.35):
        """An outline that a child has filled in with a crayon."""
        ys = [p[1] for p in points]
        y = min(ys) + pitch / 2
        while y < max(ys):
            cuts = sorted((bx - ax) * (y - ay) / (by - ay) + ax for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]) if (ay > y) != (by > y))
            for a, b in zip(cuts[::2], cuts[1::2]):
                self.line([(a, y + self.random.uniform(-1, 1) * pitch * 0.6), (b, y + self.random.uniform(-1, 1) * pitch * 0.6)], width, colour, rough)
            y += pitch
        self.line(points + points[:1], width * 0.9, tuple(c * 0.6 for c in colour), rough * 0.5)

    def noise(self, cells, seed=0):
        """Soft clouds between 0 and 1."""
        out, total, dice = np.zeros(self.x.shape), 0.0, np.random.default_rng(seed)
        for octave in range(4):
            n, share = cells * 2 ** octave, 0.5 ** octave
            grid = dice.random((n + 2, int(n * self.w / self.h) + 3))
            gx, gy = self.x * n, self.y * n
            ix, iy = gx.astype(int), gy.astype(int)
            fx, fy = gx - ix, gy - iy
            fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
            top, low = grid[iy, ix] * (1 - fx) + grid[iy, ix + 1] * fx, grid[iy + 1, ix] * (1 - fx) + grid[iy + 1, ix + 1] * fx
            out += (top * (1 - fy) + low * fy) * share
            total += share
        return out / total

    def digits(self, text, x, y, size, width, colour, rough=0.35, shaky=0.03):
        """Numbers and signs in one stroke of chalk each."""
        r = self.random
        for c in text:
            for stroke in STROKES.get(c, ()):
                self.line([(x + (px + r.uniform(-shaky, shaky)) * size * 0.55, y + (py + r.uniform(-shaky, shaky)) * size) for px, py in stroke], width, colour, rough)
            x += size * (0.36 if c in ".1 " else 0.74)
        return x

    def save(self, path):
        data = np.ones((self.h, self.w, 4), np.float32)
        data[:, :, :3] = np.clip(self.p, 0, 1)[::-1]
        out = bpy.data.images.new("painting", self.w, self.h, alpha=False)
        out.colorspace_settings.name = "Non-Color"
        out.pixels.foreach_set(data.ravel())
        out.filepath_raw, out.file_format = str(path), "PNG"
        out.save()
        bpy.data.images.remove(out)
        return path


def arc(cx, cy, rx, ry, a, b, n=14):
    return [(cx + rx * math.cos(math.radians(a + (b - a) * i / n)), cy + ry * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


STROKES = {
    "0": [arc(0.5, 0.5, 0.4, 0.5, 0, 360)], "1": [[(0.25, 0.2), (0.5, 0), (0.5, 1)]], "2": [arc(0.5, 0.28, 0.4, 0.28, 180, 390) + [(0.1, 1), (0.95, 1)]],
    "3": [arc(0.45, 0.25, 0.38, 0.25, 200, 450) + arc(0.45, 0.74, 0.42, 0.26, -90, 160)], "4": [[(0.62, 0), (0.05, 0.68), (0.95, 0.68)], [(0.7, 0.42), (0.7, 1)]],
    "5": [[(0.88, 0), (0.22, 0), (0.16, 0.45)] + arc(0.46, 0.69, 0.42, 0.31, -140, 150)], "6": [[(0.75, 0.02), (0.2, 0.5)] + arc(0.5, 0.72, 0.38, 0.28, 190, 540)],
    "7": [[(0.08, 0), (0.92, 0), (0.4, 1)], [(0.3, 0.5), (0.82, 0.5)]], "8": [arc(0.5, 0.26, 0.34, 0.26, 90, 450), arc(0.5, 0.76, 0.42, 0.24, -90, 270)],
    "9": [arc(0.48, 0.28, 0.38, 0.28, 0, 360), [(0.86, 0.28), (0.7, 1)]], "+": [[(0.1, 0.55), (0.9, 0.55)], [(0.5, 0.25), (0.5, 0.85)]], "-": [[(0.12, 0.55), (0.88, 0.55)]],
    "=": [[(0.1, 0.42), (0.9, 0.42)], [(0.1, 0.68), (0.9, 0.68)]], "x": [[(0.18, 0.3), (0.82, 0.85)], [(0.82, 0.3), (0.18, 0.85)]], ".": [[(0.3, 0.96), (0.32, 1)]], ":": [[(0.5, 0.35), (0.5, 0.38)], [(0.5, 0.78), (0.5, 0.81)]],
    "?": [arc(0.5, 0.26, 0.34, 0.26, 190, 430) + [(0.5, 0.72)], [(0.5, 0.95), (0.5, 0.98)]],
}


def rug():
    """A hand-knotted rug: a medallion on madder red, four corners, a broad blue border between two narrow ones."""
    k = Picture(832, 1248, MADDER, 4)
    wide = k.w / k.h
    u, v = np.abs(k.x / wide * 2 - 1), np.abs(k.y * 3 - 1.5)  # half a width is 1, half a length 1.5
    side, end = 1 - u, 1.5 - v
    d = np.minimum(side, end)
    along = np.where(side < end, v, u)

    def inside(distance, soft=0.006):
        return np.clip(0.5 - distance / soft, 0, 1)

    def flowers(px, py, pitch_x, pitch_y, size, petals, colour, heart, where, shift=0.0):
        row = np.floor(py / pitch_y)
        lx, ly = (px + shift * (row % 2)) % pitch_x - pitch_x / 2, py % pitch_y - pitch_y / 2
        r, a = np.hypot(lx, ly), np.arctan2(ly, lx)
        k.cover(inside(r - size * (0.72 + 0.28 * np.cos(petals * a))) * where, colour)
        k.cover(inside(r - size * 0.3) * where, heart)

    field = (d > 0.33).astype(float)
    # Vines: thin lines that wind between the flowers.
    for f, c in ((np.sin(u * 13 + 1.3 * np.sin(v * 7)) * np.cos(v * 11 - 0.8 * np.cos(u * 9)), TEAL), (np.sin(u * 9 - v * 6) + np.cos(v * 13 + u * 5) * 0.8, GOLD)):
        k.cover(np.clip(1 - np.abs(f - 0.12) / 0.075, 0, 1) * field * 0.75, c)
    flowers(u + 0.09, v + 0.1, 0.18, 0.2, 0.052, 6, CREAM, GOLD, field, 0.09)
    flowers(u + 0.0, v + 0.0, 0.18, 0.2, 0.034, 5, ROSE, NAVY, field, 0.09)

    def medallion(px, py, a, b, lobes, depth):
        angle = np.arctan2(py / b, px / a)
        return np.hypot(px / a, py / b) / (1 + depth * np.abs(np.cos(lobes * angle)) ** 0.7) - 1

    m = medallion(u, v, 0.4, 0.66, 8, 0.13)
    for limit, c in ((0.07, GOLD), (0.03, NAVY)):
        k.cover(inside(m - limit, 0.02) * field, c)
    ring = ((m < -0.02) & (m > -0.42)).astype(float)
    flowers(np.arctan2(v / 0.66, u / 0.4) + 0.196, np.hypot(u / 0.4, v / 0.66) + 0.02, 0.3927, 0.27, 0.075, 6, CREAM, MADDER, ring)
    for limit, c in ((-0.44, GOLD), (-0.47, MADDER), (-0.72, GOLD), (-0.75, CREAM), (-0.88, NAVY)):
        k.cover(inside(m - limit, 0.02), c)
    for y, a, b in ((0.86, 0.1, 0.13), (1.06, 0.05, 0.07)):
        p = medallion(u, v - y, a, b, 4, 0.18)
        for limit, c in ((0.12, GOLD), (0.0, NAVY), (-0.5, CREAM)):
            k.cover(inside(p - limit, 0.05) * field, c)
    corner = medallion(0.67 - u, 1.17 - v, 0.33, 0.45, 8, 0.12)
    for limit, c in ((0.08, GOLD), (0.03, TEAL)):
        k.cover(inside(corner - limit, 0.02) * field, c)
    flowers(u + 0.02, v + 0.05, 0.13, 0.13, 0.042, 6, CREAM, MADDER, field * (corner < -0.04))
    # The borders.
    for low, high, c in ((0.29, 0.33, GOLD), (0.09, 0.29, NAVY), (0.05, 0.09, GOLD), (0.0, 0.05, NAVY)):
        k.cover(((d >= low) & (d < high)).astype(float), c)
    broad = ((d > 0.1) & (d < 0.28)).astype(float)
    k.cover(np.clip(1 - np.abs(d - 0.19 - 0.045 * np.sin(along * 2 * math.pi / 0.25)) / 0.007, 0, 1) * broad, ROSE)
    for shift, size, petals, c, heart in ((0.0, 0.07, 8, MADDER, CREAM), (0.125, 0.045, 6, CREAM, GOLD)):
        px = (along + shift) % 0.25 - 0.125
        r, a = np.hypot(px, d - 0.19), np.arctan2(d - 0.19, px)
        k.cover(inside(r - size * (0.78 + 0.22 * np.cos(petals * a))) * broad, c)
        k.cover(inside(r - size * 0.42) * broad, heart)
    for middle, pitch in ((0.31, 0.07), (0.07, 0.07)):
        k.cover(inside(np.abs(along % pitch - pitch / 2) + np.abs(d - middle) - 0.013), MADDER if middle > 0.2 else NAVY)
    # Wool from many dye baths, and many feet.
    bath = np.repeat(k.dice.random(k.h // 26 + 2), 26)[:k.h]
    bath = np.convolve(np.pad(bath, 6, "edge"), np.ones(13) / 13, "valid")[:k.h]
    k.p *= (0.88 + 0.2 * bath)[:, None, None] * (0.9 + 0.2 * k.dice.random((k.h, k.w)))[..., None] * (0.86 + 0.28 * k.noise(3, 8))[..., None]
    return k


def star_tiles():
    """Glazed tiles: eight-pointed stars in turquoise, and white crosses between them with a blue flower."""
    k = Picture(512, 512, (0.8, 0.82, 0.78), 9)
    cells = 4
    x, y = k.x * cells % 1 - 0.5, k.y * cells % 1 - 0.5
    square = np.maximum(np.abs(x), np.abs(y)) - 0.345
    diamond = (np.abs(x) + np.abs(y)) / math.sqrt(2) - 0.345
    star = np.minimum(square, diamond)
    tone = np.random.default_rng(3).random((cells, cells))[(k.y * cells).astype(int), (k.x * cells).astype(int)]
    k.cover(k.edge(star / cells), (0.02, 0.36, 0.4))
    k.p *= (0.8 + 0.35 * tone)[..., None]
    r, a = np.hypot(x, y), np.arctan2(y, x)
    k.cover(k.edge((r - 0.2 * (0.7 + 0.3 * np.cos(8 * a))) / cells), (0.86, 0.85, 0.78))
    k.cover(k.edge((r - 0.085) / cells), (0.05, 0.12, 0.42))
    cx, cy = (x + 0.5 + 0.5) % 1 - 0.5, (y + 0.5 + 0.5) % 1 - 0.5
    r, a = np.hypot(cx, cy), np.arctan2(cy, cx)
    k.cover(k.edge((r - 0.13 * (0.6 + 0.4 * np.cos(4 * a))) / cells), (0.06, 0.16, 0.48))
    k.cover(np.clip(1 - np.abs(star) / 0.012, 0, 1) * 0.9, (0.33, 0.3, 0.26))
    k.p *= (0.86 + 0.24 * k.noise(5, 2))[..., None]
    return k


def coloured_glass():
    """One leaf of a window of coloured glass between thin wooden bars."""
    k = Picture(384, 768, (0.02, 0.015, 0.01), 5)
    columns, rows = 4, 8
    x, y = k.x / (k.w / k.h) * columns, k.y * rows
    ix, iy, fx, fy = x.astype(int), y.astype(int), x % 1 - 0.5, y % 1 - 0.5
    red, blue, amber, green, clear = np.array([(0.95, 0.1, 0.05), (0.05, 0.2, 0.92), (0.98, 0.6, 0.07), (0.05, 0.55, 0.2), (0.98, 0.88, 0.66)])
    diamond = np.abs(fx) + np.abs(fy) - 0.33
    even, second = ((ix + iy) % 2 == 0)[..., None], (iy % 4 >= 2)[..., None]
    middle = np.where(even, np.where(second, clear, blue), np.where(second, red, green))
    corner = np.where(even, np.where(second, red, amber), np.where(second, blue, clear))
    k.p = np.where((diamond < 0)[..., None], middle, corner) * (0.7 + 0.45 * k.noise(9, 4))[..., None]
    bars = np.minimum(np.minimum(0.5 - np.abs(fx), 0.5 - np.abs(fy)), np.abs(diamond) * 0.7)
    k.cover(np.clip((0.045 - bars) * 40, 0, 1), (0.012, 0.009, 0.006))
    rim = np.minimum(np.minimum(k.x, k.w / k.h - k.x), np.minimum(k.y, 1 - k.y))
    k.cover((rim < 0.02).astype(float), (0.012, 0.009, 0.006))
    return k


def blackboard():
    """What is left of a day at school: sums, a triangle, a sun with its planets, and a boat that nobody wiped off."""
    k = Picture(1536, 576, (0.055, 0.1, 0.082), 6)
    chalk, yellow, rose, blue = (0.86, 0.87, 0.82), (0.9, 0.78, 0.36), (0.88, 0.52, 0.5), (0.5, 0.68, 0.86)
    k.p += (0.1 * np.clip(k.noise(3, 3) - 0.42, 0, 1) + 0.05 * np.clip(k.noise(14, 5) - 0.5, 0, 1))[..., None]
    for x, y, a, b in ((0.35, 0.6, 0.5, 0.2), (1.5, 0.25, 0.45, 0.3), (2.2, 0.7, 0.4, 0.2)):
        cloud = np.clip(1 - np.hypot((k.x - x) / a, (k.y - y) / b), 0, 1) * k.noise(8, 7)
        k.p += (0.09 * cloud)[..., None]
    for i, (row, answer) in enumerate((("7 x 8 = ", "56"), ("6 x 9 = ", "54"), ("8 x 12 = ", "96"), ("9 x 9 = ", "?"))):
        x = k.digits(row, 0.1, 0.13 + i * 0.2, 0.105, 0.008, chalk)
        k.digits(answer, x, 0.13 + i * 0.2, 0.105, 0.009, yellow)
    k.line([(0.78, 0.08), (0.78, 0.92)], 0.006, chalk, 0.5)
    # A triangle and what belongs to it.
    a, b, c = (0.92, 0.82), (1.42, 0.82), (0.92, 0.42)
    k.line([a, b, c, a], 0.008, chalk, 0.3)
    k.line([(0.92, 0.77), (0.97, 0.77), (0.97, 0.82)], 0.006, rose, 0.3)
    k.digits("3", 0.85, 0.58, 0.075, 0.007, rose), k.digits("4", 1.14, 0.86, 0.075, 0.007, rose), k.digits("5", 1.2, 0.54, 0.075, 0.007, yellow)
    k.digits("9+16=25", 0.92, 0.16, 0.1, 0.008, chalk)
    k.line([(0.9, 0.31), (1.42, 0.31)], 0.006, yellow, 0.35)
    # The sun and who goes round it.
    k.ring(1.92, 0.5, 0.075, 0.02, yellow, 0.25)
    for i in range(12):
        t = i * math.pi / 6
        k.line([(1.92 + 0.105 * math.cos(t), 0.5 + 0.105 * math.sin(t)), (1.92 + 0.135 * math.cos(t), 0.5 + 0.135 * math.sin(t))], 0.008, yellow, 0.35)
    for r, at, size, colour in ((0.2, 0.6, 0.014, rose), (0.29, 2.5, 0.022, blue), (0.385, 5.3, 0.034, chalk)):
        k.ring(1.92, 0.5, r, 0.004, chalk, 0.55, squash=0.9)
        k.ring(1.92 + r * math.cos(at), 0.5 + r * 0.9 * math.sin(at), size, 0.012, colour, 0.2)
    k.line([(1.92 + 0.385 * math.cos(5.3) - 0.06, 0.5 + 0.385 * 0.9 * math.sin(5.3) + 0.015), (1.92 + 0.385 * math.cos(5.3) + 0.06, 0.5 + 0.385 * 0.9 * math.sin(5.3) - 0.015)], 0.006, chalk, 0.3)
    # Somebody could draw boats.
    k.line([(2.38, 0.8), (2.58, 0.8), (2.54, 0.87), (2.42, 0.87), (2.38, 0.8)], 0.007, blue, 0.3)
    k.line([(2.48, 0.8), (2.48, 0.62), (2.56, 0.77), (2.48, 0.77)], 0.007, chalk, 0.3)
    k.line([(2.32 + i * 0.02, 0.91 + 0.008 * math.sin(i * 1.3)) for i in range(17)], 0.006, blue, 0.4)
    return k


def menu_board():
    """The board behind the counter: a cup, a croissant, a slice of cake, and what they cost."""
    k = Picture(1024, 448, (0.045, 0.05, 0.05), 12)
    chalk, yellow, rose = (0.9, 0.89, 0.83), (0.93, 0.76, 0.36), (0.9, 0.55, 0.5)
    k.p += (0.07 * np.clip(k.noise(4, 3) - 0.45, 0, 1))[..., None]
    k.line([(0.05, 0.06), (2.23, 0.06), (2.23, 0.94), (0.05, 0.94), (0.05, 0.06)], 0.007, chalk, 0.35)

    def cup(x, y, s, colour):
        k.line([(x - 0.6 * s, y), (x + 0.6 * s, y), (x + 0.45 * s, y + 0.7 * s), (x - 0.45 * s, y + 0.7 * s), (x - 0.6 * s, y)], 0.011, colour, 0.25)
        k.ring(x + 0.7 * s, y + 0.27 * s, 0.2 * s, 0.01, colour, 0.25)
        k.line([(x - 0.85 * s, y + 0.8 * s), (x + 0.85 * s, y + 0.8 * s)], 0.011, colour, 0.25)
        for dx in (-0.25, 0.05, 0.35):
            k.line([(x + dx * s + 0.06 * s * math.sin(i * 0.9), y - 0.12 * s - i * 0.05 * s) for i in range(11)], 0.007, colour, 0.35)

    cup(0.43, 0.42, 0.26, chalk)
    rows = ((0.9, 0.16, "2.5", 1), (0.9, 0.35, "3.2", 2), (0.9, 0.54, "3.8", 3))
    for x, y, price, cups in rows:
        for i in range(cups):
            k.line([(x + i * 0.13, y), (x + 0.09 + i * 0.13, y), (x + 0.075 + i * 0.13, y + 0.075), (x + 0.015 + i * 0.13, y + 0.075), (x + i * 0.13, y)], 0.008, yellow, 0.25)
        k.line([(x + 0.42, y + 0.08), (x + 0.64, y + 0.08)], 0.004, chalk, 0.75)
        k.digits(price, x + 0.68, y - 0.02, 0.1, 0.009, chalk, 0.25)
    # The croissant and the cake.
    k.line(arc(1.98, 0.36, 0.17, 0.15, 190, 350) + arc(1.98, 0.38, 0.1, 0.05, 350, 190), 0.01, yellow, 0.25)
    for t in (220, 250, 290, 320):
        k.line([(1.98 + 0.17 * math.cos(math.radians(t)), 0.36 + 0.15 * math.sin(math.radians(t))), (1.98 + 0.1 * math.cos(math.radians(t)), 0.36 + 0.06 * math.sin(math.radians(t)))], 0.007, yellow, 0.3)
    k.digits("2", 1.93, 0.44, 0.085, 0.009, chalk, 0.25)
    k.line([(1.82, 0.72), (2.12, 0.66), (2.12, 0.8), (1.82, 0.86), (1.82, 0.72), (2.02, 0.62), (2.12, 0.66)], 0.01, rose, 0.25)
    k.line([(1.82, 0.79), (2.12, 0.73)], 0.007, chalk, 0.3)
    k.digits("4", 1.66, 0.72, 0.085, 0.009, chalk, 0.25)
    k.line([(0.9 + i * 0.02, 0.76 + 0.012 * math.sin(i * 0.9)) for i in range(34)], 0.007, rose, 0.35)
    return k


def drawings():
    """Six sheets that hang in a classroom, three in a row. The first shows somebody with a telephone at each ear."""
    k = Picture(1152, 768, (0.9, 0.89, 0.85), 21)
    r, red, blue, green, yellow, brown, black, skin = k.random, (0.8, 0.13, 0.1), (0.13, 0.27, 0.72), (0.18, 0.5, 0.18), (0.95, 0.75, 0.12), (0.42, 0.24, 0.1), (0.08, 0.08, 0.1), (0.93, 0.7, 0.55)
    for i in range(6):
        x, y = i % 3 * 0.5, i // 3 * 0.5
        k.cover(((k.x >= x) & (k.x < x + 0.5) & (k.y >= y) & (k.y < y + 0.5)).astype(float), ((0.93, 0.92, 0.88), (0.95, 0.91, 0.78), (0.86, 0.91, 0.94), (0.94, 0.94, 0.93), (0.93, 0.9, 0.86), (0.89, 0.93, 0.87))[i])

    def person(x, y, s, dress, hair, arms=((-0.5, 0.35), (0.5, 0.35))):
        k.scribble([(x - 0.3 * s, y + 1.25 * s), (x + 0.3 * s, y + 1.25 * s), (x + 0.12 * s, y + 0.42 * s), (x - 0.12 * s, y + 0.42 * s)], dress)
        for side in (-1, 1):
            k.line([(x + side * 0.12 * s, y + 1.25 * s), (x + side * 0.14 * s, y + 1.65 * s), (x + side * 0.24 * s, y + 1.65 * s)], 0.008, black, 0.2)
        for (ax, ay), side in zip(arms, (-1, 1)):
            k.line([(x + side * 0.12 * s, y + 0.5 * s), (x + side * 0.42 * s, y + 0.62 * s if ay < 0.3 else y + 0.75 * s), (x + ax * s, y + ay * s)], 0.009, skin, 0.15)
        k.disc(x, y + 0.12 * s, 0.24 * s, skin)
        k.ring(x, y + 0.12 * s, 0.24 * s, 0.006, brown, 0.2)
        for j in range(9):
            t = math.pi * (1 + j / 8)
            k.line([(x + 0.23 * s * math.cos(t), y + 0.12 * s + 0.23 * s * math.sin(t)), (x + 0.33 * s * math.cos(t), y + 0.13 * s + 0.31 * s * math.sin(t) + r.uniform(0, 0.03))], 0.011, hair, 0.2)
        for side in (-1, 1):
            k.disc(x + side * 0.08 * s, y + 0.08 * s, 0.022 * s + 0.002, black)
        k.line(arc(x, y + 0.14 * s, 0.1 * s, 0.09 * s, 20, 160), 0.006, red, 0.1)

    def sun(x, y, s):
        k.disc(x, y, s, yellow)
        for j in range(9):
            t = j * math.pi / 4.5
            k.line([(x + s * 1.25 * math.cos(t), y + s * 1.25 * math.sin(t)), (x + s * 1.8 * math.cos(t), y + s * 1.8 * math.sin(t))], 0.007, yellow, 0.2)

    def grass(x, y):
        for j in range(44):
            k.line([(x + 0.01 + j * 0.011, y), (x + 0.012 + j * 0.011, y - r.uniform(0.012, 0.03))], 0.006, green, 0.2)

    # 1: her with two telephones, in front of a long black car.
    person(0.2, 0.13, 0.19, black, brown, ((-0.3, 0.12), (0.3, 0.12)))
    for side in (-1, 1):
        k.shape([(0.2 + side * 0.052, 0.12), (0.2 + side * 0.075, 0.12), (0.2 + side * 0.075, 0.175), (0.2 + side * 0.052, 0.175)], blue if side < 0 else red)
    k.line([(0.17, 0.146), (0.23, 0.146)], 0.014, black)
    k.scribble([(0.3, 0.42), (0.3, 0.36), (0.35, 0.35), (0.37, 0.31), (0.44, 0.31), (0.46, 0.36), (0.49, 0.37), (0.49, 0.42)], black, 0.01)
    k.disc(0.34, 0.425, 0.02, black), k.disc(0.45, 0.425, 0.02, black)
    grass(0.0, 0.48)
    # 2: a house with smoke.
    k.scribble([(0.62, 0.42), (0.88, 0.42), (0.88, 0.24), (0.62, 0.24)], red)
    k.scribble([(0.59, 0.24), (0.91, 0.24), (0.75, 0.1)], brown)
    k.scribble([(0.72, 0.42), (0.78, 0.42), (0.78, 0.31), (0.72, 0.31)], blue, 0.009)
    k.line([(0.83, 0.17), (0.83, 0.1), (0.86, 0.1), (0.86, 0.2)], 0.008, black, 0.2)
    k.line([(0.845 + 0.018 * math.sin(i * 0.8) + i * 0.004, 0.09 - i * 0.005) for i in range(14)], 0.008, (0.5, 0.5, 0.55), 0.2)
    sun(0.56, 0.08, 0.026), grass(0.5, 0.45)
    # 3: a boat and fish.
    k.scribble([(1.1, 0.28), (1.4, 0.28), (1.34, 0.36), (1.16, 0.36)], brown)
    k.line([(1.25, 0.28), (1.25, 0.07)], 0.01, brown, 0.1)
    k.scribble([(1.265, 0.08), (1.265, 0.25), (1.39, 0.25)], red)
    for j in range(4):
        k.line([(1.02 + i * 0.012, 0.385 + j * 0.026 + 0.008 * math.sin(i * 0.9 + j)) for i in range(39)], 0.008, blue, 0.25)
    for fx, fy in ((1.14, 0.43), (1.36, 0.44)):
        k.shape([(fx - 0.03, fy), (fx, fy - 0.014), (fx + 0.03, fy), (fx + 0.045, fy - 0.013), (fx + 0.045, fy + 0.013), (fx + 0.03, fy), (fx, fy + 0.014)], yellow)
    # 4: the family.
    for px, s, dress, hair in ((0.1, 0.17, blue, black), (0.24, 0.16, red, yellow), (0.35, 0.11, green, brown), (0.43, 0.085, yellow, brown)):
        person(px, 0.9 - 1.65 * s, s, dress, hair)
    grass(0.0, 0.95), sun(0.44, 0.57, 0.025)
    # 5: a rocket at night.
    k.scribble([(0.53, 0.53), (0.97, 0.53), (0.97, 0.97), (0.53, 0.97)], (0.1, 0.12, 0.35), 0.011, 0.01, 0.2)
    k.shape([(0.7, 0.86), (0.7, 0.68), (0.75, 0.58), (0.8, 0.68), (0.8, 0.86)], (0.88, 0.88, 0.9))
    k.disc(0.75, 0.71, 0.022, blue)
    for side in (-1, 1):
        k.shape([(0.75 + side * 0.05, 0.78), (0.75 + side * 0.09, 0.87), (0.75 + side * 0.05, 0.86)], red)
    k.shape([(0.72, 0.865), (0.75, 0.94), (0.78, 0.865)], yellow)
    for _ in range(14):
        k.disc(r.uniform(0.55, 0.95), r.uniform(0.55, 0.95), 0.006, yellow)
    # 6: a cat.
    k.scribble(arc(1.24, 0.82, 0.12, 0.09, 0, 350, 20), (0.95, 0.55, 0.15))
    k.disc(1.14, 0.68, 0.065, (0.95, 0.55, 0.15))
    for side in (-1, 1):
        k.shape([(1.14 + side * 0.06, 0.66), (1.14 + side * 0.055, 0.59), (1.14 + side * 0.015, 0.625)], (0.95, 0.55, 0.15))
        k.disc(1.14 + side * 0.024, 0.675, 0.008, black)
        for dy in (-0.008, 0.008):
            k.line([(1.14 + side * 0.02, 0.703), (1.14 + side * 0.085, 0.703 + dy)], 0.004, black)
    k.line([(1.35, 0.8), (1.41, 0.74), (1.4, 0.66), (1.44, 0.62)], 0.02, (0.95, 0.55, 0.15), 0.15)
    for lx in (1.16, 1.21, 1.29, 1.33):
        k.line([(lx, 0.88), (lx, 0.95)], 0.014, (0.95, 0.55, 0.15), 0.15)
    grass(1.0, 0.97)
    k.p *= (0.95 + 0.08 * k.noise(6, 2))[..., None]
    return k


def way_out():
    """The sign over a door that leads out: somebody who runs, and an arrow."""
    k = Picture(512, 256, (0.02, 0.42, 0.16), 2)
    white = (0.95, 1.0, 0.96)
    k.shape([(1.18, 0.12), (1.52, 0.12), (1.52, 0.88), (1.18, 0.88)], white)
    k.disc(1.12, 0.24, 0.075, (0.02, 0.42, 0.16)), k.disc(1.12, 0.24, 0.06, white)
    man = [[(1.08, 0.36), (1.0, 0.56)], [(1.0, 0.56), (1.1, 0.68), (1.05, 0.88)], [(1.0, 0.56), (0.92, 0.72), (0.76, 0.74)], [(1.07, 0.38), (1.18, 0.5), (1.29, 0.46)], [(1.06, 0.37), (0.93, 0.38), (0.86, 0.5)]]
    for stroke in man:
        k.line(stroke, 0.13, (0.02, 0.42, 0.16))
    for stroke in man:
        k.line(stroke, 0.09, white)
    k.line([(0.62, 0.5), (0.18, 0.5)], 0.1, white)
    k.shape([(0.08, 0.5), (0.3, 0.27), (0.3, 0.73)], white)
    return k


def table_nine():
    """The number of table nine, white on black enamel."""
    k = Picture(256, 256, (0.9, 0.88, 0.8), 3)
    k.disc(0.5, 0.5, 0.44, (0.05, 0.12, 0.09)), k.ring(0.5, 0.5, 0.4, 0.012, (0.8, 0.62, 0.3))
    k.digits("9", 0.36, 0.24, 0.52, 0.075, (0.95, 0.93, 0.86), 0, 0)
    return k


def globe():
    """Seas, and land that somebody made up."""
    k = Picture(768, 384, (0.1, 0.27, 0.42), 14)
    lat = np.abs(k.y - 0.5) * 2
    land = k.noise(4, 21) * 0.6 + k.noise(9, 22) * 0.4 - 0.06 * lat
    # Left and right edge meet at the back.
    edge = np.clip(np.minimum(k.x, 2 - k.x) / 0.12, 0, 1)
    land = land * edge + 0.4 * (1 - edge)
    k.cover(np.clip((land - 0.52) * 60, 0, 1), (0.66, 0.6, 0.36)), k.cover(np.clip((land - 0.57) * 40, 0, 1), (0.42, 0.5, 0.24)), k.cover(np.clip((land - 0.63) * 40, 0, 1), (0.55, 0.4, 0.22))
    k.cover(np.clip(1 - np.abs(land - 0.52) / 0.006, 0, 1) * 0.6, (0.2, 0.15, 0.1)), k.cover(np.clip((lat - 0.86 - 0.05 * k.noise(8, 5)) * 60, 0, 1), (0.88, 0.9, 0.9))
    for i in range(12):
        k.cover(np.clip(1 - np.abs(k.x - (i + 0.5) / 6) / 0.0018, 0, 1) * 0.35, (0.05, 0.08, 0.12))
    for i in range(1, 6):
        k.cover(np.clip(1 - np.abs(k.y - i / 6) / 0.0018, 0, 1) * 0.35, (0.05, 0.08, 0.12))
    return k


def printed_cotton():
    """A hanging of printed cotton from Isfahan, as it covers the wall of the director's room in Haji Agha, the Cinema Actor:
    rosettes with dark hearts, leaves and tendrils on a light ground, a row of small cypresses at the foot, a border of dark almonds."""
    k = Picture(1536, 1152, (0.74, 0.67, 0.54), 33)
    w, h = 1536 / 1152, 1.0
    ink, red, leaf, sand, light = (0.10, 0.07, 0.07), (0.40, 0.11, 0.09), (0.17, 0.22, 0.17), (0.62, 0.50, 0.34), (0.90, 0.85, 0.74)
    dice = k.random

    def almond(cx, cy, r, turn, colour, fat=0.42):
        """A leaf or an almond: two arcs that meet in points."""
        c, s = math.cos(turn), math.sin(turn)
        window = k.near(((cx - r, cy - r), (cx + r, cy + r)), 0.004)
        x, y = k.x[window] - cx, k.y[window] - cy
        along, across = (x * c + y * s) / r, (-x * s + y * c) / r
        cover = np.clip(0.5 + (fat * np.sqrt(np.clip(1 - along * along, 0, 1)) * (1 - 0.25 * along) - np.abs(across)) * r * k.h / 1.3, 0, 1) * (np.abs(along) < 1)
        k.p[window] += (np.asarray(colour, float) - k.p[window]) * cover[..., None]

    def rosette(cx, cy, r, heart, petal, turn):
        n = 8 if r > 0.034 else 6 if r > 0.026 else 5
        k.disc(cx, cy, r * 1.13, light)
        for size, colour in ((0.40, ink), (0.33, petal)):
            for i in range(n):
                a = 2 * math.pi * i / n + turn
                k.disc(cx + r * 0.64 * math.cos(a), cy + r * 0.64 * math.sin(a), r * size * 8 / (n + 1.5), colour)
        for i in range(n):
            a = 2 * math.pi * (i + 0.5) / n + turn
            k.line([(cx + r * 0.42 * math.cos(a), cy + r * 0.42 * math.sin(a)), (cx + r * 0.95 * math.cos(a), cy + r * 0.95 * math.sin(a))], 0.0024, ink)
        k.disc(cx, cy, r * 0.46, ink), k.disc(cx, cy, r * 0.39, light), k.disc(cx, cy, r * 0.29, heart)

    # The border on three sides: two lines, and almonds that stand one above the other between them.
    inner = 0.135
    k.cover(k.edge(-np.minimum(np.minimum(k.x - inner, w - inner - k.x), 9)), (0.80, 0.73, 0.60))
    for x in (0.018, inner - 0.012, w - 0.018, w - inner + 0.012):
        k.line([(x, 0), (x, h)], 0.0065, ink), k.line([(x + 0.009, 0), (x + 0.009, h)], 0.003, red)
    for side in (inner / 2, w - inner / 2):
        for i in range(9):
            y = 0.055 + i * 0.112
            almond(side, y, 0.036, math.pi / 2, ink, 0.5), almond(side, y, 0.021, math.pi / 2, red, 0.45)
            for dx in (-0.03, 0.03):
                k.disc(side + dx, y + 0.056, 0.0075, leaf), k.disc(side + dx * 0.4, y + 0.056, 0.005, red)
    # The field: the left half is the mirror of the right one, as from one set of blocks.
    middle, reach = w / 2, w / 2 - inner - 0.03
    seeds, tries = [], 0
    while len(seeds) < 46 and tries < 9000:
        tries += 1
        r = (0.050, 0.044, 0.037, 0.029, 0.022)[min(4, tries // 500)]
        x, y = dice.choice((0.0, dice.uniform(r * 1.15, reach - r))), dice.uniform(0.05, 0.80)
        if all(math.hypot(x - a, y - c) > (r + q) * 1.24 for a, c, q in seeds):
            seeds.append((x, y, r))
    for sign in (1, -1):
        r = random.Random(8)
        for i, (x, y, size) in enumerate(seeds):
            near = sorted(seeds, key=lambda s: math.hypot(s[0] - x, s[1] - y))[1:3]
            for a, c, _ in near:
                bend = r.uniform(-0.05, 0.05)
                way = k.curve(lambda t: (middle + sign * (x + (a - x) * t + bend * math.sin(math.pi * t)), y + (c - y) * t + bend * 0.7 * math.sin(math.pi * t)), 14)
                k.line(way, 0.0042, ink)
                for t in (4, 7, 10):
                    turn = r.uniform(0, 2 * math.pi)
                    place, size = (way[t][0] + sign * 0.016 * math.cos(turn), way[t][1] + 0.016 * math.sin(turn)), r.uniform(0.016, 0.027)
                    almond(*place, size + 0.005, turn if sign > 0 else math.pi - turn, light), almond(*place, size, turn if sign > 0 else math.pi - turn, r.choice((ink, leaf, leaf, red)))
        r = random.Random(9)
        for _ in range(620):
            x, y = r.uniform(0.0, reach), r.uniform(0.02, 0.83)
            if all(math.hypot(x - a, y - c) > q + 0.006 for a, c, q in seeds):
                turn, size, colour = r.uniform(0, 2 * math.pi), r.uniform(0.008, 0.021), r.choice((ink, leaf, red, ink, sand))
                almond(middle + sign * x, y, size + 0.0045, turn if sign > 0 else math.pi - turn, light), almond(middle + sign * x, y, size, turn if sign > 0 else math.pi - turn, colour)
        for i, (x, y, size) in enumerate(seeds):
            rosette(middle + sign * x, y, size, ink if i % 3 else red, (0.62, 0.36, 0.29) if i % 2 else sand, 0.4 * sign * (i % 5) + (0 if sign > 0 else math.pi))
    # The foot: small dark cypresses between two lines.
    for y in (0.855, 0.965):
        k.line([(inner, y), (w - inner, y)], 0.005, ink), k.line([(inner, y + 0.009), (w - inner, y + 0.009)], 0.0028, red)
    n = 15
    for i in range(n):
        x = inner + (w - 2 * inner) * (i + 0.5) / n
        almond(x, 0.908, 0.036, -math.pi / 2, ink if i % 2 else leaf, 0.44), k.disc(x + (w - 2 * inner) / n / 2, 0.93, 0.008, red)
    k.p *= 1 - 0.10 * k.noise(5, 31)[..., None] - 0.05 * k.noise(60, 32)[..., None]
    return k


def on_the_screen():
    """What the audience of the picture house sees: Haji Agha, who does not know that he is being filmed, as the game itself has
    shot the scene with the suitor, on a print that has been through many projectors."""
    still = bpy.data.images.load(str(pathlib.Path(__file__).resolve().parent / "stills/haji.jpg"))
    still.colorspace_settings.name = "Non-Color"
    w, h = still.size
    grey = np.empty(w * h * 4, np.float32)
    still.pixels.foreach_get(grey)
    bpy.data.images.remove(still)
    grey = grey.reshape(h, w, 4)[::-1, :, :3].mean(2)
    p = Picture(1024, 768, (0, 0, 0), 9)
    # A piece of 4 to 3 out of it, a little soft.
    u, v = (p.x / (4 / 3)) * (h * 4 / 3 - 1) + w * 0.5 - h * 2 / 3, p.y * (h - 1)
    u = np.clip(u, 0, w - 1.001)
    a, c = u.astype(int), np.minimum(v.astype(int), h - 2)
    s, t = u - a, v - c
    light = (grey[c, a] * (1 - s) + grey[c, a + 1] * s) * (1 - t) + (grey[c + 1, a] * (1 - s) + grey[c + 1, a + 1] * s) * t
    light = np.clip((light - 0.06) * 1.18, 0, 1)
    dx, dy = np.abs(p.x - 2 / 3) / (2 / 3), np.abs(p.y - 0.5) / 0.5
    light *= 1 - 0.32 * np.clip(np.hypot(dx, dy) - 0.45, 0, 1) ** 1.4
    light *= np.clip((1.005 - np.maximum(dx, dy)) * 90, 0, 1)
    p.p[:] = light[..., None]
    for _ in range(5):
        x = p.random.uniform(0.05, 1.28)
        p.line([(x + p.random.uniform(-0.003, 0.003), y) for y in np.linspace(0, 1, 9)], 0.0012, (0.86, 0.86, 0.86), rough=0.45)
    for _ in range(26):
        p.disc(p.random.uniform(0, 1.33), p.random.uniform(0, 1), p.random.uniform(0.0015, 0.005), (0.95, 0.95, 0.95) if p.random.random() < 0.6 else (0.03, 0.03, 0.03))
    return p


def stone_blocks():
    """A wall of large dressed stones, three across and six high, which goes on in every direction. No two of them are quite alike, and the
    joints have been filled by somebody who was in no hurry to be seen."""
    k = Picture(1536, 1536, (0.40, 0.365, 0.315), 21)
    dice, joint = random.Random(21), 0.0021

    def clouds(cells, seed):
        # Clouds that meet themselves again at the edge of the picture.
        n = k.noise(cells, seed)
        fade = lambda t: np.clip(t / 0.12, 0, 1)
        n = n * fade(k.x) + np.roll(n, k.w // 2, 1) * (1 - fade(k.x))
        return n * fade(k.y) + np.roll(n, k.h // 2, 0) * (1 - fade(k.y))

    k.p *= (0.72 + 0.5 * clouds(7, 1))[..., None]
    k.p *= (0.9 + 0.22 * clouds(40, 2))[..., None]
    k.p += (clouds(4, 3)[..., None] - 0.5) * np.array([0.05, 0.03, 0.0])
    wobble = (clouds(18, 4) - 0.5) * 0.007
    for row in range(6):
        shift = 0.5 / 3 if row % 2 else 0.0
        y = (k.y + wobble) * 6 - row
        mine = (y >= 0) & (y < 1) if row else (y < 1)
        mine = mine | ((row == 5) & (y >= 1))
        x = ((k.x + wobble - shift) % 1.0) * 3
        column = x.astype(int)
        for c in range(3):
            tone, warm = dice.uniform(0.84, 1.13), dice.uniform(-0.016, 0.016)
            stone = mine & (column == c)
            k.p[stone] *= tone
            k.p[stone] += (warm, 0, -warm)
        across, down = np.minimum(x % 1, 1 - x % 1) / 3, np.minimum(y % 1, 1 - y % 1) / 6
        near = np.minimum(across, down)
        # A worn edge, lit from above, and then the joint itself.
        k.p[mine] *= (1 - 0.12 * np.exp(-((near - 0.004) / 0.005) ** 2))[mine][:, None]
        k.p[mine] *= (1 + 0.12 * np.exp(-((y - 0.055) / 0.02) ** 2))[mine][:, None]
        gap = np.clip((joint - near) / 0.0022 + 0.5, 0, 1) * mine
        k.cover(gap * 0.62, (0.15, 0.132, 0.11))
    for _ in range(120):
        k.disc(dice.uniform(0.02, 0.98), dice.uniform(0.02, 0.98), dice.uniform(0.0008, 0.0026), (0.21, 0.19, 0.16), dice.uniform(0.5, 1.0), 2.4)
    k.p *= (0.94 + 0.12 * k.dice.random((k.h, k.w)))[..., None]
    return k


SCRIPT = {
    "D": (0.95, [[(0.14, 0.05), (0.08, 0.96)], [(0.0, 0.10)] + arc(0.10, 0.5, 0.78, 0.47, -88, 92) + [(0.0, 0.94)]]), "o": (0.62, [arc(0.34, 0.72, 0.28, 0.27, -70, 300)]),
    "n": (0.68, [[(0.10, 0.47), (0.08, 1.0)], [(0.09, 0.70)] + arc(0.33, 0.64, 0.22, 0.18, 190, 350) + [(0.55, 0.92), (0.64, 0.99)]]),
    "J": (0.78, [[(0.12, 0.06), (0.86, 0.03)], [(0.60, 0.05), (0.52, 0.84)] + arc(0.28, 0.84, 0.24, 0.19, 0, 160)]), "u": (0.68, [[(0.08, 0.46)] + arc(0.31, 0.80, 0.23, 0.19, 185, 10) + [(0.56, 0.46)], [(0.56, 0.46), (0.55, 0.92), (0.64, 0.99)]]),
    "a": (0.68, [arc(0.30, 0.73, 0.25, 0.26, -40, 300), [(0.56, 0.47), (0.54, 0.92), (0.64, 0.99)]]), "T": (0.86, [[(0.0, 0.10), (0.10, 0.05), (1.0, 0.02)], [(0.52, 0.04), (0.42, 0.99)]]),
    "r": (0.48, [[(0.10, 0.47), (0.08, 1.0)], [(0.09, 0.72)] + arc(0.32, 0.66, 0.22, 0.18, 195, 305)]), "i": (0.34, [[(0.15, 0.48), (0.13, 0.93), (0.24, 0.99)], [(0.21, 0.27), (0.22, 0.28)]]),
    "m": (1.0, [[(0.10, 0.47), (0.08, 1.0)], [(0.09, 0.70)] + arc(0.29, 0.63, 0.18, 0.17, 190, 350) + [(0.46, 1.0)], [(0.47, 0.70)] + arc(0.67, 0.63, 0.18, 0.17, 190, 350) + [(0.84, 0.93), (0.95, 0.99)]]),
    "p": (0.66, [[(0.10, 0.47), (0.04, 1.42)], arc(0.35, 0.73, 0.25, 0.26, 200, 545)]), "h": (0.68, [[(0.16, 0.0), (0.08, 1.0)], [(0.09, 0.70)] + arc(0.33, 0.64, 0.22, 0.18, 190, 350) + [(0.55, 0.92), (0.64, 0.99)]]),
    "t": (0.46, [[(0.24, 0.16), (0.17, 0.88), (0.24, 0.99), (0.36, 0.96)], [(0.02, 0.45), (0.44, 0.42)]]), "“": (0.5, [[(0.16, 0.02), (0.06, 0.13), (0.07, 0.19)], [(0.34, 0.02), (0.24, 0.13), (0.25, 0.19)]]),
    "”": (0.5, [[(0.16, 0.0), (0.16, 0.06), (0.06, 0.17)], [(0.34, 0.0), (0.34, 0.06), (0.24, 0.17)]]), " ": (0.5, []),
}


def score():
    """The first page of “Don Juan Triumphant”, in the hand of whoever has written it. The title is the one in the film. The notes are ours."""
    k, r = Picture(1152, 1536, (0.80, 0.745, 0.60), 4), random.Random(13)
    k.p *= (0.9 + 0.16 * k.noise(5, 5))[..., None]
    w, ink = k.w / k.h, (0.07, 0.055, 0.05)
    for a, c in ((k.x, 0.03), (w - k.x, 0.03), (k.y, 0.025), (1 - k.y, 0.03)):
        k.p *= (1 - 0.24 * np.exp(-a / c))[..., None]

    def write(text, x, y, size, width):
        for letter in text:
            wide, strokes = SCRIPT[letter]
            for stroke in strokes:
                k.line([(x + (px + 0.24 * (1 - py)) * size * 0.80, y + py * size) for px, py in stroke], width, ink)
            x += wide * size * 0.80
        return x

    long = sum(SCRIPT[c][0] for c in "“Don Juan Triumphant”") * 0.80
    write("“Don Juan Triumphant”", (w - 0.60) / 2 - 0.005, 0.070, 0.60 / long, 0.0042)
    left, right, gap = 0.055, w - 0.045, 0.0098
    for system in range(4):
        top = 0.205 + system * 0.193
        staves = (top, top + 0.083)
        for y in staves:
            for i in range(5):
                k.line([(left, y + i * gap + r.uniform(-0.0006, 0.0006)), (right, y + i * gap + r.uniform(-0.0006, 0.0006))], 0.0012, (0.22, 0.19, 0.17))
        k.line([(left, staves[0]), (left, staves[1] + 4 * gap)], 0.0034, ink)
        k.line(arc(left - 0.006, top + 0.061, 0.009, 0.062, 100, 260), 0.0030, ink)
        # A clef above and one below, and four flats.
        y = staves[0] + 3 * gap
        k.line(arc(left + 0.021, y, 0.0085, 0.0095, 0, 330) + arc(left + 0.021, y - 0.014, 0.011, 0.027, 110, 285) + [(left + 0.026, y - 0.045), (left + 0.020, y + 0.030), (left + 0.014, y + 0.031)], 0.0022, ink)
        k.line(arc(left + 0.018, staves[1] + 1.4 * gap, 0.011, 0.013, 190, 420), 0.0026, ink), k.disc(left + 0.011, staves[1] + gap, 0.0032, ink)
        for stave in staves:
            for i, step in enumerate((2, 0.5, 2.5, 1)):
                x, y = left + 0.046 + i * 0.0085, stave + step * gap
                k.line([(x, y - 0.014), (x, y + 0.004)], 0.0015, ink), k.ring(x + 0.0025, y + 0.0005, 0.0032, 0.0014, ink)
        bars = [left + 0.09 + (right - left - 0.09) * i / 4 for i in range(5)]
        for x in bars[1:]:
            k.line([(x, staves[0]), (x + r.uniform(-0.002, 0.002), staves[1] + 4 * gap)], 0.0016, ink)
        for a, c in zip(bars, bars[1:]):
            count = r.choice((3, 4, 4, 6))
            tips, high = [], r.random() < 0.5
            for n in range(count):
                x, step = a + 0.012 + (c - a - 0.016) * n / count, r.choice((0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5))
                y = staves[0] + step * gap
                for chord in range(r.choice((1, 1, 2, 3))):
                    k.disc(x, y + chord * gap, 0.0052, ink, 0.76)
                tip = (x + 0.0045, y - 0.030)
                k.line([(x + 0.0045, y), tip], 0.0015, ink), tips.append(tip)
            if count == 6:
                for g in (tips[:3], tips[3:]):
                    k.line([(g[0][0], min(t[1] for t in g)), (g[-1][0], min(t[1] for t in g) + 0.002)], 0.0045, ink)
                    for t in g:
                        k.line([t, (t[0], min(q[1] for q in g))], 0.0015, ink)
            x, step = (a + c) / 2 - 0.02, r.choice((1, 1.5, 2, 2.5))
            for chord in range(3):
                k.ring(x, staves[1] + (step + chord) * gap, 0.0050, 0.0019, ink, squash=0.74)
            k.line([(x - 0.0046, staves[1] + step * gap), (x - 0.0046, staves[1] + step * gap + 0.045)], 0.0015, ink)
            if high:
                k.line(arc((a + c) / 2, staves[0] - 0.012, (c - a) * 0.36, 0.014, 185, 355), 0.0017, ink)
    for _ in range(3):
        k.disc(r.uniform(0.1, w - 0.1), r.uniform(0.15, 0.95), r.uniform(0.003, 0.007), (0.12, 0.10, 0.09), r.uniform(0.7, 1))
    return k


PRINT = SCRIPT | {
    "N": (0.86, [[(0.08, 1.0), (0.12, 0.04), (0.70, 0.98), (0.76, 0.02)]]), "M": (1.06, [[(0.04, 1.0), (0.16, 0.04), (0.48, 0.72), (0.82, 0.03), (0.92, 1.0)]]),
    "e": (0.60, [[(0.10, 0.74), (0.56, 0.68)] + arc(0.32, 0.72, 0.25, 0.27, -12, -310)]), "G": (0.92, [arc(0.46, 0.52, 0.41, 0.49, -48, -345) + [(0.84, 0.62), (0.56, 0.60)]]),
    "O": (0.96, [arc(0.46, 0.52, 0.41, 0.49, -95, 268)]), "L": (0.72, [[(0.12, 0.03), (0.07, 0.96), (0.62, 0.98)]]), "U": (0.84, [[(0.07, 0.04), (0.06, 0.62)] + arc(0.38, 0.66, 0.31, 0.33, 180, 2) + [(0.72, 0.02)]]),
    "C": (0.86, [arc(0.46, 0.52, 0.41, 0.49, -50, -310)]), "K": (0.80, [[(0.11, 0.03), (0.06, 1.0)], [(0.68, 0.04), (0.10, 0.56), (0.74, 1.0)]]),
}


def good_luck_depth():
    """How deep somebody has written into wet cement with a stick, and how deep both shoes have sunk in: a slab of 1.16 by 0.92 metres."""
    k = Picture(1454, 1152, (0, 0, 0), 37)
    w = k.w / k.h

    def write(text, x, y, size, width):
        for letter in text:
            wide, strokes = PRINT[letter]
            for stroke in strokes:
                k.line([(x + (px + 0.16 * (1 - py)) * size * 0.80, y + py * size) for px, py in stroke], width, (1, 1, 1), soft=9)
            x += wide * size * 0.80
        return x

    for text, y, size in (("Norman Maine", 0.085, 0.150), ("GOOD LUCK", 0.300, 0.118)):
        long = sum(PRINT[c][0] for c in text) * 0.80 * size
        write(text, (w - long) / 2, y, size, 0.0125)
    deep = k.p[:, :, 0] * 0.75
    for side, x, lean in ((-1, w / 2 - 0.125, -0.10), (1, w / 2 + 0.125, 0.12)):
        c, s = math.cos(lean), math.sin(lean)
        u, v = (k.x - x) * c + (k.y - 0.695) * s, -(k.x - x) * s + (k.y - 0.695) * c
        # A man's shoe, 0.29 m long: the sole, the waist that hardly touches, and the heel. The outer side is fuller.
        half = np.interp(v, [-0.158, -0.14, -0.09, -0.03, 0.03, 0.065], [0.0, 0.034, 0.052, 0.050, 0.034, 0.028])
        sole = np.clip((half - np.abs(u - side * 0.006 * np.cos(v * 12))) * 90, 0, 1) * np.clip((v + 0.158) * 90, 0, 1) * np.clip((0.055 - v) * 60, 0, 1)
        heel = np.clip((0.037 - np.hypot(u, np.maximum(np.abs(v - 0.112) - 0.018, 0))) * 90, 0, 1)
        rim = np.exp(-((np.hypot(u / 0.062, (v + 0.01) / 0.175) - 1.0) / 0.07) ** 2)
        deep += np.maximum(sole, heel) * (0.95 + 0.06 * np.sin(v * 260) * (v < 0.03)) - 0.10 * rim
    return k, deep


def good_luck():
    k, deep = good_luck_depth()
    k.p[:] = (0.56, 0.545, 0.515)
    k.p *= (0.90 + 0.14 * k.noise(4, 5) + 0.08 * k.noise(31, 3))[..., None]
    k.p *= (0.955 + 0.09 * k.dice.random((k.h, k.w)))[..., None]
    k.p *= (1 - 0.30 * np.clip(deep, 0, 1))[..., None]
    for _ in range(90):
        k.disc(k.dice.uniform(0, k.w / k.h), k.dice.uniform(0, 1), k.dice.uniform(0.0006, 0.0022), (0.34, 0.33, 0.31), k.dice.uniform(0.6, 1), 2.4)
    return k


def good_luck_normal():
    """The same slab as a map of which way its surface looks. Green is up, as in every normal map of the game."""
    k, deep = good_luck_depth()
    height = -deep * 0.0075 * k.h / 0.92 + 0.35 * k.noise(60, 3) + 0.10 * k.dice.random((k.h, k.w))
    dy, dx = np.gradient(height)
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    k.p[:] = n * 0.5 + 0.5
    return k


ALL = {"painted_good_luck": good_luck, "painted_good_luck_nor": good_luck_normal, "painted_stone_blocks": stone_blocks, "painted_score": score, "painted_on_the_screen": on_the_screen, "painted_printed_cotton": printed_cotton, "painted_globe": globe, "painted_rug": rug, "painted_star_tiles": star_tiles, "painted_coloured_glass": coloured_glass, "painted_blackboard": blackboard, "painted_menu_board": menu_board,
       "painted_drawings": drawings, "painted_way_out": way_out, "painted_table_nine": table_nine}
