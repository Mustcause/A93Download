# A93Download

Open-source runtime files used by a private, privacy-cleaned build of GameNative (GPL-3.0).
Every file here is open source. Each file's sha256 is listed in `SHA256SUMS`, and the app checks it before use.
The original files came from GameNative's download server (downloads.gamenative.app) in December 2026.
Files marked "cleaned" had closed-source parts removed: Microsoft fonts and DLLs, Windows Media Player, Bink, Miles Sound System, nGlide, dgVoodoo, and macOS metadata files.

| File(s) | What it is | Licence | Source |
|---|---|---|---|
| imagefs_gamenative.txz (cleaned) | Wine-based Linux/Windows runtime | LGPL-2.1+ (Wine), various open licences for Linux libraries | https://gitlab.winehq.org/wine/wine, https://github.com/utkarshdalal/GameNative |
| imagefs_bionic.txz | Android-native Linux libraries (X11, PulseAudio, GStreamer, …) | Various open licences (MIT, LGPL, GPL) | https://github.com/termux/termux-packages |
| imagefs_patches_gamenative.tzst (cleaned) | Wine patches, ReactOS tools, DOSBox, 7-Zip, Steamless, Wine Mono/Gecko | LGPL-2.1+ (Wine, 7-Zip), GPL-2.0 (ReactOS, DOSBox), MIT (Steamless, Wine Mono) | https://github.com/atom0s/Steamless, https://reactos.org, https://www.7-zip.org |
| proton-9.0-*.txz, lsteamclient-*.tzst | Proton (Wine) builds | LGPL-2.1+ / BSD (Proton) | https://github.com/ValveSoftware/Proton |
| container_files/*_container_pattern*.tzst (common is cleaned) | Wine prefix templates, Winlator helpers, cnc-ddraw | LGPL-2.1+, MIT | https://github.com/brunodev85/winlator, https://github.com/FunkyFr3sh/cnc-ddraw |
| container_files/extras.tzst | Steamless, interface generator | MIT | https://github.com/atom0s/Steamless |
| experimental-drm-20261029.tzst | gbe_fork Steam API stand-in (works only with games you own) | LGPL-3.0 | https://github.com/Detanup01/gbe_fork |
| dxwrapper/dxvk*, d8vk* | DXVK (DirectX 8–11 to Vulkan) | Zlib | https://github.com/doitsujin/dxvk |
| dxwrapper/vkd3d* | VKD3D-Proton (DirectX 12 to Vulkan) | LGPL-2.1 | https://github.com/HansKristian-Work/vkd3d-proton |
| graphics_driver/turnip*, adrenotools-turnip*, zink*, virgl*, extra_libs* | Mesa open graphics drivers | MIT | https://gitlab.freedesktop.org/mesa/mesa, https://github.com/GameNative/mesa-turnip |
| graphics_driver/wrapper*, libvulkan_wrapper.tar.xz | Mesa-based Vulkan wrapper | MIT | https://github.com/leegao/bionic-vulkan-wrapper |
| wincomponents/openal.tzst | OpenAL Soft | LGPL-2.1 | https://github.com/kcat/openal-soft |
| wincomponents/opengl.tzst | Mesa WGL (OpenGL) | MIT | https://gitlab.freedesktop.org/mesa/mesa |
| wincomponents/ddraw.tzst | cnc-ddraw | MIT | https://github.com/FunkyFr3sh/cnc-ddraw |
| x64-guest-runtime-20261220.tzst | FEX x86-64 emulator runtime | GPL-3.0 (build), MIT (FEX) | https://github.com/GameNative/x64-guest-runtime, https://github.com/FEX-Emu/FEX |

The full licence texts are in `LICENSES/`.
