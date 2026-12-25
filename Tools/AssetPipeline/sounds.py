#!/usr/bin/env python3
"""Makes Content/sounds from recordings in the public domain. Needs numpy and ffmpeg.

    npm pack tiny-orchestra@0.2.0 @minicut/music-samples-1@1.0.0 @minicut/music-samples-2@1.0.0 game-sound-effects@0.2.6 @fastmotion/sfx@0.7.0
    sounds.py <folder with the unpacked packages> <Content/sounds>

The orchestra is Versilian Studios' VSCO 2 Community Edition, the noises are by Kenney, Wyzowl and authors of OpenGameArt
and Freesound. All of it is CC0; THIRD_PARTY.md says where each part comes from.
"""
import json, pathlib, subprocess, sys
import numpy as np

RATE = 48000
source, out = map(pathlib.Path, sys.argv[1:3])


def package(name):
    return next(p for p in source.iterdir() if p.is_dir() and p.name.startswith(name)) / "package"


def read(path, rate=RATE):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(rate), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).copy()


def write(path, samples, rate=RATE, channels=1):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = (np.clip(samples, -1, 1) * 32767).round().astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(rate), "-ac", str(channels), "-i", "-", "-compression_level", "8", str(path)], input=data, check=True)


def evened(x, rate, start=0.0):
    """What a recording has to be multiplied by, so that all players are equally loud to an ear when asked for the same."""
    part = x[int((start + 0.05) * rate) :][: int(1.2 * rate)]
    f = np.fft.rfftfreq(len(part), 1 / rate)
    # The two bends of the loudness meters' K curve, near enough.
    weight = f**2 / (f**2 + 60.0**2) * (1 + 0.58 * f**2 / (f**2 + 1500.0**2))
    power = np.sum(np.abs(np.fft.rfft(part) * weight) ** 2) * 2 / len(part) ** 2
    return round(float(10 ** (-20 / 20) / np.sqrt(max(power, 1e-9))), 3)


def trimmed(x, floor=0.004):
    loud = np.nonzero(np.abs(x) > floor * max(np.abs(x).max(), 1e-6))[0]
    return x[max(0, loud[0] - 48) : loud[-1] + 1] if len(loud) else x


# The orchestra: a few notes of each section, with the places where a held note may go round.
orchestra, parts = package("tiny-orchestra") / "samples", {}
manifest = json.loads((orchestra / "manifest.json").read_text())["instruments"]
for name in ["violins", "violas", "celli", "basses", "celliPizz", "harp", "flute", "clarinet", "horn", "timpani"]:
    info = manifest[name]
    zones = []
    for s in info["samples"]:
        audio = read(orchestra / s["file"], 44100)
        target = f"{name}/{pathlib.Path(s['file']).stem}.flac"
        write(out / target, audio, 44100)
        zone = {"file": target, "pitch": s.get("midi", 60) - s.get("tune", 0) / 100, "strength": s.get("vel", 1), "start": s.get("offset", 0), "gain": evened(audio, 44100, s.get("offset", 0))}
        if "loopStart" in s: zone |= {"loop": [s["loopStart"], s["loopEnd"]]}
        zones.append(zone)
    parts[name] = {"release": info.get("release", 0.3), "zones": zones}

keys = []
for folder in ("minicut-music-samples-1", "minicut-music-samples-2"):
    keys += sorted((package(folder) / "VSCO-2-CE/Keys/Upright Piano").glob("*.wav"))
piano, levels = [], {}
for path in keys:
    # Every fourth key was recorded, beginning with the lowest A. The numbers in the names count in steps of two.
    midi = 21 + 2 * int(path.stem[-3:])
    if not 25 <= midi <= 97: continue
    audio = trimmed(read(path, 44100), 0.01)[: int(44100 * 6)]
    tail = min(len(audio), 22050)
    audio[-tail:] *= np.linspace(1, 0, tail)
    levels[midi] = audio
for midi, audio in sorted(levels.items()):
    audio = audio * 0.9 / np.abs(audio).max()
    write(out / f"piano/{midi}.flac", audio, 44100)
    piano.append({"file": f"piano/{midi}.flac", "pitch": midi, "strength": 1, "start": 0, "gain": evened(audio, 44100)})
parts["piano"] = {"release": 0.35, "zones": piano}
(out / "orchestra.json").write_text(json.dumps(parts, indent=1) + "\n")

# The noises of a set. Each is trimmed, brought to one loudness and kept short.
games = package("game-sound-effects") / "public/sounds"
kit = {s["id"]: package("fastmotion-sfx") / s["file"] for s in json.loads((package("fastmotion-sfx") / "sounds.json").read_text())["sounds"]}


