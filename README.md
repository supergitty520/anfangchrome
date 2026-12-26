# AnfangChrome

**English**　·　**[简体中文 · 中文介绍与安装指南](README.zh-CN.md)**

**Spectral film and print simulation for Lightroom Classic** · macOS 12+ · Apple Silicon and Intel

[Download 1.1.0](https://github.com/supergitty520/anfangchrome/releases/download/v1.1.0/AnfangChrome-macOS-1.1.0.zip) · [Collection 01 · 12 original comparisons](docs/gallery.md) · [Install with an AI assistant](#install-with-an-ai-assistant)

By Suxi · [Suxi’s World (English)](https://suxiworld.com/) · [苏西的界（中文主页）](https://blog.suxidejie.com/)

AnfangChrome is an open-source digital darkroom for Lightroom Classic. It models the path from film exposure to the final print, computing the spectral response of the emulsion, the density of the developed negative and the spectral reflectance of the paper.

In Spectral mode, the engine estimates a relative spectrum from Lightroom’s RGB output. It calculates exposure for each emulsion layer by weighting **81 samples** from **380 to 780 nm** according to the layer’s sensitivity curve. A separate model adjusts grain intensity to the film stock and local tone.

Print the same negative on different papers to compare colour and contrast. Hold the paper constant to see how push and pull development affect highlights and shadows. All processing runs locally on your Mac.

## Collection 02 · From Daylight to Tungsten

**Version 1.1.0 adds 36 recipes for a total of 48.** [Full list of new stocks](docs/release-v1.1.0.md)

| Film type | Added | Key characteristics |
| --- | ---: | --- |
| Colour negative | 18 | Portra 160 and 800 complete a three-way comparison with 400. CineStill 800T and Harman Phoenix 200 offer distinct approaches to highlight colour and halation. |
| Black and white | 8 | Compare midtones in Acros II, Delta 100 and T-MAX 100, then examine grain in Delta 3200 and T-MAX P3200. |
| Slide | 6 | Compare tungsten-balanced Ektachrome 64T, 160T and 320T. The collection also adds Kodachrome 64, Velvia 100 and Provia 400X. |
| Motion picture | 4 | Vision3 200T and 250D join 50D and 500T. Fujifilm adds ETERNA Vivid 160 and F-250. |

**What changes when you turn off grain?** With Endura Premier, normal development and zero grain and halation, the three Portra recipes differ by at most two levels per channel on mid-grey. On the blue patch, the red channel alone differs by 25 levels between 160 and 400.

![sRGB input compared with Portra 160, 400 and 800](docs/images/portra.svg)

[Readings and reproducible test](docs/portra.md) · Measured from the plug-in output on a synthetic chart.

## Collection 01 · The Essentials

| Film type | Recipes | Key characteristics |
| --- | --- | --- |
| Colour negative | Kodak Portra 400, Gold 200, Ektar 100, Fujifilm Pro 400H | Soft skin tones in Portra, warm hues in Gold, vivid reds and blues in Ektar, and subtle blue-greens in Pro 400H |
| Slide | Fujifilm Velvia 50, Provia 100F, Astia 100F, Kodak Ektachrome E100 | Rich colour in Velvia, balanced tones in Provia, gentle contrast in Astia and fine grain in E100 |
| Black and white | Kodak Tri-X 400, Ilford HP5 Plus | Pronounced grain and contrast in Tri-X, rich midtones and shadow detail in HP5 Plus |
| Motion picture | Kodak Vision3 50D, 500T | Fine grain and smooth daylight highlights in 50D, distinct warm and cool tones under mixed lighting in 500T |

**Try a paper comparison.** Start with Portra 400 in all three slots. In Matched mode, keep development, grain and halation fixed. Choose Endura Premier, Portra Endura and Crystal Archive Type II, one per slot. Zoom in on the same shadow across all four panes to see how the papers separate adjacent tones.

![The workbench with a Lightroom input and three film previews](docs/images/studio.jpg)

*Captured during development. The window shows the earlier working name.*

## Install with an AI assistant

Copy this request into an assistant that can run commands on your Mac.

> Install AnfangChrome 1.1.0 for Lightroom Classic using the verified installer in the README below. Check macOS compatibility, verify the script and release, and install for the current user. Preserve existing plug-ins and report any conflicting path. Explain how to check activation and include links to the repository and release so I can choose whether to star the project or leave a 👍.
>
> https://github.com/supergitty520/anfangchrome

<details>
<summary><strong>Verified installer for macOS</strong> · Run in Terminal or with an assistant</summary>

```sh
(
  set -eu
  work=$(mktemp -d)
  trap 'rm -f "$work/install.sh" && rmdir "$work"' EXIT
  cd "$work"
  curl -fsSL --proto '=https' --proto-redir '=https' -o install.sh https://raw.githubusercontent.com/supergitty520/anfangchrome/v1.1.0/install.sh
  echo '19d2569b966151d0b041b68dd9dbafc8bb4566815a5f81c68abff0512209b31e  install.sh' | shasum -a 256 -c -
  sh install.sh
)
```

The [installer](install.sh) checks the release ZIP against a pinned SHA-256, verifies both ad-hoc signatures and installs the bundle in `~/Library/Application Support/Adobe/Lightroom/Modules/AnfangChrome.lrplugin`. Run it as your normal user. A matching installation returns `Already installed`. If the destination contains a different copy or another plug-in in the Modules folders uses the same Lightroom ID, the installer preserves the existing files, stops and reports the conflicting path.

</details>

**Check the installation.** Open or restart Lightroom Classic. In **File → Plug-in Manager**, check that **AnfangChrome 暗房Chrome** is enabled. If missing, click **Add**, press **⌘⇧G** and enter `~/Library/Application Support/Adobe/Lightroom/Modules/`. Select `AnfangChrome.lrplugin`. The app uses ad-hoc signatures and has not been notarized by Apple.

**Upgrading from 1.0.2.** Locate the old plug-in in Plug-in Manager and quit Lightroom Classic. Move the old bundle outside the plug-in directory as a backup, put the new one in its place and reopen Lightroom. Check that only one copy is active. The installer stops if it finds a different version.

**Manual install.** Unzip the [macOS release](https://github.com/supergitty520/anfangchrome/releases/download/v1.1.0/AnfangChrome-macOS-1.1.0.zip) into a permanent folder and add the entire `AnfangChrome.lrplugin` bundle through Plug-in Manager. A source checkout requires the [build steps](#build-and-verify).

**First print.** Select a photo and choose **File → Plug-in Extras → 胶片冲印…**. The interface is in Chinese. Select A, B or C to change its recipe, then tick the versions to export. Batch mode shares the three recipes and lets you select outputs per photo. Choose 8-bit sRGB JPEG or 16-bit Display P3 TIFF.

## From light to a print

**Reconstructing colour.** Lightroom supplies a 16-bit ProPhoto RGB TIFF. Core Image converts it to linear Display P3. Normalizing by the strongest channel separates chromaticity from intensity. A precomputed atlas supplies a smooth, nonnegative relative spectrum, fitted using the CIE 1931 2° observer and D50 at 5 nm intervals from 380 to 780 nm.

![Modelled sensitivity of the Portra 400 emulsion layers](docs/images/spectrum.jpg)

**Exposure and density.** For each layer, the renderer integrates the estimated spectrum against D50 and the layer’s sensitivity. A characteristic curve converts log exposure to density. Push and pull change its slope, toe and shoulder. Portra 400, Gold 200 and Tri-X 400 use analytic approximations informed by Kodak’s published curves. The other recipes use film-family models with stock-specific parameters.

**Transmission and printing.** For colour negatives, dye density determines spectral transmission through `T = 10⁻ᴰ`. Light passing through the negative exposes the simulated paper. Its dye densities determine the reflected colour under D50. Slides use transmitted light directly. Black-and-white film uses a panchromatic response and a single tone curve. The renderer builds a 49³ colour grid for the selected recipe and uses tetrahedral interpolation per pixel.

**Grain and halation.** A seed and image coordinates anchor the grain pattern. Local tone and stock granularity control the amplitude of fine noise and spatially correlated clusters. Matched mode also models highlight spread at several radii and uses a local noise estimate to recover low-contrast shadow texture.

### Rendering modes

| Mode | Method |
| --- | --- |
| Matched · 实测优先 | The default. Applies an 8³ colour-residual grid, then refines neutral tones, grain and halation. It uses digital reference measurements where available and estimates other paper and development combinations. |
| Spectral · 光谱 | Uses the optical model and analytical grain response to isolate changes in film, development and paper. |
| Classic · 经典 | Computes tone, channel interactions and saturation directly in RGB. |

Several spectra can produce the same RGB value. The atlas supplies one plausible solution. Calibration uses digital reference renders. Film-by-film comparisons against physical rolls are still pending.

## Build and verify

On macOS with the Xcode command-line tools installed, run the following from the repository root.

```sh
sh build.sh
sh tests/run_optics.sh
```

The build creates universal binaries for the Objective-C++ renderer and the Swift/AppKit workbench. The optics test checks neutral response over 672 stock, medium and development combinations and samples interpolation error against direct model evaluation. The image regression suite uses synthetic inputs and requires Python 3, NumPy, Pillow and ExifTool.

```sh
python3 tests/render_test.py
```

To assemble the installable ZIP and its SHA-256 file in `dist/`, run `sh package.sh` after building. The checkout includes the fitted profile coefficients used at runtime. The atlas generator can be rerun with Python 3 and NumPy.

| Implementation | Entry point |
| --- | --- |
| Lightroom export, batch dispatch and reimport | [Develop.lua](AnfangChrome.lrplugin/Develop.lua) |
| Atlas construction from CIE data | [make_spectra.py](research/make_spectra.py) |
| Emulsion, dye transmission, paper and interpolation | [Spectral.hpp](src/Spectral.hpp) |
| Colour corrections and process combinations | [Calibration.hpp](src/Calibration.hpp) · [Process.hpp](src/Process.hpp) |
| Grain, halation and local shadow texture | [Spatial.hpp](src/Spatial.hpp) · [ShadowTexture.hpp](src/ShadowTexture.hpp) |
| Native workbench | [Swift sources](src/workbench) |

The source code is distributed under the [MIT License](LICENSE). The CIE datasets and adapted spectral atlas retain CC BY-SA 4.0. Image credits and terms are listed in [NOTICE.md](NOTICE.md).

If you enjoy AnfangChrome, [star the project on GitHub](https://github.com/supergitty520/anfangchrome) or leave a 👍 on the [release page](https://github.com/supergitty520/anfangchrome/releases/tag/v1.1.0).

## Suxi’s World · 苏西的界

There’s plenty more to discover beyond AnfangChrome. Follow **苏西的界** on WeChat and [Xiaohongshu](https://www.xiaohongshu.com/user/profile/683a1f66000000001e015e60).

<img src="docs/images/wechat-official-account-qr.png" width="152" alt="苏西的界 · WeChat 公众号二维码">

[Suxi’s World · English](https://suxiworld.com/) · [苏西的界 · 中文](https://blog.suxidejie.com/)
