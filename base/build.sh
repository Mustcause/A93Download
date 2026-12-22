#!/usr/bin/env bash
# Put together the Linux files that Wine needs on Android: libraries from Termux, plus the few
# parts Termux does not have, built here from source.
# Usage: base/build.sh <work dir> <output dir>
# Set TERMUX_ROOT to an already unpacked Termux tree to skip downloading the packages.
set -euo pipefail

FFMPEG_REPO=https://github.com/FFmpeg/FFmpeg
FFMPEG_COMMIT=db69d06eeeab4f46da15030a80d539efb4503ca8 # tag n7.1.1, the version Proton is built against
GST_REPO=https://github.com/GStreamer/gstreamer
GST_VERSION=1.28.10
GST_COMMIT=fea5694389465beb0db27ded66e40c9be4e705bf # tag 1.28.10
PROTON_REPO=https://github.com/GameNative/proton-wine
PROTON_COMMIT=058a97e491dbb31b6b26230168837c39df227493 # same commit as proton/build.sh
WINLATOR_REPO=https://github.com/brunodev85/winlator
WINLATOR_COMMIT=21fb449e9792825dfbaa220c307c0da7f18d074d
ADRENOTOOLS_REPO=https://github.com/Pipetto-crypto/libadrenotools
ADRENOTOOLS_COMMIT=228c36135fcf077538e4f6d74a27a76b463c879b
LINKERNSBYPASS_REPO=https://github.com/Pipetto-crypto/liblinkernsbypass
LINKERNSBYPASS_COMMIT=b10d48548d608dfca38ffc449d0350335b2f3737
PATCHES=https://raw.githubusercontent.com/utkarshdalal/GameNative/7a79381ec48c40ec3db97f118b3a0534dad05445/app/src/main/cpp/extras/adrenotools-patches
PATCH1=0001-linkernsbypass-resolve-on-first-use-and-unguard-the-right-page.patch
PATCH1_SHA256=41ecd44080089e919f6b943165145b57e6852a29b8301b807c1a2aa870ff9471
PATCH2=0002-hook-impl-check-linkernsbypass-before-use.patch
PATCH2_SHA256=909fa2061b7b90ec9852e28b1048e999b5e6207cd75d56500027361481536a39
# The Vulkan wrapper shows the phone's own graphics driver to Wine. It is a copy of Mesa from
# November 2024 with src/vulkan/wrapper added. The script stops if it differs from that Mesa
# commit anywhere outside WRAPPER_ALLOWED.
WRAPPER_REPO=https://github.com/GameNative/mesa
WRAPPER_COMMIT=9a4c3d04fdcbd97801afa1c1405507e7dde750ee
MESA_REPO="${MESA_REPO:-https://gitlab.freedesktop.org/mesa/mesa.git}"
MESA_COMMIT=e8d1b13f5e414da7ee26262654b071f78b70be88
WRAPPER_ALLOWED='^(src/vulkan/wrapper/|src/vulkan/wsi/|src/vulkan/meson\.build$|src/vulkan/runtime/vk_device\.c$|src/util/(anon_file|rand_xor)\.c$|src/android_stub/nativewindow_stub\.cpp$|include/vulkan/vk_android_native_buffer\.h$|meson\.build$|meson_options\.txt$|subprojects/(libadrenotools\.wrap$|packagefiles/)|\.github/|\.gitignore$|README\.rst$|Dockerfile$|android\.toml$|shims\.zip$)'
NDK_SHA256=601246087a682d1944e1e16dd85bc6e49560fe8b6d61255be2829178c8ed15d9
LIBERATION_URL=http://archive.ubuntu.com/ubuntu/pool/main/f/fonts-liberation/fonts-liberation_2.1.5-3_all.deb
LIBERATION_SHA256=065c2ab1abc9108b17d401016dc594b79750904390f095845c93bb06e1153acc
TERMUX_PACKAGES="alsa-lib pulseaudio fontconfig freetype libgnutls libgmp glib
  gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad gst-plugins-ugly sdl2
  libx11 libxext libxcursor libxfixes libxi libxrandr libxrender libxcomposite libxcb
  libxshmfence libxau libxdmcp xorgproto libdrm libandroid-shmem vulkan-loader-generic
  zstd libc++ ca-certificates openssl ttf-dejavu termux-licenses"

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1" "$2"
work=$(cd "$1" && pwd)
out=$(cd "$2" && pwd)

fetch_commit() { # <repo> <commit> <dir>
  git init -q "$3"
  git -C "$3" fetch -q --depth 1 "$1" "$2"
  git -C "$3" -c advice.detachedHead=false checkout -q FETCH_HEAD
  test "$(git -C "$3" rev-parse HEAD)" = "$2"
}
fetch_file() { # <url> <sha256> <file>
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | sha256sum -c -
}

