#!/usr/bin/env python3
"""Pick the files that Wine needs out of a Termux tree and our own builds.

Usage: assemble.py <termux prefix> <our builds> <liberation fonts> <ndk bin dir> <output dir>
Starts from ROOTS and the GStreamer plugins listed below and follows each library's list of
needed libraries, so nothing else from the Termux packages ends up in the result. Stops if a
library is missing.
"""
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

# Libraries that Wine, the graphics wrapper or the app open by name.
ROOTS = """
libX11.so libX11-xcb.so libXext.so libXcomposite.so libXcursor.so libXfixes.so libXi.so libXrandr.so
libXrender.so libasound.so libpulse.so libfontconfig.so libfreetype.so libgnutls.so libgmp.so
libSDL2-2.0.so libvulkan.so.1 libzstd.so.1 libandroid-shmem.so libc++_shared.so
libgstreamer-1.0.so libgstbase-1.0.so libgstvideo-1.0.so libgstaudio-1.0.so libgstapp-1.0.so
libgsttag-1.0.so libgstgl-1.0.so libglib-2.0.so.0 libgobject-2.0.so.0 libgio-2.0.so.0
libavcodec.so.61 libavformat.so.61 libavutil.so.59
libandroid-sysvshm.so libvulkan_wrapper.so libadrenotools.so libhook_impl.so libmain_hook.so
libfile_redirect_hook.so libgsl_alloc_hook.so
alsa-lib/libasound_module_pcm_android_aserver.so
""".split()
PLUGINS = """
coreelements typefindfunctions playback app audioconvert audioresample audiorate audioparsers
videoconvertscale videofilter videorate videoparsersbad deinterlace volume autodetect
ogg vorbis theora opus opusparse flac mpg123 wavparse avi isomp4 matroska flv id3demux apetag
icydemux asf mpegpsdemux mpegtsdemux adpcmdec alaw mulaw jpeg png subparse libav
""".split()
# Part of Android itself.
SYSTEM = set("libc.so libm.so libdl.so liblog.so libandroid.so libnativewindow.so libOpenSLES.so "
             "libaaudio.so libmediandk.so libEGL.so libGLESv2.so libz.so".split())
FONTS_CONF = """<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir prefix="relative">../../share/fonts</dir>
  <cachedir prefix="xdg">fontconfig</cachedir>
%s</fontconfig>
"""
ALIAS = """  <alias binding="same"><family>%s</family><accept><family>%s</family></accept></alias>
"""
# The Liberation fonts have the same letter widths as these Microsoft fonts.
ALIASES = {"Arial": "Liberation Sans", "Helvetica": "Liberation Sans", "Times New Roman": "Liberation Serif",
           "Courier New": "Liberation Mono", "Verdana": "DejaVu Sans", "sans-serif": "DejaVu Sans",
           "serif": "DejaVu Serif", "monospace": "DejaVu Sans Mono"}
OPENSSL_CONF = "openssl_conf = openssl_init\n\n[openssl_init]\n"
WRAPPER_ICD = """{
    "ICD": {
        "api_version": "1.3.289",
        "library_path": "libvulkan_wrapper.so"
    },
    "file_format_version": "1.0.0"
}
"""


