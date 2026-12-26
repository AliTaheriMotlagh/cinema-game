#!/usr/bin/env python3
"""Packs the weights of a voice or a reader into one small file that the game reads (SoundLab/Speech/Weights.swift).

    pack.py voice CHECKPOINT.pt OUT.voice [SPEAKER to leave out]
    pack.py reader MODEL.safetensors OUT.reader
    pack.py letters G2P.npz G2P.json OUT.letters

Where the files come from, and under which licences, stands in THIRD_PARTY.md. Matrices become 8-bit numbers with one
scale for each row, everything else 16-bit floats. The file: "RCVOICE1", the length of a JSON list, the list, the numbers.
"""
import json
import struct
import sys

import numpy as np


def quantised(m):
    scale = np.abs(m).max(axis=1) / 127
    scale[scale == 0] = 1
    return scale.astype("<f4").tobytes() + np.clip(np.rint(m / scale[:, None]), -127, 127).astype("i1").tobytes()


def pack(path, config, tensors):
    entries, blobs, at = [], [], 0
    for name, value in tensors.items():
        value = np.asarray(value, dtype=np.float32)
        # Convolutions are matrices too: one row for each channel that comes out.
        rows = value.reshape(value.shape[0], -1) if value.ndim > 1 else value.reshape(1, -1)
        small = value.ndim < 2 or rows.shape[1] < 16
        blob = value.astype("<f2").tobytes() if small else quantised(rows)
        blob += b"\0" * (-len(blob) % 16)
        entries.append({"name": name, "shape": list(value.shape), "kind": "half" if small else "byte", "at": at})
        blobs.append(blob)
        at += len(blob)
    head = json.dumps({"config": config, "tensors": entries}, ensure_ascii=False, separators=(",", ":")).encode()
    head += b" " * (-(12 + len(head)) % 16)
    with open(path, "wb") as f:
        f.write(b"RCVOICE1" + struct.pack("<I", len(head)) + head)
        for blob in blobs:
            f.write(blob)
    print(path, round((12 + len(head) + at) / 1e6, 2), "MB,", sum(np.asarray(t).size for t in tensors.values()), "numbers")


def main():
    kind, *files = sys.argv[1:]
    if kind == "voice":
        import torch
        state = torch.load(files[0], map_location="cpu", weights_only=True)
        numbers = {k: v.numpy().copy() for k, v in state["model"].items()}
        state["config"]["speakers"] = list(state["config"]["speakers"])
        # Somebody who only read the news and never agreed to be an actor stays out of the game.
        for speaker in files[2:]:
            row = state["config"]["speakers"].index(speaker)
            state["config"]["speakers"][row] = "nobody"
            for name in ("voices.weight", "frame_voices.weight"):
                numbers[name][row] = 0
        pack(files[1], state["config"], numbers)
    elif kind == "reader":
        from safetensors.numpy import load_file
        weights = {k: v for k, v in load_file(files[0]).items() if k not in ("encoder.embed_tokens.weight", "decoder.embed_tokens.weight")}
        pack(files[1], {}, weights)
    elif kind == "letters":
        with np.load(files[0]) as arrays:
            pack(files[2], json.load(open(files[1], encoding="utf-8")), {k: arrays[k] for k in arrays.files})
    else:
        sys.exit(__doc__)


main()
