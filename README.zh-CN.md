# AnfangChrome 暗房Chrome

**简体中文**　·　[English](README.md)

**Lightroom Classic 光谱胶片冲印插件**　·　macOS 12 及以上　·　Apple Silicon 与 Intel

[下载 1.1.0](https://github.com/supergitty520/anfangchrome/releases/download/v1.1.0/AnfangChrome-macOS-1.1.0.zip)　·　[第一辑 12 款原图对照](docs/gallery.md)　·　[让 AI 帮你安装](#让-ai-帮你安装)

作者苏西　·　[苏西的界（中文主页）](https://blog.suxidejie.com/)　·　[Suxi’s World（英文主页）](https://suxiworld.com/)

AnfangChrome 是一款为 Lightroom Classic 开发的开源数字暗房。它模拟胶片从曝光到印相的成像过程，分别计算乳剂的光谱响应、显影后的底片密度，以及相纸在不同波长下的反射率。

在光谱模式下，引擎从 Lightroom 输出的 RGB 图像估算相对光谱，再根据各感色层的灵敏度曲线，在 **380–780 nm** 范围内对 **81 个波长采样点**加权求和，得到各层的曝光量。独立的颗粒模型根据胶卷特性和局部影调调节颗粒强度。

在同一张底片上更换相纸，可以比较印片的色彩和反差。固定相纸，调整迫冲或减冲档位，则可以观察高光与暗部的层次变化。所有计算都在 Mac 上完成。

## 第二辑 · 从日光到钨丝灯

**1.1.0 新增 36 款，现有 48 款胶片配方。** [查看第二辑完整清单](docs/release-v1.1.0.md)

| 类型 | 新增 | 重点特色 |
| --- | ---: | --- |
| 彩色负片 | 18 | Portra 160 和 800 补齐三档对照。CineStill 800T 与 Harman Phoenix 200 提供两种截然不同的高光色彩与光晕。 |
| 黑白负片 | 8 | 对照 Acros II、Delta 100 与 T-MAX 100 的中灰，再看 Delta 3200 与 T-MAX P3200 的颗粒。 |
| 反转片 | 6 | Ektachrome 64T、160T、320T 可并排比较钨丝灯平衡下的影调，另有 Kodachrome 64、Velvia 100 和 Provia 400X。 |
| 电影负片 | 4 | Vision3 200T、250D 加入首批的 50D 和 500T。富士新增 ETERNA Vivid 160 与 F-250。 |

**关掉颗粒，三款 Portra 还差多少？** 固定 Endura Premier 和显影档位，颗粒、光晕归零。对同一块中灰，三款输出的各通道差值最多为 2。换成蓝色色块，160 和 400 的红通道就相差 25。

![同一组 sRGB 输入与 Portra 160、400、800 的三组数字试印](docs/images/portra.svg)

[查看色卡读数与复现方法](docs/portra.md) · 数据来自插件对合成色卡的输出。

## 第一辑 · 经典胶片

| 类型 | 胶卷配方 | 重点特色 |
| --- | --- | --- |
| 彩色负片 | Kodak Portra 400、Gold 200、Ektar 100、Fujifilm Pro 400H | Portra 的柔和肤色、Gold 的暖调、Ektar 的鲜明红蓝与 Pro 400H 的青绿层次 |
| 反转片 | Fujifilm Velvia 50、Provia 100F、Astia 100F、Kodak Ektachrome E100 | Velvia 的浓郁色彩、Provia 的均衡色调、Astia 的柔和反差与 E100 的细腻颗粒 |
| 黑白负片 | Kodak Tri-X 400、Ilford HP5 Plus | Tri-X 的鲜明颗粒与强烈反差，HP5 Plus 的丰富中间调与暗部层次 |
| 电影负片 | Kodak Vision3 50D、500T | 50D 的细颗粒与日光高光过渡，500T 在混合光下的冷暖分离 |

**第一次试印**　选一张照片，把 A、B、C 都设为 Portra 400，固定显影档位、颗粒和光晕，在「实测优先」模式下分别选择 Endura Premier、Portra Endura 和 Crystal Archive Type II。同步放大四格，观察同一片阴影落在三张相纸上的差别。

![AnfangChrome 四格选片台，左上为 Lightroom 输入，其余三格为不同胶片配方](docs/images/studio.jpg)

*开发期间的选片台实拍，界面保留了当时的名称。*

## 让 AI 帮你安装

把这段话交给能在 Mac 上执行命令的 AI 助手。

> 请根据下方仓库中文 README 的「安装命令」安装 AnfangChrome 1.1.0。先检查 macOS 兼容性，校验脚本和发行包，安装到当前用户的 Lightroom Classic 插件目录。遇到冲突请保留原文件并告诉我路径。完成后告诉我如何确认启用，并附上仓库和发行页链接，方便我选择是否点 Star 或 👍。
>
> https://github.com/supergitty520/anfangchrome/blob/main/README.zh-CN.md

<details>
<summary><strong>安装命令</strong> · 可由 AI 助手执行，也可以直接复制到 Mac 终端</summary>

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

[安装脚本](install.sh)会校验发行包的 SHA-256 和两个内置程序的本地签名，再将插件放到 `~/Library/Application Support/Adobe/Lightroom/Modules/AnfangChrome.lrplugin`。用当前用户运行即可。已安装的副本与发行包一致时会显示 `Already installed`。如果目标位置有不同的副本，或插件目录中有其他副本使用同一 Lightroom 标识，脚本会保留原文件，停止安装并显示冲突路径。

</details>

**确认安装。** 打开或重启 Lightroom Classic，在 **文件 → 增效工具管理器** 中确认 **AnfangChrome 暗房Chrome** 已启用。如果列表中找不到它，点「添加」，按 **⌘⇧G**，输入 `~/Library/Application Support/Adobe/Lightroom/Modules/`，选中 `AnfangChrome.lrplugin`。程序使用本地临时签名，尚未经过 Apple 公证。

**从 1.0.2 升级。** 在增效工具管理器中确认旧插件的位置。退出 Lightroom Classic，把旧插件移到插件目录外备份，再将新插件放到原位置。重启后确认只启用一份。安装脚本遇到旧版会停止，不会自动覆盖。

**手动安装。** 将 [macOS 安装包](https://github.com/supergitty520/anfangchrome/releases/download/v1.1.0/AnfangChrome-macOS-1.1.0.zip) 解压到长期存放的位置，用增效工具管理器添加整个 `AnfangChrome.lrplugin` 文件夹。下载源码的用户请先[构建插件](#构建与验证)。

**第一次冲印。** 选中照片，打开 **文件 → 增效工具额外信息 → 胶片冲印…**。点 A、B、C 切换正在编辑的配方，在底部勾选要输出的版本。批量冲印时三组配方共用，每张原片可独立勾选。输出可选 8 位 sRGB JPEG 或 16 位 Display P3 TIFF。

## 从光谱到相纸

**颜色如何进入胶片模型**　Lightroom 输出 16 位 ProPhoto RGB TIFF，Core Image 将它转换为线性 Display P3。引擎按最大通道值归一化，把亮度与色度分开，再从预计算表中取出一条平滑、非负的相对光谱。光谱表依据 CIE 1931 2° 标准观察者和 D50 光源拟合，覆盖 380–780 nm，间隔 5 nm。

![Portra 400 模型在可见光范围内的感色曲线](docs/images/spectrum.jpg)

**从曝光到密度**　每层乳剂都有一条感色曲线。引擎将估计光谱、光源和曲线逐波长相乘并求和，再把对数曝光量映射为密度。迫冲和减冲会改变曲线的斜率、趾部与肩部。Portra 400、Gold 200 和 Tri-X 400 参考柯达公开曲线做解析近似，其他配方采用各自的胶片类别模型与参数。

**透射与印相**　彩色负片以 `T = 10⁻ᴰ` 将染料密度换算为透射率。透过底片的光使相纸曝光，纸上染料的密度决定 D50 下的反射色。反转片按透射光观看，黑白片则按全色感光权重与单通道影调曲线计算。引擎为选定配方预计算 49³ 色彩网格，逐像素渲染时使用四面体插值。

**颗粒和光晕**　颗粒以原图坐标和种子定位，细噪声与成团颗粒的振幅随局部影调和胶卷颗粒度变化。实测优先模式还会计算高光向周边的多尺度扩散，并结合邻域噪声估计提取暗部纹理。

### 三种渲染模式

| 模式 | 计算方式 |
| --- | --- |
| 实测优先 · Matched | 默认模式。在光谱模型上应用 8³ 色彩残差网格，校正中性灰、颗粒与光晕。优先采用对应介质和显影档位的数字参考数据，其余组合由模型估算。 |
| 光谱 · Spectral | 使用光学模型和解析颗粒模型，适合单独比较感色、显影与相纸。 |
| 经典 · Classic | 直接在 RGB 空间计算影调、通道间作用和饱和度。 |

同一个 RGB 值可以对应多条光谱。这里重建的是一种可能的分布。配方以数字参考输出校准，与实体胶卷的误差仍待逐卷实拍测定。

## 构建与验证

在安装了 Xcode 命令行工具的 Mac 上，进入仓库根目录运行：

```sh
sh build.sh
sh tests/run_optics.sh
```

构建会生成 Objective-C++ 渲染器与 Swift/AppKit 选片台的双架构二进制。光学测试覆盖 672 组胶卷、介质和显影档位的中性灰阶响应，并抽样比较查表插值与直接计算的误差。图像回归测试使用合成输入，需要 Python 3、NumPy、Pillow 和 ExifTool。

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

如果喜欢 AnfangChrome，欢迎给[这个项目点一颗 Star](https://github.com/supergitty520/anfangchrome)，或在[发行页](https://github.com/supergitty520/anfangchrome/releases/tag/v1.1.0)点个 👍。

## 苏西的界 · Suxi’s World

AnfangChrome 之外，还有很多很酷的东西。欢迎在微信公众号和[小红书](https://www.xiaohongshu.com/user/profile/683a1f66000000001e015e60)关注 **「苏西的界」**。

<img src="docs/images/wechat-official-account-qr.png" width="152" alt="苏西的界 · WeChat 公众号二维码">

[苏西的界 · 中文主页](https://blog.suxidejie.com/)　·　[Suxi’s World · 英文主页](https://suxiworld.com/)
