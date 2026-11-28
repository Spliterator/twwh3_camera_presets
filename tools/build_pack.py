"""Build an uncompressed PFH5 mod pack from a directory tree.

usage: build_pack.py <src_dir> <out.pack>
"""
import os
import struct
import sys
import time


def main():
    src, out = sys.argv[1], sys.argv[2]
    files = []
    for dp, _, fs in os.walk(src):
        for fn in fs:
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, src).replace("/", "\\")
            files.append((rel, full))
    files.sort(key=lambda x: x[0].lower())

    index = bytearray()
    blobs = []
    for rel, full in files:
        with open(full, "rb") as f:
            data = f.read()
        index += struct.pack("<I", len(data)) + b"\x00" + rel.encode("utf-8") + b"\x00"
        blobs.append(data)

    # PFH5, type 3 (mod), no pack-file index, no per-file timestamps
    header = b"PFH5" + struct.pack("<6I", 3, 0, 0, len(files), len(index), int(time.time()))
    with open(out, "wb") as f:
        f.write(header + index + b"".join(blobs))
    for rel, _ in files:
        print("  ", rel)
    print(f"wrote {out} ({len(files)} files)")


if __name__ == "__main__":
    main()
