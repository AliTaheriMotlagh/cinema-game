"""Turn the hair and eyelashes of Rocketbox avatars into textures that keep every strand:

    python3 cook_hair.py CACHE_DIR CONTENT_DIR [--shine] [actor ...]

Needs numpy, Pillow and astcenc (https://github.com/ARM-software/astc-encoder). `fetch.py actors` fills the cache. Run it
after cook_actor.py, because it writes the surface map of the heads again. `--shine` leaves the cut-out itself alone, which is quicker.
Without astcenc the copies of every size wait for a Mac as pictures, and levels.py puts them together there.

*_opacity_base     the cut-out hair. A picture that shrinks loses its thin strands first, so each smaller copy is
                   thickened until it covers as much as the full one: hair far away is as dense as hair close up.
*_opacity_surface  which way the strands lie, for their shine, and how much one strand differs from the next.
*_head_surface     the same for hair painted on the head, and the roughness of the skin around it.

A surface map holds: red and alpha, the cosine and sine of twice the angle of the strand from the u axis; green, the
roughness of skin or the difference between strands; blue, how much of this is hair.
"""
import pathlib
import shutil
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw

import costumes

ACTORS = {
    "theo": "m013", "mara": "f011", "ines": "f014", "ruth": "f018", "walter": "m004", "sam": "m003", "julian": "m016",
    "kian": "m025", "navid": "m008", "yusef": "m204", "laleh": "f016", "magnus": "m020", "felix": "m005", "stella": "f010", "caspar": "m011", "conrad": "m152", "adam": "m014", "iris": "f007", "hugo": "m027", "edgar": "m012", "hattie": "f015",
}
# The people behind the camera, at half the size: nobody films them in close-up.
CREW = {
    "frank": "m009", "nora": "f004", "viktor": "m112", "leo": "m006", "anna": "f009", "helen": "f019", "bruno": "m001", "mina": "f012",
}
BUNS = ("ines", "mara", "ruth", "nora", "anna", "helen", "mina")
CUTOFF = 0.42  # what StageContent gives hair


def linear(v):
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def encoded(v):
    return np.where(v <= 0.0031308, v * 12.92, 1.055 * np.maximum(v, 0) ** (1 / 2.4) - 0.055)


