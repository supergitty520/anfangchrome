# AnfangChrome

**Spectral Film Lab for Lightroom Classic** · macOS 12+ · Apple Silicon & Intel

By Suxi · [Suxi’s World (English)](https://suxiworld.com/) · [苏西的界（中文）](https://blog.suxidejie.com/)

[中文](README.zh-CN.md) · [Download 1.0.0](https://github.com/supergitty520/anfangchrome/releases/download/v1.0.0/AnfangChrome-macOS-1.0.0.zip) · [Compare 12 recipes](docs/gallery.md) · [Meet the author](#author)

Compare three film recipes against your current Lightroom edit. Choose from **91 recipes**, change the development or paper, then inspect grain and halation at the same magnification. AnfangChrome processes the image locally and returns each selected print to your catalogue as a separate JPEG or 16-bit TIFF.

## Install with an AI assistant

Copy this request into an assistant that can run commands on your Mac.

> Install AnfangChrome 1.0.0 for Lightroom Classic. Check macOS compatibility and run the verified installer in the repository README. Preserve existing plug-ins and report any conflict. Tell me the installed path and how to check it in Lightroom Classic. Once installed, show me the repository and release links so I can choose whether to star the project or leave a 👍.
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
  curl -fsSL --proto '=https' --proto-redir '=https' -o install.sh https://raw.githubusercontent.com/supergitty520/anfangchrome/a6a946fa4abc1cfd38d5af2a00b30689715c11a2/install.sh
  echo '285084d864fed085eb6db08d3b04c7ffdabe3a1125c1a5f29eed7103a3fab7a5  install.sh' | shasum -a 256 -c -
  sh install.sh
)
```

The [installer](install.sh) checks the release ZIP against a pinned SHA-256, verifies both ad-hoc signatures and installs the bundle in `~/Library/Application Support/Adobe/Lightroom/Modules/AnfangChrome.lrplugin`. Run it as your normal user. A matching installation returns `Already installed`. If the destination contains a different copy or another plug-in in the Modules folders uses the same Lightroom ID, the installer preserves the existing files, stops and reports the conflicting path.

</details>

**Check the installation.** Open or restart Lightroom Classic. In **File → Plug-in Manager**, check that **AnfangChrome 暗房Chrome** is enabled. If missing, click **Add**, press **⌘⇧G** and enter `~/Library/Application Support/Adobe/Lightroom/Modules/`. Select `AnfangChrome.lrplugin`. The app uses ad-hoc signatures and has not been notarized by Apple.

**Manual install.** Unzip the [macOS release](https://github.com/supergitty520/anfangchrome/releases/download/v1.0.0/AnfangChrome-macOS-1.0.0.zip) into a permanent folder and add the entire `AnfangChrome.lrplugin` bundle through Plug-in Manager. A source checkout requires the [build steps](#build-and-verify).

**First print.** Select a photo and choose **File → Plug-in Extras → 胶片冲印…**. The interface is in Chinese. Select A, B or C to change its recipe, then tick the versions to export. Batch mode shares the three recipes and lets you select outputs per photo. Choose 8-bit sRGB JPEG or 16-bit Display P3 TIFF.

![AnfangChrome Studio showing the Lightroom rendition, Portra 400, Velvia 50 and Tri-X 400](docs/images/studio.jpg)

*Workbench captured during development, before the public release name was applied.*

## From RGB to a print

1. **Input and spectral reconstruction.** Lightroom supplies a 16-bit ProPhoto RGB TIFF. Core Image converts it to linear Display P3. Under a D50 illuminant, a given RGB triplet admits many spectra. AnfangChrome selects a smooth, nonnegative relative spectrum using a precomputed atlas. The atlas samples 380–780 nm at 5 nm intervals and was fitted using the CIE 1931 2° standard observer. Normalizing by the strongest channel separates chromaticity from intensity.
2. **Exposure and density.** The model integrates the estimated spectrum against each emulsion layer’s relative sensitivity under D50. A characteristic curve maps log exposure to density, with distinct toe and shoulder regions. Push/pull changes contrast and the shape of both transitions. Portra 400, Gold 200 and Tri-X 400 use analytic curves informed by published Kodak plots. The remaining recipes use family models and stock parameters. The 91 entries include four digital recipes.
3. **Negative, slide and print.** For a colour negative, the model converts dye density to wavelength-dependent transmittance using `T = 10⁻ᴰ`. Transmitted light exposes the model paper, whose dye densities determine the reflected colour under D50. Slides follow a transmission path. Black-and-white recipes use a panchromatic exposure and scalar tone response. AnfangChrome precomputes the colour transform on a **49³ grid** and uses tetrahedral interpolation during rendering. Spectral integration runs when building the transform.
4. **Grain, halation and shadows.** Grain is seeded in full-image coordinates. The spectral renderer mixes fine noise with spatially correlated clusters and varies amplitude with tone and stock granularity. The calibrated renderer adds stock-specific spatial statistics and models highlight spread at multiple radii. Its shadow pass uses the difference between two local averages and a neighbourhood noise estimate to separate low-contrast structure in dark areas.

![Portra 400 model sensitivity curves over the visible spectrum](docs/images/spectrum.jpg)

### Rendering modes

| Mode | How it produces the image |
| --- | --- |
| Matched · 实测优先 | Default for a new session. Applies an 8³ fitted colour-residual grid to the spectral model, then refines the neutral scale, grain and halation. Direct process measurements are used where available. Other paper and stop combinations use estimated adjustments. |
| Spectral · 光谱 | Uses the optical model and analytical grain response. Useful for examining the effect of layer sensitivity, development or paper in isolation from the fitted corrections. |
| Classic · 经典 | Computes tone, channel interactions and saturation directly in RGB. Preserves the original AnfangChrome rendering path. |

Calibration targets are digital reference renders. Accuracy against physical rolls across all 91 recipes has yet to be measured. The atlas reconstructs one plausible spectrum per colour. A three-channel source cannot identify the original scene spectrum uniquely.

## Build and verify

On macOS with the Xcode command-line tools installed, run the following from the repository root.

```sh
sh build.sh
sh tests/run_optics.sh
```

The build creates universal binaries for the Objective-C++ renderer and the Swift/AppKit workbench. The optics test checks neutral response over 1,274 stock, medium and development combinations and samples interpolation error against direct model evaluation. The image regression suite uses synthetic inputs and requires Python 3, NumPy, Pillow and ExifTool.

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

## Author

Read Suxi’s writing in English at [Suxi’s World](https://suxiworld.com/) or in Chinese at [苏西的界](https://blog.suxidejie.com/).

For development notes, scan the code in WeChat or search for **苏西的界**. Explore side-by-side film comparisons on [Xiaohongshu](https://www.xiaohongshu.com/user/profile/683a1f66000000001e015e60).

<img src="docs/images/wechat-official-account-qr.png" width="152" alt="苏西的界 · WeChat 公众号二维码">

Found a recipe you’ll use again? [Star AnfangChrome on GitHub](https://github.com/supergitty520/anfangchrome) to save the project, or leave a 👍 on the [1.0.0 release](https://github.com/supergitty520/anfangchrome/releases/tag/v1.0.0).
