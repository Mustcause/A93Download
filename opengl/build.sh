#!/usr/bin/env bash
# Build Mesa's OpenGL-on-Vulkan driver (Zink) for Windows programs running in Wine.
# Usage: opengl/build.sh <work dir> <output dir>
# Source: an unmodified Mesa release. Produces opengl32.dll and libgallium_wgl.dll in 64-bit x86
# (system32) and 32-bit x86 (syswow64) versions.
set -euo pipefail

MESA_VERSION=26.3.2
MESA_COMMIT=959338a325b2ef29977b68cd67fd34df39a97093 # tag mesa-26.3.2
MESA_REPO="${MESA_REPO:-https://gitlab.freedesktop.org/mesa/mesa.git}"
MINGW=llvm-mingw-20250920-ucrt-ubuntu-22.04-x86_64
MINGW_SHA256=8dd8c34fc051a50c2fae86015f35057f8aae93fe1e19b34537ef1269a8b4c772

ZLIB=1.3.1
ZLIB_SHA256=9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23

mkdir -p "$1" "$2"
work=$(cd "$1" && pwd)
out=$(cd "$2" && pwd)

git init -q "$work/mesa"
git -C "$work/mesa" fetch -q --depth 1 "$MESA_REPO" "$MESA_COMMIT"
git -C "$work/mesa" -c advice.detachedHead=false checkout -q FETCH_HEAD
test "$(git -C "$work/mesa" rev-parse HEAD)" = "$MESA_COMMIT"
test "$(tr -d '[:space:]' < "$work/mesa/VERSION")" = "$MESA_VERSION"

curl -fsSL --retry 3 -o "$work/mingw.tar.xz" \
  "https://github.com/bylaws/llvm-mingw/releases/download/20250920/$MINGW.tar.xz"
echo "$MINGW_SHA256  $work/mingw.tar.xz" | sha256sum -c -
tar -xJf "$work/mingw.tar.xz" -C "$work"
bin="$work/$MINGW/bin"
curl -fsSL --retry 3 -o "$work/zlib.tar.gz" "https://github.com/madler/zlib/releases/download/v$ZLIB/zlib-$ZLIB.tar.gz"
echo "$ZLIB_SHA256  $work/zlib.tar.gz" | sha256sum -c -

build() { # <cpu> <folder>
  local zlib="$work/zlib-$1"
  mkdir -p "$zlib/src" "$zlib/include" "$zlib/lib/pkgconfig"
  tar -xzf "$work/zlib.tar.gz" -C "$zlib/src" --strip-components=1
  make -s -C "$zlib/src" -f win32/Makefile.gcc PREFIX="$bin/$1-w64-mingw32-" CC="$bin/$1-w64-mingw32-clang" libz.a
  cp "$zlib/src/zlib.h" "$zlib/src/zconf.h" "$zlib/include/"
  cp "$zlib/src/libz.a" "$zlib/lib/"
  printf 'Name: zlib\nDescription: zlib\nVersion: %s\nLibs: -L%s/lib -lz\nCflags: -I%s/include\n' \
    "$ZLIB" "$zlib" "$zlib" > "$zlib/lib/pkgconfig/zlib.pc"
  cat > "$work/$1.txt" <<CROSS
[binaries]
c = '$bin/$1-w64-mingw32-clang'
cpp = '$bin/$1-w64-mingw32-clang++'
ar = '$bin/llvm-ar'
strip = '$bin/llvm-strip'
windres = '$bin/$1-w64-mingw32-windres'
pkg-config = 'pkg-config'
[properties]
pkg_config_libdir = '$zlib/lib/pkgconfig'
[host_machine]
system = 'windows'
cpu_family = '${1/i686/x86}'
cpu = '$1'
endian = 'little'
CROSS
  meson setup "$work/build-$1" "$work/mesa" --cross-file "$work/$1.txt" \
    -Dbuildtype=release -Db_ndebug=true -Ddefault_library=static --wrap-mode=nofallback \
    -Dplatforms=windows -Dgallium-drivers=zink -Dvulkan-drivers= -Dopengl=true \
    -Dgles1=disabled -Dgles2=disabled -Degl=disabled -Dglx=disabled -Dllvm=disabled \
    -Dshared-glapi=enabled -Dxmlconfig=disabled -Dbuild-tests=false \
    -Dc_link_args=-static -Dcpp_link_args=-static
  ninja -C "$work/build-$1"
  mkdir -p "$work/stage/$2"
  for dll in opengl32.dll libgallium_wgl.dll; do
    "$bin/llvm-strip" -o "$work/stage/$2/$dll" "$(find "$work/build-$1" -name "$dll" -type f)"
    echo "$2/$dll needs:" \
      "$("$bin/llvm-readobj" --coff-imports "$work/stage/$2/$dll" | sed -n 's/^  Name: //p' | sort -u | tr '\n' ' ')"
  done
}
build x86_64 system32
build i686 syswow64
cp "$work/mesa/docs/license.rst" "$work/stage/MESA-LICENSE.rst"

file="$out/zink-$MESA_VERSION.tzst"
rm -f "$file"
tar -C "$work/stage" --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -I 'zstd -19 -T0' -cf "$file" .
echo "Mesa $MESA_VERSION, commit $MESA_COMMIT"
sha256sum "$file"
