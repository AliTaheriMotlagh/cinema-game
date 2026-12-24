"""Draws the app icon for every platform: a credit roll with one name lit.

    python3 Tools/Icon/make_icon.py

Writes App/Assets.xcassets. Needs Pillow.
"""
import json
import shutil
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2] / "App" / "Assets.xcassets"
INFO = {"author": "xcode", "version": 1}
BLACK, LAMP = (9, 9, 11), (255, 184, 89)
# Two columns: the job on the left of the gutter, the name on the right. Lengths are shares of a column.
ROWS = [(0.62, 0.46), (0.40, 0.72), (0.78, 0.55), (0.52, 0.90), (0.66, 0.42), (0.36, 0.64), (0.58, 0.50)]
LIT = 3


def layers(width, height, scale=1.0):
    """Back, middle and front pictures of one size, drawn three times larger and reduced."""
    k = 3
    w, h = width * k, height * k
    unit = min(w, h) * scale
    cx, cy = w / 2, h / 2
    back = Image.new("RGB", (w, h), BLACK)
    glow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(glow).ellipse([cx - unit * 0.12, cy - unit * 0.24, cx + unit * 0.62, cy + unit * 0.24], fill=120)
    glow = glow.resize((max(w // 12, 1), max(h // 12, 1))).filter(ImageFilter.GaussianBlur(unit / 12 * 0.13)).resize((w, h), Image.BICUBIC)
    back = ImageChops.add(back, Image.merge("RGB", [glow.point(lambda v, c=c: int(v * c / 255 * 0.55)) for c in LAMP]))
    middle = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    front = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw_middle, draw_front = ImageDraw.Draw(middle), ImageDraw.Draw(front)
    pitch, tall, gutter, column = unit * 0.118, unit * 0.056, unit * 0.028, unit * 0.36
    for i, (job, name) in enumerate(ROWS):
        y = cy + (i - LIT) * pitch
        # Lines fade towards the top and the bottom, as if the roll were passing by.
        fade = max(0.0, 1 - (abs(i - LIT) / 3.9) ** 1.7)
        box = lambda x0, x1: [x0, y - tall / 2, x1, y + tall / 2]
        draw_middle.rounded_rectangle(box(cx - gutter - column * job, cx - gutter), tall * 0.22, fill=(255, 255, 255, int(255 * 0.42 * fade)))
        target = draw_front if i == LIT else draw_middle
        colour = (*LAMP, 255) if i == LIT else (255, 255, 255, int(255 * 0.86 * fade))
        target.rounded_rectangle(box(cx + gutter, cx + gutter + column * name), tall * 0.22, fill=colour)
    size = (width, height)
    return back.resize(size, Image.LANCZOS), middle.resize(size, Image.LANCZOS), front.resize(size, Image.LANCZOS)


def flat(width, height, scale=1.0):
    back, middle, front = layers(width, height, scale)
    out = back.convert("RGBA")
    out.alpha_composite(middle)
    out.alpha_composite(front)
    return out.convert("RGB")


def contents(folder, data):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({**data, "info": INFO}, indent=2) + "\n")


def colour(name, r, g, b):
    contents(ROOT / f"{name}.colorset", {"colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {
        "red": f"{r:.3f}", "green": f"{g:.3f}", "blue": f"{b:.3f}", "alpha": "1.000"}}}]})


def mac(size):
    """A rounded tile with the margins and shadow a Mac icon has."""
    k = 1024
    tile = flat(824, 824, 1.0).convert("RGBA")
    mask = Image.new("L", (824 * 2, 824 * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 824 * 2 - 1, 824 * 2 - 1], 186 * 2, fill=255)
    tile.putalpha(mask.resize((824, 824), Image.LANCZOS))
    out = Image.new("RGBA", (k, k), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (k, k), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 90), (100, 112), tile.getchannel("A"))
    out.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(12)))
    out.alpha_composite(tile, (100, 100))
    return out.resize((size, size), Image.LANCZOS)


def app_icon():
    folder = ROOT / "AppIcon.appiconset"
    images = [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]
    folder.mkdir(parents=True, exist_ok=True)
    flat(1024, 1024).save(folder / "icon.png")
    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            name = f"mac-{points}@{scale}x.png"
            mac(points * scale).save(folder / name)
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{points}x{points}"})
    contents(folder, {"images": images})


def stack(folder, sizes, kind, idiom):
    """A layered icon: tvOS image stacks and the visionOS solid image stack share a shape."""
    ext, suffix = ("imagestack", "imagestacklayer") if kind == "tv" else ("solidimagestack", "solidimagestacklayer")
    top = folder.with_suffix(f".{ext}")
    contents(top, {"layers": [{"filename": f"{n}.{suffix}"} for n in ("Front", "Middle", "Back")]})
    for index, name in ((2, "Front"), (1, "Middle"), (0, "Back")):
        layer = top / f"{name}.{suffix}"
        contents(layer, {})
        images = []
        content = layer / "Content.imageset"
        content.mkdir(parents=True, exist_ok=True)
        for (w, h, scale) in sizes:
            file = f"{name.lower()}@{scale}x.png"
            layers(w * scale, h * scale, 0.94)[index].save(content / file)
            images.append({"filename": file, "idiom": idiom, "scale": f"{scale}x"})
        contents(content, {"images": images})


def television():
    brand = ROOT / "BrandAssets.brandassets"
    stack(brand / "App Icon", [(400, 240, 1), (400, 240, 2)], "tv", "tv")
    stack(brand / "App Icon - App Store", [(1280, 768, 1)], "tv", "tv")
    for name, (w, h) in {"Top Shelf Image": (1920, 720), "Top Shelf Image Wide": (2320, 720)}.items():
        folder = brand / f"{name}.imageset"
        folder.mkdir(parents=True, exist_ok=True)
        images = []
        for scale in (1, 2):
            flat(w * scale, h * scale, 1.05).save(folder / f"shelf@{scale}x.png")
            images.append({"filename": f"shelf@{scale}x.png", "idiom": "tv", "scale": f"{scale}x"})
        contents(folder, {"images": images})
    contents(brand, {"assets": [
        {"filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
        {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
        {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
        {"filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"}]})


if __name__ == "__main__":
    if ROOT.exists():
        shutil.rmtree(ROOT)
    contents(ROOT, {})
    colour("AccentColor", 1.0, 0.72, 0.35)
    colour("LaunchBlack", 0.035, 0.035, 0.04)
    app_icon()
    television()
    stack(ROOT / "VisionIcon", [(1024, 1024, 1)], "vision", "vision")
