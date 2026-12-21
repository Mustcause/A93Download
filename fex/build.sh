#!/usr/bin/env bash
# Build FEX's two Wine libraries (libarm64ecfex.dll and libwow64fex.dll) from an
# unmodified FEX release, with the options FEX's own wine_build workflow uses.
# Usage: fex/build.sh <work dir> <output dir>
# Set CONFIGURE_ONLY=1 to stop after the CMake configure step.
set -euo pipefail

FEX_REPO=https://github.com/FEX-Emu/FEX.git
FEX_VERSION=2612.1
FEX_COMMIT=89de358992ff7d14a789010f320d067866d9697d
LLVM_MINGW=llvm-mingw-20260922-ucrt-ubuntu-22.04-x86_64
LLVM_MINGW_SHA256=bb7bb7654b33d5aa8712acb837c963b2e0c56352560c76105270a3268c665c21

mkdir -p "$1" "$2"
work=$(cd "$1" && pwd)
out=$(cd "$2" && pwd)

curl -fsSL --retry 3 -o "$work/llvm-mingw.tar.xz" \
  "https://github.com/mstorsjo/llvm-mingw/releases/download/20260922/$LLVM_MINGW.tar.xz"
echo "$LLVM_MINGW_SHA256  $work/llvm-mingw.tar.xz" | sha256sum -c -
tar -xJf "$work/llvm-mingw.tar.xz" -C "$work"
rm "$work/llvm-mingw.tar.xz"
export PATH="$work/$LLVM_MINGW/bin:$PATH"

git -c advice.detachedHead=false clone -q --depth 1 --branch "FEX-$FEX_VERSION" "$FEX_REPO" "$work/fex"
cd "$work/fex"
test "$(git rev-parse HEAD)" = "$FEX_COMMIT"
# These three hold prebuilt test programs, which the build does not need.
for m in fex-posixtest-bins fex-gvisor-tests-bins fex-gcc-target-tests-bins; do
  git config "submodule.External/$m.update" none
done
git submodule update -q --init --depth 1 --jobs 4

for target in arm64ec wow64; do
  case $target in
    arm64ec) triple=arm64ec-w64-mingw32 ;;
    wow64) triple=aarch64-w64-mingw32 ;;
  esac
  cmake -S . -B "$work/build-$target" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_TOOLCHAIN_FILE=Data/CMake/toolchain_mingw.cmake \
    -DMINGW_TRIPLE=$triple -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=/usr/lib/wine/aarch64-windows \
    -DENABLE_LTO=False -DENABLE_ASSERTIONS=False -DENABLE_JEMALLOC_GLIBC_ALLOC=False \
    -DBUILD_TESTING=False -DTUNE_ARCH=generic -DTUNE_CPU=none -DRANGES_NATIVE=OFF
done
if [ "${CONFIGURE_ONLY:-0}" = 1 ]; then exit 0; fi

mkdir -p "$work/package"
for target in arm64ec wow64; do
  cmake --build "$work/build-$target"
  DESTDIR="$work/install" cmake --build "$work/build-$target" -t install
done
for dll in libarm64ecfex.dll libwow64fex.dll; do
  llvm-strip -o "$work/package/$dll" "$work/install/usr/lib/wine/aarch64-windows/$dll"
done

zip="$out/fex-$FEX_VERSION.zip"
rm -f "$zip"
(cd "$work/package" && zip -9 -q -X "$zip" libarm64ecfex.dll libwow64fex.dll)

echo "FEX commit: $FEX_COMMIT"
(cd "$work/package" && sha256sum ./*.dll)
sha256sum "$zip"