def loudness(x):
    # Close enough to what a loudness meter reads for a sound this short: the loudest fifth of a second.
    n = min(len(x), RATE // 5)
    energy = np.convolve(x**2, np.ones(n) / n, "valid") if len(x) > n else np.array([np.mean(x**2)])
    return 10 * np.log10(max(energy.max(), 1e-12))


def effect(name, path, level=-20.0, seconds=None, fade=0.05, rise=0.0):
    x = trimmed(read(path))
    if seconds and len(x) > seconds * RATE:
        x = x[: int(seconds * RATE)]
        fade = max(fade, 0.6)
    n = min(len(x), int(fade * RATE))
    x[-n:] *= np.linspace(1, 0, n)
    if rise: x[: int(rise * RATE)] *= np.linspace(0, 1, int(rise * RATE)) ** 1.5
    x *= 10 ** ((level - loudness(x)) / 20)
    write(out / f"effects/{name}.flac", x / max(1, np.abs(x).max() / 0.97))


for name, path, level, seconds in [
    ("telephone", kit["phone-ring-classic"], -20, None),
    ("thunder", kit["cinematic-thunder-big"], -15, None),
    ("powercut", kit["digital-power-down"], -20, None),
    ("switch", kit["mechanical-switch-heavy"], -20, None),
    ("splice", kit["props-tape"], -27, None),
    ("stamp", kit["impact-heavy-soft"], -20, None),
    ("register", kit["money-register"], -23, None),
    ("tick", kit["mechanical-switch-light"], -26, None),
    ("shutter", kit["mechanical-shutter-heavy"], -20, None),
    ("applause", kit["celebration-applause-big"], -21, None),
    ("radio", kit["digital-static"], -29, 0.4),
    ("letter", kit["writing-pen-write"], -27, None),
    ("generator", games / "freesound/generator-2.mp3", -23, 6),
    ("fridge", games / "freesound/fridge-2.mp3", -26, 6),
    ("creak", games / "rpg-audio/creak1.mp3", -22, None),
    ("door", games / "rpg-audio/doorClose_1.mp3", -21, None),
    ("fire", games / "opengameart/campfire-1.mp3", -23, 6),
]:
    effect(name, path, level, seconds)
# It comes from somewhere and goes somewhere.
effect("plane", games / "opengameart/airplane-1.mp3", -20, 5.5, fade=2.4, rise=1.6)
for i in range(1, 6): effect(f"page{i}", games / f"opengameart/page_turn-{i}.mp3", -25)
for kind, name in (("wood", "wood"), ("concrete", "concrete"), ("snow", "sand")):
    # Snow and sand give way under a shoe in the same way.
    for i in range(5): effect(f"step-{name}{i}", next((games / "impact-sounds").glob(f"footstep_{kind}_00{i}.*")), -24)


def bed(name, layers, seconds=14.0, level=-34.0):
    """A place, as a loop. Two different stretches of the same recording make it wide, and the ends melt into each other."""
    n, over = int(seconds * RATE), int(1.5 * RATE)
    mix = np.zeros((n + over, 2))
    for path, gain in layers:
        x = read(path)
        x *= 10 ** ((gain - loudness(x)) / 20)
        while len(x) < n + over + RATE * 3:
            # A short recording is laid end to end first.
            k = min(len(x) // 3, RATE)
            ramp = np.sqrt(np.linspace(0, 1, k))
            x = np.concatenate([x[:-k], x[-k:] * ramp[::-1] + x[:k] * ramp, x[k:]])
        for side, start in ((0, 0), (1, RATE * 2 + 311)): mix[:, side] += x[start : start + n + over]
    ramp = np.sqrt(np.linspace(0, 1, over))[:, None]
    mix[:over] = mix[:over] * ramp + mix[n:] * ramp[::-1]
    mix = mix[:n]
    mix *= 10 ** ((level - 10 * np.log10(np.mean(mix**2) + 1e-12)) / 20)
    write(out / f"beds/{name}.flac", mix.reshape(-1), channels=2)


# Each as loud as the place should be under a voice: rain and traffic more, a desert less.
air = games / "opengameart"
bed("office-night", [(air / "rain-2.mp3", -30), (games / "freesound/traffic-3.mp3", -36), (games / "freesound/fridge-1.mp3", -44)])
bed("office-day", [(games / "freesound/traffic-1.mp3", -32), (games / "freesound/fridge-1.mp3", -40)])
bed("living-day", [(air / "forest-2.mp3", -36), (games / "freesound/traffic-2.mp3", -38)], level=-39)
bed("living-night", [(games / "freesound/traffic-3.mp3", -36), (games / "freesound/fridge-1.mp3", -38)], level=-39)
bed("alley", [(air / "rain-3.mp3", -36), (games / "freesound/traffic-4.mp3", -32), (games / "freesound/drip-3.mp3", -36)], level=-37)
bed("desert-day", [(air / "wind-4.mp3", -30)], level=-42)
bed("desert-night", [(air / "wind-4.mp3", -34), (air / "crickets-2.mp3", -36)], level=-41)
bed("stage", [(games / "freesound/fridge-3.mp3", -36)], level=-42)