def halve(v):
    h, w = max(1, v.shape[0] // 2), max(1, v.shape[1] // 2)
    fy, fx = v.shape[0] // h, v.shape[1] // w
    return v[: h * fy, : w * fx].reshape(h, fy, w, fx, -1).mean((1, 3))


def levels(picture):
    """Smaller and smaller copies, each as dense as the first."""
    pixels = np.asarray(picture, np.float64) / 255
    colour, alpha = linear(pixels[:, :, :3]), pixels[:, :, 3:]
    cover = (alpha > CUTOFF).mean()
    weighted, weight = colour * np.maximum(alpha, 1 / 255), np.maximum(alpha, 1 / 255)
    while True:
        gain = 1.0
        if alpha.size > 64:
            low, high = 0.5, 6.0
            for _ in range(16):
                gain = (low + high) / 2
                low, high = (gain, high) if (alpha * gain > CUTOFF).mean() < cover else (low, gain)
        rgb = encoded(weighted / weight)
        yield Image.fromarray(np.rint(np.concatenate([rgb, np.clip(alpha * gain, 0, 1)], 2).clip(0, 1) * 255).astype(np.uint8), "RGBA")
        if alpha.shape[0] == alpha.shape[1] == 1:
            return
        weighted, weight, alpha = halve(weighted), halve(weight), halve(alpha)


def soften(values, sigma):
    reach = int(3 * sigma)
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
    kernel /= kernel.sum()
    for axis in (0, 1):
        padding = [(0, 0)] * values.ndim
        padding[axis] = (reach, reach)
        padded, length = np.pad(values, padding, "edge"), values.shape[axis]
        values = sum(k * np.take(padded, range(i, i + length), axis) for i, k in enumerate(kernel))
    return values


def strands(colour):
    """The direction along which the picture changes least is the way the hair lies. The answer is half the size of the
    picture, and its length says how sure it is: short where curls cross, long where the hair is combed."""
    light = np.log(linear(colour) @ [0.2126, 0.7152, 0.0722] + 0.004)
    y, x = np.gradient(soften(light, 0.8))
    xx, yy, xy = (soften(halve(v[:, :, None])[:, :, 0], 7) for v in (x * x, y * y, x * y))
    all_ = (xx + yy + 1e-7) / 1.6
    along, across = -(xx - yy) / all_, -2 * xy / all_
    long = np.maximum(np.hypot(along, across), 1)
    single = np.clip(0.5 + (light - soften(light, 6)) * 0.9, 0, 1)
    return along / long, across / long, halve(single[:, :, None])[:, :, 0]


def polygons(size, shapes, sigma):
    mask = Image.new("L", (size, size), 0)
    for shape in shapes:
        ImageDraw.Draw(mask).polygon([(x * size, y * size) for x, y in shape], fill=255)
    return soften(np.asarray(mask, np.float64) / 255, sigma)


def hair_on_head(actor, colour):
    """Where the painted head is hair: away from the face, and of another colour than the skin."""
    size = colour.shape[0]
    light = linear(colour)
    tone = np.median(light[int(0.42 * size): int(0.5 * size), int(0.36 * size): int(0.64 * size)].reshape(-1, 3), 0)
    weights = np.array([0.2126, 0.7152, 0.0722])
    smooth = soften(light, 9 if actor == "ruth" else 3)
    darker = np.maximum(np.log(tone @ weights / (smooth @ weights + 1e-4)), 0) / 0.7
    tint = smooth / (smooth.sum(2, keepdims=True) + 1e-4)
    other = np.linalg.norm(tint - tone / tone.sum(), axis=2) / 0.09
    hair = np.clip((np.hypot(darker, other) - 0.8) / 0.7, 0, 1)
    # A yellow band is not hair.
    hair *= 1 - np.clip((tint[:, :, 1] / (tint[:, :, 2] + 0.02) - 5) / 3, 0, 1) * np.clip((smooth @ weights - 0.12) / 0.1, 0, 1)
    turn = np.linspace(np.pi, 2 * np.pi, 24)
    face = [(0.5 + 0.2 * np.cos(a), 0.36 + 0.21 * np.sin(a)) for a in turn]
    where = [[(0, 0), (1, 0), (1, 0.52), (0.86, 0.52), (0.79, 0.44), (0.70, 0.36), *reversed(face), (0.30, 0.36), (0.21, 0.44), (0.14, 0.52), (0, 0.52)]]
    if actor in BUNS:  # tresses and buns, below the neck
        where.append([(0.18, 0.60), (0.32, 0.64), (0.5, 0.86), (0.62, 0.68), (1, 0.56), (1, 1), (0.37, 1), (0.36, 0.86), (0.2, 0.8)])
    keep = polygons(size, where, 6)
    ears = [[(x + 0.04 * np.cos(a), 0.355 + 0.065 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 24)] for x in (0.235, 0.765)]
    keep *= 1 - polygons(size, ears, 5)
    if actor == "ines":
        keep *= 1 - polygons(size, [[(0.38, 0.64), (0.48, 0.64), (0.48, 0.83), (0.38, 0.83)]], 3)
    return soften(hair * keep, 3)


def write(target, name, size, codec, mode, pictures):
    if shutil.which("astcenc") is None:
        waiting = pathlib.Path(__file__).resolve().parent / "waiting"
        waiting.mkdir(exist_ok=True)
        for old in waiting.glob(f"{name}*.png"):
            old.unlink()
        n = len([level.save(waiting / f"{name}.{i}.png") for i, level in enumerate(pictures)])
        jobs = waiting / "jobs.txt"
        lines = [line for line in (jobs.read_text().split("\n") if jobs.exists() else []) if line and not line.startswith(f"{name}.")]
        jobs.write_text("\n".join(sorted([*lines, f"{name}.png levels-{'color' if mode == '-cs' else 'data'} ASTC6x6 {n}"])) + "\n")
        return f"{name}: {size[0]} by {size[1]}, {n} sizes wait for a Mac"
    data = []
    with tempfile.TemporaryDirectory() as folder:
        png, astc = pathlib.Path(folder) / "level.png", pathlib.Path(folder) / "level.astc"
        for level in pictures:
            level.save(png)
            subprocess.run(["astcenc", mode, str(png), str(astc), "6x6", "-thorough", "-silent"], check=True)
            data.append(astc.read_bytes()[16:])
    header = b"\xabKTX 11\xbb\r\n\x1a\n" + struct.pack("<13I", 0x04030201, 0, 1, 0, codec, 0x1908, *size, 0, 0, 1, len(data), 0)
    path = target / f"{name}.ktx"
    path.write_bytes(header + b"".join(struct.pack("<I", len(d)) + d for d in data))
    return f"{name}: {size[0]} by {size[1]}, {path.stat().st_size / 1e6:.1f} MB"


def shrinking(values):
    while True:
        yield Image.fromarray(np.rint(values.clip(0, 1) * 255).astype(np.uint8), "RGBA")
        if values.shape[0] == values.shape[1] == 1:
            return
        values = halve(values)


def picture_of(path, mode):
    return np.asarray(Image.open(path).convert(mode), np.float64) / 255


def cook(actor, folder, target, only_shine):
    prefix, done = (ACTORS | CREW)[actor], []
    painted = folder / f"{actor}_head_painted.png"  # somebody whose hair was painted over for a film
    head = picture_of(painted if painted.exists() else folder / f"{prefix}_head_color.tga", "RGB")
    across, along, single = strands(head)
    hair = halve(costumes.hair_of(actor, head[::-1])[::-1, :, None])[:, :, 0] if actor in costumes.BARE else hair_on_head(actor, encoded(halve(linear(head))))
    gloss = halve(picture_of(folder / f"{prefix}_head_specular.tga", "RGB")).mean(2)
    skin = np.clip(0.80 - 0.95 * gloss, 0.40, 0.84)
    surface = np.stack([across * 0.5 + 0.5, skin + (single - skin) * hair, hair, along * 0.5 + 0.5], 2)
    # What they carry takes its colour from corners of this picture, and here it says whether that is wax, felt or gold.
    for (x0, y0, x1, y1), (rough, metal) in costumes.STUFF.get(actor, {}).items():
        h, w = surface.shape[:2]
        surface[round((y0 - 8) / 900 * h):round((y1 + 8) / 900 * h), round((x0 - 8) / 900 * w):round((x1 + 8) / 900 * w)] = (1, rough, metal, 1)
    if actor in CREW:
        surface = halve(surface)
    done.append(write(target, f"{actor}_head_surface", surface.shape[1::-1], 0x93B4, "-cl", shrinking(surface)))

    cut_out = folder / f"{prefix}_opacity_color.tga"
    if cut_out.exists() and actor not in costumes.SMOOTH:
        picture = Image.open(cut_out).convert("RGBA")
        if actor in costumes.LOOSE:
            # Only the lashes are those of the model. What else is loose on this person has a picture of its own.
            pixels, new = np.asarray(picture, np.float64) / 255, costumes.LOOSE[actor](picture.width)
            x0, y0, x1, y1 = (round(v / 900 * picture.width) for v in costumes.LASHES[actor])
            new[y0:y1, x0:x1] = pixels[y0:y1, x0:x1]
            picture = Image.fromarray(np.rint(new * 255).astype(np.uint8), "RGBA")
        elif actor in costumes.HAIR:
            pixels = np.asarray(picture, np.float64) / 255
            costumes.tint_hair(pixels, pixels[:, :, 3], costumes.HAIR[actor])
            picture = Image.fromarray(np.rint(pixels.clip(0, 1) * 255).astype(np.uint8), "RGBA")
        if actor in CREW:
            picture = picture.resize((picture.width // 2, picture.height // 2), Image.Resampling.BOX)
        if not only_shine:
            done.append(write(target, f"{actor}_opacity_base", picture.size, 0x93D4, "-cs", levels(picture)))
        across, along, single = strands(np.asarray(picture, np.float64)[:, :, :3] / 255)
        surface = np.stack([across * 0.5 + 0.5, single, np.ones_like(single), along * 0.5 + 0.5], 2)
        done.append(write(target, f"{actor}_opacity_surface", surface.shape[1::-1], 0x93B4, "-cl", shrinking(surface)))
    return "\n".join(done)


def main():
    cache, content = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    people = ACTORS | CREW
    only_shine, chosen = "--shine" in sys.argv, [a for a in sys.argv[3:] if a in people] or list(people)
    folders = {a: next((cache / "actors").glob(f"*/{people[a]}_head_color.tga")).parent for a in chosen}
    with ProcessPoolExecutor(3) as pool:
        for text in pool.map(cook, chosen, [folders[a] for a in chosen], [content / "textures"] * len(chosen), [only_shine] * len(chosen)):
            print(text)


if __name__ == "__main__":
    main()
