#!/usr/bin/env python3
"""Unpack the Termux libraries and headers that Wine is compiled against.

Usage: termux_sysroot.py <output dir> <package>...
Reads the package lists of Termux's own servers, resolves the dependencies, checks each
package against the sha256 in the list, and unpacks it. Prints name, version and sha256.
These files are only used for compiling: none of them is copied into the finished package.
"""
import hashlib
import io
import lzma
import os
import re
import sys
import tarfile
import urllib.request

REPOS = {
    "https://packages-cf.termux.dev/apt/termux-main": "dists/stable/main/binary-{}/Packages",
    "https://packages-cf.termux.dev/apt/termux-x11": "dists/x11/main/binary-{}/Packages",
}


def fetch(url):
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(request, timeout=120) as r:
                return r.read()
        except OSError:
            if attempt == 2:
                raise


def load_index():
    packages, provides = {}, {}
    for base, path in REPOS.items():
        for arch in ("aarch64", "all"):
            try:
                text = fetch(f"{base}/{path.format(arch)}").decode()
            except urllib.error.HTTPError as e:
                if arch == "all" and e.code == 404:
                    continue
                raise
            for block in text.strip().split("\n\n"):
                p = dict(re.findall(r"^([A-Za-z0-9-]+): (.*)$", block, re.M))
                p["url"] = f"{base}/{p['Filename']}"
                packages.setdefault(p["Package"], p)
                for name in names(p.get("Provides", "")):
                    provides.setdefault(name[0], p["Package"])
    return packages, provides


def names(field):
    """'a (>= 1), b | c' -> [['a'], ['b', 'c']]"""
    return [[re.sub(r"\(.*?\)", "", o).strip() for o in part.split("|")] for part in field.split(",") if part.strip()]


def unpack(deb, out):
    pos = 8  # "!<arch>\n"
    while pos < len(deb):
        name = deb[pos:pos + 16].decode().strip().rstrip("/")
        size = int(deb[pos + 48:pos + 58])
        body = deb[pos + 60:pos + 60 + size]
        if name.startswith("data.tar"):
            if not name.endswith(".xz"):
                raise SystemExit(f"unexpected archive type {name}")
            with tarfile.open(fileobj=io.BytesIO(lzma.decompress(body))) as t:
                t.extractall(out, filter="tar")
            return
        pos += 60 + size + size % 2
    raise SystemExit("no data archive in package")


def main():
    out, wanted = sys.argv[1], sys.argv[2:]
    os.makedirs(out, exist_ok=True)
    packages, provides = load_index()
    queue, done = list(wanted), set()
    while queue:
        name = queue.pop(0)
        name = name if name in packages else provides.get(name, name)
        if name in done:
            continue
        done.add(name)
        if name not in packages:
            raise SystemExit(f"Termux has no package {name}")
        p = packages[name]
        for options in names(p.get("Depends", "")):
            queue.append(next((o for o in options if o in packages or o in provides), options[0]))
    for name in sorted(done):
        p = packages[name]
        deb = fetch(p["url"])
        digest = hashlib.sha256(deb).hexdigest()
        if digest != p["SHA256"]:
            raise SystemExit(f"{name}: checksum mismatch")
        unpack(deb, out)
        print(name, p["Version"], digest)


if __name__ == "__main__":
    main()
