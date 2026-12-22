#!/usr/bin/env bash
# Build Proton (Wine) 11.0-3 for ARM64 Android from source.
# Usage: proton/build.sh <work dir> <output dir>
# Set STOP_BEFORE_CONFIGURE=1 to only fetch, check and prepare the sources.
#
# Source: Valve's Wine at tag proton-wine-11.0-3, plus the Android patches published in
# GameNative/proton-wine. The script stops if that repository differs from Valve's tag anywhere
# outside the folders listed in ALLOWED. lsteamclient and steam_helper are not built, because
# lsteamclient contains Valve's Steamworks SDK, whose licence does not allow sharing it.
set -euo pipefail

VERSION=11.0-3
VALVE_REPO=https://github.com/ValveSoftware/wine
VALVE_COMMIT=957ac7cfa4f533fe995b3cccdddf9646b25f16f0
SOURCE_REPO=https://github.com/GameNative/proton-wine
SOURCE_COMMIT=058a97e491dbb31b6b26230168837c39df227493
ALLOWED='^(android/|build-scripts/|\.github/|lsteamclient/|steam_helper/|configure\.ac$)'
NTSYNC_REPO=https://github.com/GameNative/ntsync-android
NTSYNC_COMMIT=56447e0e837c226c46035c493acabe189ceea0c7 # tag v0.2.0
FFMPEG_REPO=https://github.com/FFmpeg/FFmpeg
FFMPEG_COMMIT=db69d06eeeab4f46da15030a80d539efb4503ca8 # tag n7.1.1
PREFIX_COMMIT=6286ac456e4a8376e053ce1ce4f565bd37cc4af4
PREFIX_SHA256=ade99dc80b17086a269c038c9bc50167902103a9a61df763cba4d613543ff12a
NDK_SHA256=601246087a682d1944e1e16dd85bc6e49560fe8b6d61255be2829178c8ed15d9
MINGW=llvm-mingw-20250920-ucrt-ubuntu-22.04-x86_64
MINGW_SHA256=8dd8c34fc051a50c2fae86015f35057f8aae93fe1e19b34537ef1269a8b4c772
TERMUX_PACKAGES="alsa-lib pulseaudio fontconfig freetype libgnutls glib gstreamer gst-plugins-base sdl2
  libx11 libxext libxcursor libxfixes libxi libxrandr libxrender libxcomposite libxcb xorgproto
  libglvnd libglvnd-dev vulkan-headers vulkan-loader-generic libandroid-shmem libandroid-spawn"

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1" "$2"
work=$(cd "$1" && pwd)
out=$(cd "$2" && pwd)

# The build scripts look for everything under $HOME, so give them a separate one.
export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
export HOME="$work/home"
mkdir -p "$HOME/Android/Sdk/ndk" "$HOME/toolchains" "$HOME/termuxfs/aarch64"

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
src="$work/proton-wine"
fetch_commit "$SOURCE_REPO" "$SOURCE_COMMIT" "$src" &
fetch_commit "$NTSYNC_REPO" "$NTSYNC_COMMIT" "$work/ntsync-android" &
fetch_commit "$FFMPEG_REPO" "$FFMPEG_COMMIT" "$HOME/ffmpeg-7.1.1" &
fetch_file https://dl.google.com/android/repository/android-ndk-r27d-linux.zip "$NDK_SHA256" "$work/ndk.zip" &
fetch_file "https://github.com/bylaws/llvm-mingw/releases/download/20250920/$MINGW.tar.xz" "$MINGW_SHA256" "$work/mingw.tar.xz" &
fetch_file "https://raw.githubusercontent.com/GameNative/bionic-prefix-files/$PREFIX_COMMIT/prefixPack-arm64ec-11.txz" "$PREFIX_SHA256" "$work/template.txz" &
for job in $(jobs -p); do wait "$job"; done
unzip -q "$work/ndk.zip" -d "$work"
mv "$work/android-ndk-r27d" "$HOME/Android/Sdk/ndk/27.3.13750724"
tar -xJf "$work/mingw.tar.xz" -C "$HOME/toolchains"
rm "$work/ndk.zip" "$work/mingw.tar.xz"
echo "::endgroup::"

cd "$src"
echo "Comparing the source with Valve's tag proton-wine-$VERSION"
git fetch -q --depth 1 --filter=blob:none "$VALVE_REPO" "$VALVE_COMMIT"
changed=$(git diff --no-renames --name-only "$VALVE_COMMIT" HEAD)
if other=$(grep -vE "$ALLOWED" <<< "$changed"); then
  echo "These files differ from Valve's source:"
  echo "$other"
  exit 1
fi
echo "Only the Android patches, build scripts, Steam parts and configure.ac differ. configure.ac:"
git diff "$VALVE_COMMIT" HEAD -- configure.ac

sed -i -E '/^WINE_CONFIG_MAKEFILE\((lsteamclient|steam_helper)\)$/d' configure.ac
rm -rf lsteamclient steam_helper
echo "::group::autogen and Wine's build tools"
bash autogen.sh
if [ "${STOP_BEFORE_CONFIGURE:-0}" = 1 ]; then exit 0; fi
bash build-scripts/build-step0.sh
echo "::endgroup::"

echo "::group::Termux libraries to compile against"
# shellcheck disable=SC2086
python3 "$here/termux_sysroot.py" "$HOME/termuxfs/aarch64" $TERMUX_PACKAGES
echo "::endgroup::"

step() {
  echo "::group::$1"
  bash build-scripts/build-step-arm64ec.sh "$1" 2>&1 | tee "$work/step.log"
  echo "::endgroup::"
}
step --build-sysvshm
step --build-ffmpeg
NTSYNC_ANDROID_DIR="$work/ntsync-android" step --build-ntsync-android
test -f "$HOME/termuxfs/aarch64/data/data/com.termux/files/usr/lib/libntsync_android.a"
step --configure
if grep -E '^error: ' "$work/step.log"; then
  echo "A patch or the configure step failed"
  exit 1
fi
step --build
step --install

package="$HOME/compiled-files-aarch64"
python3 "$here/make_prefix.py" "$work/template.txz" "$package" "$package/prefixPack.txz"
cat > "$package/profile.json" <<JSON
{
  "type": "Proton",
  "versionName": "$VERSION-arm64ec",
  "versionCode": 100,
  "description": "Proton $VERSION built by Mustcause/A93Download from Valve's source and Android patches",
  "files": [],
  "wine": {"binPath": "bin", "libPath": "lib", "prefixPack": "prefixPack.txz"}
}
JSON
cp COPYING.LIB LICENSE "$package/"
file="$out/proton-$VERSION-arm64ec-100.wcp"
rm -f "$file"
tar -C "$package" --owner=0 --group=0 --numeric-owner -I 'zstd -T0 -19' -cf "$file" \
  bin lib share prefixPack.txz profile.json COPYING.LIB LICENSE

echo "Source commit: $SOURCE_COMMIT (Valve: $VALVE_COMMIT)"
sha256sum "$file"
