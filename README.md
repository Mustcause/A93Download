# A93Download

Runtime parts for a personal Android app, built here from the original projects' source code.
Nothing in this repository is copied from another app's download server.

| Part | Source | Licence | How it is built |
|---|---|---|---|
| Turnip (Vulkan driver for Adreno GPUs) | [Mesa](https://gitlab.freedesktop.org/mesa/mesa), release tag set in `turnip/build.sh`, no patches | MIT | `.github/workflows/turnip.yml` runs `turnip/build.sh` |
| FEX (runs Windows x86 programs on ARM inside Wine) | [FEX](https://github.com/FEX-Emu/FEX), release tag set in `fex/build.sh`, no patches | MIT, plus the licences of the libraries in its `External` folder | `.github/workflows/fex.yml` runs `fex/build.sh` |

Each build log shows the exact source commit and the sha256 of the finished file.
Licence texts are in `LICENSES/`.
