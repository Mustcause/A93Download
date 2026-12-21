# A93Download

Runtime parts for a personal Android app, built here from the original projects' source code.
Nothing in this repository is copied from another app's download server.

| Part | Source | Licence | How it is built |
|---|---|---|---|
| Turnip (Vulkan driver for Adreno GPUs) | [Mesa](https://gitlab.freedesktop.org/mesa/mesa), release tag set in `turnip/build.sh`, no patches | MIT | `.github/workflows/turnip.yml` runs `turnip/build.sh` |

Each build log shows the exact Mesa commit and the sha256 of the finished file.
Licence texts are in `LICENSES/`.
