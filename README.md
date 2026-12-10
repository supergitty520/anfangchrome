# AnfangChrome

**Spectral Film Lab for Lightroom Classic**

[中文](README.zh-CN.md) · [Image comparisons](docs/gallery.md) · [License and image credits](NOTICE.md)

AnfangChrome is a local film and print renderer for **Adobe Lightroom Classic on macOS**. It takes a photograph with its current Lightroom adjustments and renders it through one of 91 recipes. The model separates emulsion response, development, print or projection, and spatial texture. A photographer can compare the same exposure on three stocks, or keep the stock fixed and change the paper.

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

## Install and use

1. Unzip **AnfangChrome-macOS-2.5.2.zip** from the [v2.5.2 release assets](https://github.com/supergitty520/anfangchrome/releases/tag/v2.5.2). Move the entire `AnfangChrome.lrplugin` folder to a permanent location. For a source checkout, run the build below first.
2. In Lightroom Classic, open **File → Plug-in Manager → Add** and select that folder. The included renderer and workbench target macOS 12 or later on Apple Silicon and Intel. The native binaries use ad-hoc signatures and have not been notarized by Apple.
3. Select one or more photographs and choose **File → Plug-in Extras → 胶片冲印…**. The workbench UI is in Chinese. Compare the Lightroom rendition with stations A, B and C, then select the stations to export. The batch uses the same recipes and allows per-photo output selections.
4. Export an **8-bit sRGB JPEG** or a **16-bit Display P3 TIFF**. AnfangChrome imports the result into the catalogue as a separate file. Processing runs locally.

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
