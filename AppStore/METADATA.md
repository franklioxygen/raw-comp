# App Store listing

Texts and answers for App Store Connect. Limits: name and subtitle 30 characters, promotional text 170, keywords 100, description 4000.

## Build and upload

```bash
./scripts/app-store.sh check    # archive and verify, no Apple account needed
./scripts/app-store.sh export   # signed installer package in dist/app-store
./scripts/app-store.sh upload   # send the build to App Store Connect
```

The version comes from `Sources/RawComp/Info.plist`, which `scripts/release.sh` bumps. App Store Connect accepts each build number once.

### With GitHub Actions

The **App Store** workflow runs the same script on GitHub. It needs three repository secrets from an App Store Connect API key with the Admin role:

| Secret | Value |
| --- | --- |
| `ASC_API_KEY_ID` | Key ID |
| `ASC_API_ISSUER_ID` | Issuer ID |
| `ASC_API_KEY_P8_BASE64` | The `.p8` file, encoded with `base64` |

1. Run it with `export`. This signs the build without uploading it, and registers the bundle ID if it is new.
2. Create the app in App Store Connect with the values below. The bundle ID can only be chosen there once it is registered.
3. Run it with `upload`.

Each run adds a development certificate named "Created via API" to the developer account. Revoke old ones from time to time, because Apple limits their number.

## App information

| Field | Value |
| --- | --- |
| Platform | macOS |
| Bundle ID | `com.rawcomp.app` |
| SKU | `rawcomp-mac` |
| Primary language | English (U.S.) |
| Category | Photo & Video, secondary: Graphics & Design |
| Copyright | 2026 Peifan Li |
| Support URL | https://github.com/franklioxygen/raw-comp/issues |
| Marketing URL | https://github.com/franklioxygen/raw-comp |
| Privacy policy URL | https://github.com/franklioxygen/raw-comp/blob/main/PRIVACY.md |
| App privacy | Data Not Collected |
| Age rating | No to every question |
| Encryption | None (`ITSAppUsesNonExemptEncryption` is `NO`) |
| Content rights | No third-party content that needs a license. The sample photo is CC0. |

## English (U.S.)

### Name

```text
RawComp
```

### Subtitle

```text
Compare photos pixel by pixel
```

### Promotional text

```text
Which export is sharper? What did compression cost? Open your images together, zoom in, and see exactly what differs.
```

### Keywords

```text
image,diff,side by side,raw,exif,histogram,sharpness,noise,before after,photographer,jpeg,delta
```

### Description

```text
See exactly how your photos differ.

RawComp opens 2 to 6 images side by side. Zoom in, and every image moves in step, so you are always looking at the same spot. It is made for photographers, retouchers and anyone who has to choose between nearly identical images.

It only compares. Your files are never changed.

WAYS TO COMPARE
• Side by Side: look at 2, 3, 4 or 6 images at once
• Wipe: drag a divider from one version to the other
• Blink: flip between two images to spot small shifts and retouching
• Difference: everything that is the same turns black, what is left is what changed
• ΔE: find where colors differ to the eye
• Edges, Noise, Luma, Clipping and False Color: judge sharpness, grain, brightness and exposure

ALSO USEFUL
• Lift the shadows or add contrast to all images at once to bring out hidden differences
• Read the histogram, pixel values and camera settings of each image
• Mark a region and see it highlighted in every image
• Save a comparison as a session, or export what you see as PNG or TIFF

SUPPORTED FILES
JPEG, PNG, HEIC, WebP, GIF, TIFF and most camera RAW files, including DNG, CR2, CR3, NEF, ARW, RAF, RW2 and ORF. RAW files are opened with the decoders built into macOS, so support depends on your camera and macOS version.

PRIVATE
No account, no ads, no tracking. Your images never leave your Mac.
```

### What's new

```text
First release on the Mac App Store.
```

## Simplified Chinese

### Name

```text
RawComp
```

### Subtitle

```text
逐像素对比照片差异
```

### Promotional text

```text
哪次导出更锐利？压缩损失了多少细节？把图片放在一起打开并放大，差别一目了然。
```

### Keywords

```text
图片对比,照片对比,看图,修图,摄影,锐度,噪点,直方图,差异,并排,前后对比,画质,压缩,RAW,EXIF
```

### Description

```text
看清照片之间的每一处差别。

RawComp 可以并排打开 2 到 6 张图片。放大后，所有图片同步移动，你看到的始终是同一个位置。适合摄影师、修图师，以及任何需要在几乎一样的图片中做选择的人。

它只做对比，绝不修改你的文件。

对比方式
• 并排：同时查看 2、3、4 或 6 张图片
• 擦除：拖动分隔线，从一个版本过渡到另一个版本
• 闪烁：在两张图片间快速切换，发现细微位移和修饰痕迹
• 差异：相同的部分变成黑色，留下的就是改动
• ΔE：找出人眼能察觉的颜色差别
• 边缘、噪点、亮度、溢出和伪彩色：判断锐度、颗粒、明暗与曝光

更多功能
• 同时提亮所有图片的阴影或增加对比度，让隐藏的差别显现出来
• 查看每张图片的直方图、像素值和相机参数
• 标记一个区域，在所有图片中同步高亮
• 将对比存储为会话，或把当前画面导出为 PNG 或 TIFF

支持的文件
JPEG、PNG、HEIC、WebP、GIF、TIFF，以及大多数相机 RAW 文件，包括 DNG、CR2、CR3、NEF、ARW、RAF、RW2 和 ORF。RAW 文件由 macOS 内置的解码器打开，具体支持情况取决于相机型号和 macOS 版本。

保护隐私
无需账户，没有广告，没有跟踪。图片永远不会离开你的 Mac。
```

### What's new

```text
首次登陆 Mac App Store。
```

## Notes for App Review

```text
No account or purchase is needed.

To try the app without your own photos, click "Open Sample Images" in the welcome screen or choose File > Open Sample Images. Then switch views in the bar above the images and press Command-1 to zoom to 100%.

The app reads only files the user opens or drops into the window. It keeps security-scoped bookmarks for them so that the last comparison and recent sessions can be opened again after a relaunch. It makes no network connections.
```
