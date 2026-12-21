#!/usr/bin/env bash
# Build Mesa's Turnip driver for Android from an unmodified Mesa release and
# package it as an AdrenoTools zip.
# Usage: turnip/build.sh <work dir> <output dir>
set -euo pipefail

MESA_REPO=https://gitlab.freedesktop.org/mesa/mesa.git
MESA_VERSION=26.3.2
NDK_ZIP=android-ndk-r28c-linux.zip
NDK_SHA256=dfb20d396df28ca02a8c708314b814a4d961dc9074f9a161932746f815aa552f
ANDROID_API=35

mkdir -p "$1" "$2"
work=$(cd "$1" && pwd)
out=$(cd "$2" && pwd)

curl -fsSL --retry 3 -o "$work/$NDK_ZIP" "https://dl.google.com/android/repository/$NDK_ZIP"
echo "$NDK_SHA256  $work/$NDK_ZIP" | sha256sum -c -
unzip -q "$work/$NDK_ZIP" -d "$work"
rm "$work/$NDK_ZIP"
bin=$work/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin

git -c advice.detachedHead=false clone -q --depth 1 --branch "mesa-$MESA_VERSION" "$MESA_REPO" "$work/mesa"
commit=$(git -C "$work/mesa" rev-parse HEAD)
test "$(tr -d '[:space:]' < "$work/mesa/VERSION")" = "$MESA_VERSION"

mkdir -p "$work/no-host-packages"
cat > "$work/cross.ini" <<INI
[binaries]
ar = '$bin/llvm-ar'
c = '$bin/aarch64-linux-android$ANDROID_API-clang'
cpp = ['$bin/aarch64-linux-android$ANDROID_API-clang++', '-fno-exceptions', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '--start-no-unused-arguments', '-static-libstdc++', '--end-no-unused-arguments']
c_ld = '$bin/ld.lld'
cpp_ld = '$bin/ld.lld'
strip = '$bin/llvm-strip'
pkg-config = ['env', 'PKG_CONFIG_LIBDIR=$work/no-host-packages', 'pkg-config']

[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8'
endian = 'little'
INI

meson setup "$work/build" "$work/mesa" \
  --cross-file "$work/cross.ini" \
  --prefix "$work/install" --libdir lib \
  -Dbuildtype=release -Dstrip=true \
  -Dplatforms=android -Dplatform-sdk-version="$ANDROID_API" -Dandroid-stub=true \
  -Dandroid-libbacktrace=disabled -Degl=disabled \
  -Dgallium-drivers= -Dvideo-codecs= \
  -Dvulkan-drivers=freedreno -Dfreedreno-kmds=kgsl -Dvulkan-beta=true
ninja -C "$work/build" install

mkdir -p "$work/package"
cp "$work/install/lib/libvulkan_freedreno.so" "$work/package/"
cat > "$work/package/meta.json" <<JSON
{
  "schemaVersion": 1,
  "name": "Turnip $MESA_VERSION",
  "description": "Unmodified Mesa $MESA_VERSION, commit $commit",
  "author": "Mustcause/A93Download",
  "packageVersion": "1",
  "vendor": "Mesa",
  "driverVersion": "Mesa $MESA_VERSION",
  "minApi": 27,
  "libraryName": "libvulkan_freedreno.so"
}
JSON
zip="$out/turnip-$MESA_VERSION.zip"
rm -f "$zip"
(cd "$work/package" && zip -9 -q -X "$zip" libvulkan_freedreno.so meta.json)

echo "Mesa commit: $commit"
sha256sum "$work/package/libvulkan_freedreno.so" "$zip"
