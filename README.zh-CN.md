<p align="center">
  <img width="128" height="128" alt="RawComp 应用图标" src="https://github.com/user-attachments/assets/f243fc9f-c521-4b75-a801-7424d81ad1ad" />
</p>

<h1 align="center">RawComp</h1>

<p align="center">
  <strong>看清照片之间到底差在哪里。</strong><br />
  一款 Mac 应用，可并排比较 2 到 6 张图片，细到每个像素。
</p>

<p align="center">
  <a href="https://github.com/franklioxygen/raw-comp/releases/latest"><strong>下载 macOS 版</strong></a>
  &nbsp;·&nbsp;
  <a href="README.md">English</a>
</p>

<p align="center">
  <img width="900" alt="同一张照片的两种 JPEG 质量，以 200% 并排显示" src="docs/images/side-by-side.zh.webp" />
</p>

哪张导出图更锐利？压缩损失了多少细节？两个修图版本，哪个暗部更好？把它们一起打开再放大：所有图片同步移动，你看到的始终是同一个位置。

RawComp 适合摄影师、修图师，以及任何需要在几张相似图片中做选择的人。它只做比较，不会改动你的文件。

## 比较方式

在图片上方的比较栏中，点一下即可切换。

### 擦除

拖动分隔线，在两个版本之间来回查看。

<img width="900" alt="擦除视图，分隔线两侧分别是原图和压缩图" src="docs/images/wipe.zh.webp" />

### 差异

相同的部分变黑，留下来的就是有变化的地方。调高**增益**可以看得更清楚。

<img width="900" alt="差异视图，显示压缩改变了照片的哪些部分" src="docs/images/difference.zh.webp" />

### 边缘

只显示轮廓和纹理，方便判断锐度。下图右侧的压缩版，水面上的方块一眼就能看出来。

<img width="900" alt="两张照片的边缘视图，右侧水面可见压缩方块" src="docs/images/edges.zh.webp" />

### 更多方式

| 视图 | 适合用来 |
| --- | --- |
| **并排** | 同时查看 2、3、4 或 6 张图片 |
| **闪烁** | 让两张图片交替显示，发现细微的位移和修图痕迹 |
| **ΔE** | 找出肉眼能察觉的色彩差异 |
| **亮度** | 排除颜色干扰，只看明暗 |
| **溢出** | 找出过曝的高光和死黑的暗部 |
| **伪彩色** | 比较曝光 |
| **噪点** | 比较颗粒感和降噪效果 |

擦除、闪烁、差异和 ΔE 比较的是两张图片，需要使用 2 窗格布局。

## 其他实用功能

- **让隐藏的差异显现出来。** 同时为所有图片提亮阴影或增加对比度。每张图片的调整都相同，比较依然公平。按住 `\` 可查看原图。
- **用数据说话。** 查看每张图片的直方图、像素值和拍摄参数。
- **指出重点。** 标记一个区域，它会在每张图片上同时高亮。
- **随时接着看。** 把比较存储为会话，或将当前画面导出为 PNG 或 TIFF。
- **使用你的语言。** 支持中文、英语、法语、德语、意大利语、日语、韩语、葡萄牙语和西班牙语。

## 安装

需要 macOS 14 或更高版本。

1. 从[最新版本](https://github.com/franklioxygen/raw-comp/releases/latest)页面下载 `.dmg` 文件。
2. 打开它，将 RawComp 拖入“应用程序”文件夹。
3. 打开 RawComp。应用未经 Apple 公证，所以首次打开时会被 macOS 阻止。如果你信任它，请前往**系统设置 → 隐私与安全性**，向下滚动并点按**仍要打开**。

## 开始使用

1. **打开图片。** 将图片拖入窗口，或按 `⌘O`。手边没有照片？点按**打开示例图片**，就能试用上面截图中的这两张图。
2. **选择比较方式。** 在图片上方的比较栏中切换。
3. **放大查看。** 按 `⌘1` 显示 100%，拖动图片可移动位置。想单独移动某张图片时，关闭工具栏中的链接按钮。

### 键盘快捷键

| 快捷键 | 操作 |
| --- | --- |
| `⌘O` / `⇧⌘O` | 打开图片 / 会话 |
| `⌘S` / `⇧⌘E` | 存储会话 / 导出比较结果 |
| `⌘+` / `⌘-` / `⌘0` / `⌘1` | 放大 / 缩小 / 适合窗口 / 100% |
| `⌘[` / `⌘]` | 向左 / 向右旋转 |
| `⇧⌘[` / `⇧⌘]` | 上一个 / 下一个比较方式 |
| `⌥⌘2` `3` `4` `6` | 窗格数量 |
| `⌘L` / `⌥⌘I` | 图片同步移动 / 显示检查器 |
| 按住 `\` | 显示原图 |

## 支持的文件

支持 JPEG、PNG、HEIC、WebP、GIF、TIFF，以及大多数相机 RAW 文件，包括 DNG、CR2、CR3、NEF、ARW、RAF、RW2 和 ORF。

RawComp 使用 macOS 自带的解码器打开 RAW 文件，因此能否支持取决于你的相机和 macOS 版本。如果 macOS 无法解码，RawComp 会改为显示文件的预览图，并给出提示。判断锐度或噪点时请留意这一点。

<details>
<summary>可识别的全部扩展名</summary>

- **RAW：** `dng`、`arw`、`srf`、`sr2`、`cr2`、`cr3`、`crw`、`nef`、`nrw`、`raf`、`rw2`、`rw1`、`orf`、`ori`、`pef`、`ptx`、`kdc`、`dcr`、`k25`、`erf`、`mef`、`mos`、`iiq`、`3fr`、`fff`、`x3f`、`srw`、`bay`、`cap`
- **图片：** `jpg`、`jpeg`、`png`、`webp`、`heic`、`heif`、`gif`、`tif`、`tiff`

</details>

## 反馈

遇到问题，或缺少想要的功能？欢迎[提交 issue](https://github.com/franklioxygen/raw-comp/issues)。计划中的功能包括更完善的 RAW 解码、文件夹浏览和评分。

## 从源码构建

需要支持 Swift 6.1 或更高版本的 Xcode。

```bash
git clone https://github.com/franklioxygen/raw-comp.git
cd raw-comp
./scripts/run-debug-app.sh
```

脚本会构建 RawComp，并像普通应用一样打开它。运行测试请使用 `swift test`。

## 许可

RawComp 以 [MIT 许可证](LICENSE)发布。

示例图片和截图使用了 Jebulon 拍摄的 [Red boat Eretria Greece](https://commons.wikimedia.org/wiki/File:Red_boat_Eretria_Greece.jpg)，原图以 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) 发布。示例图片已缩小到 1920×1280，以两种 JPEG 质量保存，并移除了位置信息。
