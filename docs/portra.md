# Portra 160 / 400 / 800

**关闭颗粒与光晕，三款 Portra 会把同一块蓝色印成什么样？**

![输入及三款 Portra 对中灰、蓝色和红色的输出，数字为 sRGB 通道值](images/portra.svg)

对中灰而言，三款输出在每个通道上的最大差值只有 2。换成蓝色色块，160 和 400 的绿、蓝通道都只差 1，红通道却从 9 变成了 34。800 的红通道落在两者之间，绿通道则从 143 降到 122。三款配方的差异随输入颜色而变。

For the grey patch, the spread is at most two levels per channel. In the blue patch, Portra 160 and 400 differ by just one level in green and blue, but by 25 in red. Portra 800 falls between the two in red and returns the lowest green value. The differences depend on the input colour.

| 色块 · Patch | 原图 · Input | Portra 160 | Portra 400 | Portra 800 |
| --- | --- | --- | --- | --- |
| 中灰 · Grey | 128, 128, 128 | 132, 135, 140 | 134, 135, 139 | 133, 134, 138 |
| 蓝 · Blue | 80, 128, 185 | 9, 142, 201 | 34, 143, 200 | 19, 122, 189 |
| 红 · Red | 180, 90, 75 | 202, 76, 51 | 192, 74, 46 | 210, 82, 53 |

## 复现 · Reproduce

使用内嵌 sRGB 配置的合成 TIFF 色卡，固定「实测优先」、Endura Premier、显影 0 档、颗粒 0、光晕 0、种子 42071。读取 8 位 sRGB JPEG 各色块中心的像素。图中颜色按读数绘制。数据只衡量 AnfangChrome 1.1.0 在这组输入上的输出，不能据此推断实体胶卷的色彩精度。

The test uses a synthetic TIFF with an embedded sRGB profile. All slots use Matched, Endura Premier, normal development, zero grain and halation, and seed 42071. Each swatch represents the centre pixel of a patch in the 8-bit sRGB JPEG output. These are measurements of AnfangChrome 1.1.0 on this input. Physical film accuracy remains unmeasured.

在 macOS 上构建插件后，用安装了 Pillow 的 Python 3 运行以下命令。After building the plug-in on macOS, run the following with Python 3 and Pillow.

```sh
python3 tests/portra_chart.py
```

[第二辑完整清单 · Collection 02](release-v1.1.0.md)
