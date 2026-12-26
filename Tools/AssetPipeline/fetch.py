#!/usr/bin/env python3
"""Download the raw third-party assets listed in manifest.json.

Every file is checked against the hash its publisher lists (MD5 for Poly Haven, git blob SHA-1 for
Rocketbox) before it is accepted, and the Rocketbox revision is pinned, so a re-run gives the same bytes.

    python3 fetch.py --cache DIR [props] [textures] [actors] [clips]
"""
import argparse
import hashlib
import json
import pathlib
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = pathlib.Path(__file__).resolve().parent
MANIFEST = json.loads((HERE / "manifest.json").read_text())
AGENT = "asset-fetch/1.0"


def curl(url, out=None):
    # Give up on a stalled connection rather than a slow one, and pick up where a broken transfer stopped.
    command = ["curl", "-fsSL", "--speed-limit", "1000", "--speed-time", "45", "-A", AGENT, url]
    if out:
        out.parent.mkdir(parents=True, exist_ok=True)
        command += ["-C", "-", "-o", str(out)]
    for _ in range(6):
        result = subprocess.run(command, capture_output=True, check=False)
        if result.returncode == 0:
            break
    if result.returncode != 0:
        raise RuntimeError(f"{url}: {result.stderr.decode().strip()}")
    return result.stdout


def md5(path):
    return hashlib.md5(path.read_bytes()).hexdigest()


def git_blob_sha(path):
    data = path.read_bytes()
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def download(job):
    url, out, digest, expected = job
    if out.exists():
        if digest(out) == expected:
            return "cached"
    curl(url, out)
    if digest(out) != expected:
        out.unlink()
        raise RuntimeError(f"{url}: checksum mismatch")
    return "fetched"


def run(jobs, label):
    with ThreadPoolExecutor(6) as pool:
        results = list(pool.map(download, jobs))
    print(f"{label}: {len(jobs)} files, {results.count('fetched')} fetched, {results.count('cached')} cached")


def polyhaven_files(asset):
    return json.loads(curl(f"https://api.polyhaven.com/files/{asset}"))


def fetch_props(cache):
    names, res = MANIFEST["polyhaven"]["models"], MANIFEST["polyhaven"]["resolution"]
    with ThreadPoolExecutor(10) as pool:
        listings = list(pool.map(polyhaven_files, names))
    jobs = []
    for name, listing in zip(names, listings):
        gltf = listing["gltf"][res]["gltf"]
        root = cache / "props" / name
        jobs.append((gltf["url"], root / f"{name}.gltf", md5, gltf["md5"]))
        jobs += [(f["url"], root / rel, md5, f["md5"]) for rel, f in gltf["include"].items()]
    run(jobs, "props")


def fetch_textures(cache):
    names, res = MANIFEST["polyhaven"]["textures"], MANIFEST["polyhaven"]["resolution"]
    with ThreadPoolExecutor(10) as pool:
        listings = list(pool.map(polyhaven_files, names))
    jobs = []
    for name, listing in zip(names, listings):
        maps = {"diff": "Diffuse", "nor": "nor_gl", "arm": "arm"}
        for short, key in maps.items():
            if key not in listing:
                continue
            f = listing[key][res]["jpg"]
            jobs.append((f["url"], cache / "textures" / f"{name}_{short}.jpg", md5, f["md5"]))
    run(jobs, "textures")


def rocketbox_tree(cache):
    rb = MANIFEST["rocketbox"]
    path = cache / f"rocketbox-{rb['revision'][:12]}.json"
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(curl(f"https://api.github.com/repos/{rb['repository']}/git/trees/{rb['revision']}?recursive=1"))
    return {e["path"]: e["sha"] for e in json.loads(path.read_text())["tree"] if e["type"] == "blob"}


def rocketbox_url(path):
    rb = MANIFEST["rocketbox"]
    return f"https://raw.githubusercontent.com/{rb['repository']}/{rb['revision']}/{path.replace(' ', '%20')}"


def fetch_actors(cache, only=None):
    tree = rocketbox_tree(cache)
    jobs = []
    for actor in MANIFEST["rocketbox"]["actors"]:
        name = actor.split("/")[1]
        if only and name not in only:
            continue
        for path, sha in tree.items():
            if not path.startswith(f"Assets/Avatars/{actor}/"):
                continue
            if path.endswith("_facial.fbx") or path.lower().endswith(".tga"):
                jobs.append((rocketbox_url(path), cache / "actors" / name / path.split("/")[-1], git_blob_sha, sha))
    run(jobs, "actors")


def fetch_clips(cache):
    tree = rocketbox_tree(cache)
    jobs = []
    for clip in MANIFEST["rocketbox"]["clips"]:
        # "xy/" keeps the way along the floor in the clip, "xyz/" the height as well: turning, sitting down, standing up.
        folder, name = clip.split("/") if "/" in clip else ("static", clip)
        path = f"Assets/Animations/all_animations_max_motextr_{folder}/{name}.max.fbx"
        jobs.append((rocketbox_url(path), cache / "clips" / f"{name}.fbx", git_blob_sha, tree[path]))
    run(jobs, "clips")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", required=True, type=pathlib.Path)
    parser.add_argument("--actor", action="append", help="limit 'actors' to these names")
    parser.add_argument("what", nargs="*", default=["props", "textures", "actors", "clips"])
    args = parser.parse_args()
    for what in args.what:
        if what == "actors":
            fetch_actors(args.cache, args.actor)
        else:
            {"props": fetch_props, "textures": fetch_textures, "clips": fetch_clips}[what](args.cache)


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        sys.exit(f"error: {error}")