def main():
    prefix, built, liberation, ndk, out = map(Path, sys.argv[1:])
    if out.exists():
        shutil.rmtree(out)
    usr = out / "usr"
    (usr / "lib").mkdir(parents=True)
    search = [built / "lib", prefix / "lib", prefix / "lib/pulseaudio"]

    def find(name):
        return next((d / name for d in search if (d / name).exists()), None)

    def needed(path):
        text = subprocess.run([ndk / "llvm-readelf", "-hd", path], check=True, capture_output=True, text=True).stdout
        if "AArch64" not in text:
            raise SystemExit(f"{path} is not an ARM64 library")
        return re.findall(r"\(NEEDED\).*\[(.*?)\]", text)

    queue = [(n, "opened by name") for n in ROOTS] + [(f"gstreamer-1.0/libgst{p}.so", "video plugin") for p in PLUGINS]
    done, missing = {}, []
    while queue:
        name, wanted_by = queue.pop(0)
        if name in done or name in SYSTEM:
            continue
        source = find(name)
        if source is None:
            missing.append(f"{name} (needed by {wanted_by})")
            done[name] = None
            continue
        done[name] = source
        target = usr / "lib" / name
        target.parent.mkdir(parents=True, exist_ok=True)
        real = source.resolve()
        # Keep one copy under the library's full name, with links for its other names.
        if real.name != source.name and real.parent == source.parent.resolve():
            if not (target.parent / real.name).exists():
                copy(real, target.parent / real.name, ndk)
            target.symlink_to(real.name)
        elif not target.exists():
            copy(real, target, ndk)
        origin = "built here" if built in source.parents else "Termux"
        print(f"  {name}: {origin}, {wanted_by}")
        queue += [(n, name) for n in needed(real)]
    if missing:
        raise SystemExit("Missing libraries:\n  " + "\n  ".join(missing))
    lib = usr / "lib"
    if not (lib / "libSDL2-2.0.so.0").exists():
        (lib / "libSDL2-2.0.so.0").symlink_to("libSDL2-2.0.so")

    for folder in ("share/alsa", "share/X11/locale", "share/X11/xkb"):
        if (prefix / folder).exists():
            shutil.copytree(prefix / folder, usr / folder, symlinks=True)
    (usr / "share/alsa/android_aserver.conf").write_text(ASERVER_CONF)
    icd = usr / "share/vulkan/icd.d"
    icd.mkdir(parents=True)
    (icd / "wrapper_icd.aarch64.json").write_text(WRAPPER_ICD)
    for folder in ("implicit_layer.d", "explicit_layer.d"):
        (usr / "share/vulkan" / folder).mkdir()

    fonts = usr / "share/fonts/truetype"
    fonts.mkdir(parents=True)
    for source in [*liberation.glob("*.ttf"), *(prefix / "share/fonts").rglob("DejaVu*.ttf")]:
        shutil.copy(source, fonts / source.name)
    if len(list(fonts.glob("Liberation*"))) != 12 or not list(fonts.glob("DejaVu*")):
        raise SystemExit("fonts missing")

    etc = usr / "etc"
    (etc / "fonts").mkdir(parents=True)
    (etc / "fonts/fonts.conf").write_text(FONTS_CONF % "".join(ALIAS % a for a in ALIASES.items()))
    (etc / "tls/certs").mkdir(parents=True)
    shutil.copy(prefix / "etc/tls/cert.pem", etc / "tls/cert.pem")
    (etc / "tls/openssl.cnf").write_text(OPENSSL_CONF)
    (etc / "xdg").mkdir()

    docs = usr / "share/doc"
    shutil.copytree(built / "doc", docs)
    for source in sorted((prefix / "share/doc").glob("*/copyright*")):
        target = docs / source.parent.name / source.name
        target.parent.mkdir(exist_ok=True)
        shutil.copy(source, target)  # follows links to Termux's shared licence texts

    for folder in ("bin", "tmp/.X11-unix", "tmp/.sound", "tmp/.sysvshm", "var/cache"):
        (usr / folder).mkdir(parents=True)
    for folder in ("home", "opt", "storage"):
        (out / folder).mkdir()
    for name in ("bin", "etc", "lib", "share", "tmp", "var"):
        (out / name).symlink_to(f"usr/{name}")
    for path in usr.rglob("*"):
        if path.is_symlink() and not path.exists():
            raise SystemExit(f"broken link: {path.relative_to(out)} -> {os.readlink(path)}")


ASERVER_CONF = """pcm.android_aserver {
    type android_aserver
}
ctl.android_aserver {
    type android_aserver
}
pcm.!default {
    type android_aserver
}
ctl.!default {
    type android_aserver
}
"""


def copy(source, target, ndk):
    subprocess.run([ndk / "llvm-strip", "--strip-unneeded", "-o", target, source], check=True)
    target.chmod(0o755)


if __name__ == "__main__":
    main()
