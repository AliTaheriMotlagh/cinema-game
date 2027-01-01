"""Put textures of one size each together to one texture with all of its sizes:

    python3 levels.py OUT.ktx LARGEST.ktx SMALLER.ktx ...

For hair, whose smaller copies cook_hair.py makes itself. Takes the largest picture of every file and needs nothing but Python.
"""
import pathlib
import struct
import sys

out, files = pathlib.Path(sys.argv[1]), [pathlib.Path(f).read_bytes() for f in sys.argv[2:]]
head = list(struct.unpack("<13I", files[0][12:64]))
largest = []
for i, data in enumerate(files):
    fields = struct.unpack("<13I", data[12:64])
    wide, high = (max(1, v >> i) for v in head[6:8])
    assert fields[:6] == tuple(head[:6]) and fields[6:8] == (wide, high), f"{sys.argv[2 + i]} is {fields[6]} by {fields[7]}, and not {wide} by {high}"
    at = 64 + fields[12]
    size = struct.unpack("<I", data[at:at + 4])[0]
    assert size == (wide + 5) // 6 * ((high + 5) // 6) * 16, f"{sys.argv[2 + i]} does not hold blocks of 6 by 6"
    largest.append(data[at:at + 4 + size])
head[11:13] = [len(largest), 0]
out.write_bytes(files[0][:12] + struct.pack("<13I", *head) + b"".join(largest))
print(f"{out.name}: {head[6]} by {head[7]}, {len(largest)} sizes")
