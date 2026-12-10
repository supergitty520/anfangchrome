# AnfangChrome 暗房Chrome

[English](README.md) · [原图与冲印对照](docs/gallery.md) · [许可与图像署名](NOTICE.md)

AnfangChrome 是运行在 **macOS 版 Adobe Lightroom Classic** 中的本地胶片冲印工具。它以 Lightroom 当前调整后的照片为输入，提供 91 个起始配方。成像过程分为乳剂感光、显影、印相或投影，以及颗粒和光晕。可以固定曝光比较三款胶卷，也可以锁定底片与显影档位，只观察换纸对暗部层次的影响。

![AnfangChrome 选片台：左上为 Lightroom 原图，其余三格为 Portra 400、Velvia 50 和 Tri-X 400](docs/images/studio.jpg)

*选片台实拍于开发阶段，截图保留当时的界面名称。*

## 从 RGB 到相纸

1. **输入与光谱重建。** Lightroom 将当前修改渲染为 16 位 ProPhoto RGB TIFF，Core Image 再将其转换到线性 Display P3。即使指定 D50 光源，一组 RGB 仍然可以对应多条光谱。AnfangChrome 用 CIE 1931 2° 标准观察者数据预先拟合一张光谱表，从 380 到 780 nm 每隔 5 nm 取样，共 81 点。查表前先用最大通道值归一化，将色度和亮度分开，由此得到与输入颜色相容的平滑、非负相对光谱。
2. **感色与显影。** 将估计光谱、D50 光源和各感色层的灵敏度逐波段相乘、求和，得到分层曝光量。特性曲线再把对数曝光量映射为密度。趾部决定低曝光区的层次，肩部决定高曝光区的压缩；迫冲与减冲会改变斜率及两端过渡。Portra 400、Gold 200 和 Tri-X 400 参考柯达公开技术曲线，用解析函数近似。其余配方从胶片类别和各卷参数推算。91 个条目中含 4 个数字配方。
3. **底片、反转片与印相。** 对彩色负片，模型按 `T = 10⁻ᴰ` 将染料密度转换为各波长的透射率。穿过底片的光使模拟相纸曝光，再由纸上染料的密度计算 D50 下的反射色。反转片走透射观看路径，黑白片按全色感光权重与单通道影调曲线成像。选定配方后，引擎先把颜色变换算入 **49³ 网格**；渲染每个像素时用四面体插值取值。
4. **颗粒、光晕与暗部。** 颗粒以原图坐标和种子定位。光谱模式将细噪声与空间相关的颗粒团混合，再按明暗和胶卷颗粒度调整振幅。实测优先模式还使用各卷的空间统计参数，通过多个尺度计算亮部向周边的扩散。暗部处理中，两种尺度的局部均值之差用来提取纹理，再依据邻域噪声水平调节增强量。

![Portra 400 配方在可见光区间的模型感色响应曲线](docs/images/spectrum.jpg)

### 三种渲染模式

| 模式 | 实现方式 |
| --- | --- |
| 实测优先 · Matched | 新会话的默认模式。在光谱模型之上叠加 8³ 色彩残差网格，校正中性灰阶，再处理颗粒与光晕。有直接测量的纸张和档位组合优先用测量值，其余组合采用估算。 |
| 光谱 · Spectral | 使用光学模型和解析颗粒模型，适合单独比较感色层、显影或纸张参数带来的变化。 |
| 经典 · Classic | 直接在 RGB 域计算影调、通道间作用与饱和度，保留 AnfangChrome 初版的成像方式。 |

实测校准的参照物是数字参考输出。91 个配方与实体胶卷之间的误差尚未经过逐卷实拍测定。三通道输入也无法唯一确定拍摄现场的真实光谱。

## 安装与使用

1. 解压 [v2.5.2 发行附件](https://github.com/supergitty520/anfangchrome/releases/tag/v2.5.2) **AnfangChrome-macOS-2.5.2.zip**，将整个 `AnfangChrome.lrplugin` 文件夹移到常用位置。如果下载的是源码，请先按下节说明构建。
2. 在 Lightroom Classic 打开 **文件 → 增效工具管理器 → 添加**，选中该文件夹。内置选片台与渲染器面向 macOS 12 及以上版本，支持 Apple Silicon 和 Intel。二进制使用本地临时签名，尚未经过 Apple 公证。
3. 选中一张或多张照片，打开 **文件 → 增效工具额外信息 → 胶片冲印…**。四宫格显示 Lightroom 当前版本和 A、B、C 三组配方。可同步放大查看细节，再勾选要输出的版本。批量冲印共用三组配方，每张照片可独立指定输出哪几组。
4. 输出 **8 位 sRGB JPEG** 或 **16 位 Display P3 TIFF**。成片作为独立文件加入 Lightroom 目录。冲印在本地完成。

## 构建与验证

在安装了 Xcode 命令行工具的 Mac 上，进入仓库根目录运行：

```sh
sh build.sh
sh tests/run_optics.sh
```

构建会生成 Objective-C++ 渲染器与 Swift/AppKit 选片台的双架构二进制。光学测试覆盖 1,274 组胶卷、介质和显影档位的中性灰阶响应，并抽样比较查表插值与直接计算的误差。图像回归测试使用合成输入，需要 Python 3、NumPy、Pillow 和 ExifTool。

```sh
python3 tests/render_test.py
```

构建后运行 `sh package.sh`，即可在 `dist/` 生成安装包及 SHA-256 校验文件。仓库附有渲染所需的拟合系数。光谱表可用 Python 3 和 NumPy 重新生成。

| 实现 | 源码入口 |
| --- | --- |
| Lightroom 导出、批量分发与回库 | [Develop.lua](AnfangChrome.lrplugin/Develop.lua) |
| 从 CIE 数据构建光谱表 | [make_spectra.py](research/make_spectra.py) |
| 乳剂、染料透射、相纸和网格插值 | [Spectral.hpp](src/Spectral.hpp) |
| 颜色校准与工艺组合 | [Calibration.hpp](src/Calibration.hpp) · [Process.hpp](src/Process.hpp) |
| 颗粒、光晕与暗部局部纹理 | [Spatial.hpp](src/Spatial.hpp) · [ShadowTexture.hpp](src/ShadowTexture.hpp) |
| macOS 原生选片台 | [Swift 源码](src/workbench) |

项目源代码采用 [MIT 许可证](LICENSE)。CIE 原始数据与据此生成的光谱表沿用 CC BY-SA 4.0。图像来源与适用条款见[许可与署名](NOTICE.md)。
