#!/usr/bin/env python3
"""Make the starting Windows folder ("prefix") for the finished Proton.

Usage: make_prefix.py <template .txz> <finished Proton dir> <output .txz>
The template supplies the folder layout, the registry (text files) and Wine's data files.
Every Windows program or library in it is replaced by the one from this build; one that this
build does not have is left out. Prints what was replaced, left out and kept.
"""
import io
import os
import struct
import sys
import tarfile

ARCH_DIR = {0x14C: "i386-windows", 0x8664: "aarch64-windows", 0xAA64: "aarch64-windows"}
# Files that Wine's setup copies under another name.
RENAMED = {("winsxs", "comctl32.dll"): "comctl32_v6.dll"}


def machine(data):
    """PE machine type, 0 for an older Windows format, None when not a program."""
    if data[:2] != b"MZ":
        return None
    offset = struct.unpack_from("<I", data, 60)[0]
    if data[offset:offset + 4] != b"PE\0\0":
        return 0
    return struct.unpack_from("<H", data, offset + 4)[0]


def main():
    template, proton, output = sys.argv[1:4]
    built = {}
    for folder in set(ARCH_DIR.values()):
        root = os.path.join(proton, "lib/wine", folder)
        built[folder] = {f.lower(): os.path.join(root, f) for f in os.listdir(root)}
    counts = {"replaced": 0, "left out": 0, "kept": 0}
    with tarfile.open(template) as src, tarfile.open(output, "w:xz") as dst:
        for m in src:
            parts = m.name.lower().split("/")
            if parts[-1].startswith("._"):  # macOS metadata
                continue
            m.uid = m.gid = 0
            m.uname = m.gname = ""
            if "dosdevices" in parts and m.issym() and parts[-1] != "c:":
                continue  # the app creates its own drive links
            if not m.isfile():
                dst.addfile(m)
                continue
            data = src.extractfile(m).read()
            kind = machine(data)
            if kind is None:
                counts["kept"] += 1
                print("kept", len(data), m.name)
            else:
                name = parts[-1]
                if "winsxs" in parts and "common-controls" in m.name and "_6.0." in m.name:
                    name = RENAMED.get(("winsxs", name), name)
                path = built.get(ARCH_DIR.get(kind), {}).get(name)
                if path is None:
                    counts["left out"] += 1
                    print("left out", m.name)
                    continue
                with open(path, "rb") as f:
                    data = f.read()
                counts["replaced"] += 1
            m.size = len(data)
            dst.addfile(m, io.BytesIO(data))
    print(counts)


if __name__ == "__main__":
    main()
