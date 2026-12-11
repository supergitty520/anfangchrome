# AnfangChrome 暗房Chrome

**Lightroom Classic 的光谱胶片暗房** · macOS 12 及以上 · Apple Silicon 与 Intel

作者苏西 · [苏西的界（中文主页）](https://blog.suxidejie.com/) · [Suxi’s World（英文主页）](https://suxiworld.com/)

[English](README.md) · [下载 1.0.0](https://github.com/supergitty520/anfangchrome/releases/download/v1.0.0/AnfangChrome-macOS-1.0.0.zip) · [看 12 款配方的原图对照](docs/gallery.md) · [作者与开发手记](#作者与开发手记)

把 Lightroom 里调好的照片放上选片台，从 **91 个配方**中挑三款，与原图并排看。可以固定底片换相纸，也可以只改显影档位，再同步放大检查暗部、颗粒和光晕。冲印在 Mac 本地完成，选中的版本会作为独立的 JPEG 或 16 位 TIFF 加入 Lightroom 目录。

## 让 AI 帮你安装

把下面这段话发给能在 Mac 上执行命令的 AI 助手。

> 请帮我安装 Lightroom Classic 插件 AnfangChrome 1.0.0。请先检查 macOS 版本，再按仓库中文 README 的「安装命令」下载并校验脚本，安装到当前用户的插件目录。遇到已有插件冲突时保留原文件，告诉我路径。完成后说明安装位置和在 Lightroom Classic 里确认启用的方法，并附上仓库与发行页链接，方便我选择是否点 Star 或 👍。
>
> https://github.com/supergitty520/anfangchrome

<details>
<summary><strong>安装命令</strong> · 可由 AI 助手执行，也可以直接复制到 Mac 终端</summary>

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

[安装脚本](install.sh)会校验发行包的 SHA-256 和两个内置程序的本地签名，再将插件放到 `~/Library/Application Support/Adobe/Lightroom/Modules/AnfangChrome.lrplugin`。用当前用户运行即可。已安装的副本与发行包一致时会显示 `Already installed`。如果目标位置有不同的副本，或插件目录中有其他副本使用同一 Lightroom 标识，脚本会保留原文件，停止安装并显示冲突路径。

</details>

**确认安装。** 打开或重启 Lightroom Classic，在 **文件 → 增效工具管理器** 中确认 **AnfangChrome 暗房Chrome** 已启用。如果列表中找不到它，点「添加」，按 **⌘⇧G**，输入 `~/Library/Application Support/Adobe/Lightroom/Modules/`，选中 `AnfangChrome.lrplugin`。程序使用本地临时签名，尚未经过 Apple 公证。

**手动安装。** 将 [macOS 安装包](https://github.com/supergitty520/anfangchrome/releases/download/v1.0.0/AnfangChrome-macOS-1.0.0.zip) 解压到长期存放的位置，用增效工具管理器添加整个 `AnfangChrome.lrplugin` 文件夹。下载源码的用户请先[构建插件](#构建与验证)。

**第一次冲印。** 选中照片，打开 **文件 → 增效工具额外信息 → 胶片冲印…**。点 A、B、C 切换正在编辑的配方，在底部勾选要输出的版本。批量冲印时三组配方共用，每张原片可独立勾选。输出可选 8 位 sRGB JPEG 或 16 位 Display P3 TIFF。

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

## 作者与开发手记

苏西的文章可以在中文主页[「苏西的界」](https://blog.suxidejie.com/)和英文主页 [Suxi’s World](https://suxiworld.com/) 阅读。

微信公众号**「苏西的界」**分享胶片模拟原理和开发手记，扫码或搜索即可关注。[小红书「苏西的界」](https://www.xiaohongshu.com/user/profile/683a1f66000000001e015e60)有不同胶卷的原图对照，欢迎留言说说你最后选了哪一卷。

<img src="docs/images/wechat-official-account-qr.png" width="152" alt="苏西的界 · WeChat 公众号二维码">

如果找到了愿意反复用的配方，欢迎在[仓库首页](https://github.com/supergitty520/anfangchrome)点 **Star** 收藏，或到 [1.0.0 发行页](https://github.com/supergitty520/anfangchrome/releases/tag/v1.0.0)点个 👍。