echo "::group::Sources"
fetch_commit "$FFMPEG_REPO" "$FFMPEG_COMMIT" "$work/ffmpeg" &
fetch_commit "$GST_REPO" "$GST_COMMIT" "$work/gstreamer" &
fetch_commit "$PROTON_REPO" "$PROTON_COMMIT" "$work/proton-wine" &
fetch_commit "$WINLATOR_REPO" "$WINLATOR_COMMIT" "$work/winlator" &
fetch_commit "$ADRENOTOOLS_REPO" "$ADRENOTOOLS_COMMIT" "$work/adrenotools" &
fetch_commit "$LINKERNSBYPASS_REPO" "$LINKERNSBYPASS_COMMIT" "$work/linkernsbypass" &
fetch_commit "$WRAPPER_REPO" "$WRAPPER_COMMIT" "$work/wrapper" &
fetch_file "$PATCHES/$PATCH1" "$PATCH1_SHA256" "$work/$PATCH1" &
fetch_file "$PATCHES/$PATCH2" "$PATCH2_SHA256" "$work/$PATCH2" &
fetch_file "$LIBERATION_URL" "$LIBERATION_SHA256" "$work/liberation.deb" &
if [ -z "${NDK:-}" ]; then
  fetch_file https://dl.google.com/android/repository/android-ndk-r27d-linux.zip "$NDK_SHA256" "$work/ndk.zip" &
fi
for job in $(jobs -p); do wait "$job"; done
if [ -z "${NDK:-}" ]; then
  unzip -q "$work/ndk.zip" -d "$work"
  rm "$work/ndk.zip"
  NDK="$work/android-ndk-r27d"
fi
bin="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
rm -rf "$work/adrenotools/lib/linkernsbypass"
cp -r "$work/linkernsbypass" "$work/adrenotools/lib/linkernsbypass"
for p in "$PATCH1" "$PATCH2"; do
  patch -d "$work/adrenotools" -p1 --forward --batch --fuzz=0 -i "$work/$p"
done
echo "::endgroup::"

echo "Comparing the Vulkan wrapper with Mesa commit $MESA_COMMIT"
git -C "$work/wrapper" fetch -q --depth 1 --filter=blob:none "$MESA_REPO" "$MESA_COMMIT"
changed=$(git -C "$work/wrapper" diff --no-renames --name-only "$MESA_COMMIT" HEAD)
if other=$(grep -vE "$WRAPPER_ALLOWED" <<< "$changed"); then
  echo "These files differ from Mesa:"
  echo "$other"
  exit 1
fi
rm -f "$work/wrapper/shims.zip"

echo "::group::Termux packages"
if [ -z "${TERMUX_ROOT:-}" ]; then
  TERMUX_ROOT="$work/termux"
  # shellcheck disable=SC2086
  python3 "$here/../proton/termux_sysroot.py" "$TERMUX_ROOT" $TERMUX_PACKAGES
fi
prefix="$TERMUX_ROOT/data/data/com.termux/files/usr"
echo "::endgroup::"

built="$work/built"
mkdir -p "$built/lib/alsa-lib" "$built/lib/gstreamer-1.0"
cc="$bin/aarch64-linux-android28-clang"

echo "::group::Small libraries"
"$cc" -O2 -Wall -std=gnu99 -shared -fPIC -Wl,-soname,libandroid-sysvshm.so \
  -I"$work/proton-wine/android/android_sysvshm" -o "$built/lib/libandroid-sysvshm.so" \
  "$work/proton-wine/android/android_sysvshm/android_sysvshm.c"
"$cc" -O2 -Wall -shared -fPIC -DPIC -I"$prefix/include" -L"$prefix/lib" \
  -o "$built/lib/alsa-lib/libasound_module_pcm_android_aserver.so" \
  "$work/winlator/android_alsa/module_pcm_android_aserver.c" -lasound
# --as-needed drops libandroid.so, which game processes cannot load.
cmake -S "$work/adrenotools" -B "$work/build-adrenotools" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-26 -DANDROID_STL=c++_static \
  -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
  "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--as-needed -Wl,--exclude-libs,ALL -llog"
cmake --build "$work/build-adrenotools" --target adrenotools hook_impl main_hook file_redirect_hook gsl_alloc_hook
for lib in adrenotools hook_impl main_hook file_redirect_hook gsl_alloc_hook; do
  cp "$(find "$work/build-adrenotools" -name "lib$lib.so" -type f)" "$built/lib/"
done
echo "::endgroup::"

echo "::group::FFmpeg"
(
  cd "$work/ffmpeg"
  # Only FFmpeg's own decoders: no network code, no outside libraries, no GPL parts.
  ./configure --prefix="$work/ffmpeg-install" --enable-cross-compile --target-os=linux --arch=aarch64 \
    --cc="$cc" --cxx="$cc++" --ar="$bin/llvm-ar" --ranlib="$bin/llvm-ranlib" --nm="$bin/llvm-nm" \
    --strip="$bin/llvm-strip" --sysroot="$bin/../sysroot" --disable-symver \
    --enable-shared --disable-static --enable-pic --disable-autodetect --disable-network \
    --disable-programs --disable-doc --disable-avdevice --disable-swscale --disable-postproc \
    --disable-encoders --disable-muxers --disable-devices --disable-filters --enable-filter=yadif \
    --extra-ldflags=-Wl,-z,max-page-size=16384
  make -j"$(nproc)"
  make install
) > "$work/ffmpeg.log" 2>&1 || { tail -n 40 "$work/ffmpeg.log"; exit 1; }
sed -n '/^License/p' "$work/ffmpeg.log"
cp -P "$work"/ffmpeg-install/lib/lib*.so* "$built/lib/"
echo "::endgroup::"

cross() { # <file> <api level> <extra pkg-config dirs> <compile args> <link args>
  cat > "$1" <<CROSS
[binaries]
c = '$bin/aarch64-linux-android$2-clang'
cpp = '$bin/aarch64-linux-android$2-clang++'
ar = '$bin/llvm-ar'
strip = '$bin/llvm-strip'
pkg-config = 'pkg-config'
[properties]
pkg_config_libdir = '$3'
[built-in options]
c_args = [$4]
cpp_args = [$4]
c_link_args = [$5]
cpp_link_args = [$5]
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8-a'
endian = 'little'
CROSS
}
# Termux's pkg-config files name the folder it uses on a phone; point them at the unpacked copy.
mkdir -p "$work/pkgconfig"
cp "$prefix"/lib/pkgconfig/*.pc "$work/pkgconfig/"
cp "$prefix"/share/pkgconfig/*.pc "$work/pkgconfig/" 2>/dev/null || true
sed -i "s#/data/data/com.termux/files/usr#$prefix#g" "$work"/pkgconfig/*.pc

echo "::group::GStreamer's FFmpeg plugin"
cross "$work/gst-cross.txt" 28 "$work/ffmpeg-install/lib/pkgconfig:$work/pkgconfig" \
  "'-I$prefix/include'" "'-L$prefix/lib', '-Wl,--allow-shlib-undefined'"
meson setup "$work/build-gst-libav" "$work/gstreamer/subprojects/gst-libav" --cross-file "$work/gst-cross.txt" \
  -Dbuildtype=release -Ddoc=disabled -Dtests=disabled --wrap-mode=nofallback
# Meson adds an empty -rpath here, which makes the linker swallow the next option.
sed -i 's/ -Wl,-rpath, / /' "$work/build-gst-libav/build.ninja"
ninja -C "$work/build-gst-libav"
cp "$work/build-gst-libav/ext/libav/libgstlibav.so" "$built/lib/gstreamer-1.0/"
echo "::endgroup::"

echo "::group::Vulkan wrapper"
rm -f "$work/wrapper/subprojects/libadrenotools.wrap"
cp -r "$work/adrenotools" "$work/wrapper/subprojects/libadrenotools"
flags="'-D__ANDROID_UNAVAILABLE_SYMBOLS_ARE_WEAK__', '-D__TERMUX__', '-D__USE_GNU', '-U__ANDROID__', '-I$prefix/include', '-include', 'fcntl.h', '-include', 'unistd.h'"
cross "$work/wrapper-cross.txt" 26 "$work/pkgconfig" "$flags" \
  "'-L$prefix/lib', '-landroid-shmem', '-Wl,-z,max-page-size=16384'"
meson setup "$work/build-wrapper" "$work/wrapper" --cross-file "$work/wrapper-cross.txt" \
  -Dbuildtype=release -Dcpp_rtti=false -Dgbm=disabled -Dopengl=false -Dllvm=disabled \
  -Dshared-llvm=disabled -Dplatforms=x11 -Dgallium-drivers= -Dxmlconfig=disabled -Dvulkan-drivers=wrapper -Dzstd=disabled
ninja -C "$work/build-wrapper" src/vulkan/wrapper/libvulkan_wrapper.so
cp "$work/build-wrapper/src/vulkan/wrapper/libvulkan_wrapper.so" "$built/lib/"
echo "::endgroup::"

dpkg-deb -x "$work/liberation.deb" "$work/liberation"
mkdir -p "$built/doc"
cp "$work/ffmpeg/COPYING.LGPLv2.1" "$built/doc/FFmpeg-and-gst-libav.txt"
cp "$work/adrenotools/LICENSE" "$built/doc/adrenotools.txt"
cp "$work/winlator/LICENSE" "$built/doc/android_aserver.txt"
cp "$work/wrapper/docs/license.rst" "$built/doc/mesa-wrapper.rst"
cp "$work/liberation/usr/share/doc/fonts-liberation/copyright" "$built/doc/liberation-fonts.txt"

echo "Files that go in the package, and the Termux or built library that needs each one:"
python3 "$here/assemble.py" "$prefix" "$built" "$work/liberation/usr/share/fonts/truetype/liberation" "$bin" "$work/stage"
file="$out/imagefs_bionic.txz"
rm -f "$file"
tar -C "$work/stage" --owner=0 --group=0 --numeric-owner --sort=name -I 'xz -9e -T0' -cf "$file" .
sha256sum "$file"
