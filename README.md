<p align="center">
  <img width="128" height="128" alt="RawComp app icon" src="https://github.com/user-attachments/assets/f243fc9f-c521-4b75-a801-7424d81ad1ad" />
</p>

<h1 align="center">RawComp</h1>

<p align="center">
  <strong>See exactly how your photos differ.</strong><br />
  A Mac app that compares 2 to 6 images side by side, down to the pixel.
</p>

<p align="center">
  <a href="https://github.com/franklioxygen/raw-comp/releases/latest"><strong>Download for macOS</strong></a>
  &nbsp;·&nbsp;
  <a href="README.zh-CN.md">中文</a>
</p>

<p align="center">
  <img width="900" alt="The same photo at two JPEG qualities, side by side at 200%" src="docs/images/side-by-side.en.webp" />
</p>

Which export is sharper? How much did compression cost? Which of two edits holds the shadows better? Open the files together and zoom in: every image moves in step, so you are always looking at the same spot.

RawComp is for photographers, retouchers and anyone who has to choose between nearly identical images. It only compares. Your files are never changed.

## Ways to Compare

Switch views with one click in the bar above the images.

### Wipe

Drag the divider across the picture to go from one version to the other.

<img width="900" alt="Wipe view with a divider between the original and the compressed photo" src="docs/images/wipe.en.webp" />

### Difference

Everything that is the same turns black. Whatever is left is what changed, and **Gain** makes it brighter.

<img width="900" alt="Difference view showing what compression changed in the photo" src="docs/images/difference.en.webp" />

### Edges

Shows only outlines and texture, to judge sharpness. Here the compressed version on the right gives itself away with blocks in the water.

<img width="900" alt="Edges view of both photos, with compression blocks visible in the water on the right" src="docs/images/edges.en.webp" />

### And more

| View | Good for |
| --- | --- |
| **Side by Side** | Looking at 2, 3, 4 or 6 images at once |
| **Blink** | Spotting small shifts and retouching, by flipping between two images |
| **ΔE** | Finding where colors differ to the eye |
| **Luma** | Judging brightness without being distracted by color |
| **Clipping** | Finding blown highlights and blocked shadows |
| **False Color** | Comparing exposure |
| **Noise** | Comparing grain and noise reduction |

Wipe, Blink, Difference and ΔE compare two images, so they need the 2-pane layout.

## Also Useful

- **Bring out hidden differences.** Lift the shadows or add contrast to all images at once. Every image is treated the same, so the comparison stays fair. Hold `\` to see the originals.
- **Check the numbers.** Read the histogram, pixel values and camera settings of each image.
- **Point something out.** Mark a region and it is highlighted in every image.
- **Pick up where you left off.** Save a comparison as a session, or export what you see as PNG or TIFF.
- **Use it in your language.** English, Chinese, French, German, Italian, Japanese, Korean, Portuguese and Spanish.

## Install

You need macOS 14 or newer.

1. Download the `.dmg` file from the [latest release](https://github.com/franklioxygen/raw-comp/releases/latest).
2. Open it and drag RawComp to Applications.
3. Open RawComp. The app is not notarized by Apple, so macOS blocks it the first time. If you trust it, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

## Get Started

1. **Open your images.** Drop them into the window or press `⌘O`. No photos at hand? Click **Open Sample Images** to try the pair shown above.
2. **Pick a view** in the bar above the images.
3. **Zoom in.** Press `⌘1` for 100% and drag to move around. To move images separately, turn off the link button in the toolbar.

### Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘O` / `⇧⌘O` | Open images / session |
| `⌘S` / `⇧⌘E` | Save session / export comparison |
| `⌘+` / `⌘-` / `⌘0` / `⌘1` | Zoom in / zoom out / fit / 100% |
| `⌘[` / `⌘]` | Rotate left / right |
| `⇧⌘[` / `⇧⌘]` | Previous / next view |
| `⌥⌘2` `3` `4` `6` | Number of panes |
| `⌘L` / `⌥⌘I` | Move images together / show the inspector |
| Hold `\` | Show the original images |

## Supported Files

JPEG, PNG, HEIC, WebP, GIF, TIFF and most camera RAW files, including DNG, CR2, CR3, NEF, ARW, RAF, RW2 and ORF.

RawComp opens RAW files with the decoders built into macOS, so support depends on your camera and macOS version. When macOS can't decode a file, RawComp shows its preview image instead and tells you so. Keep that in mind when you judge sharpness or noise.

<details>
<summary>All recognized file extensions</summary>

- **RAW:** `dng`, `arw`, `srf`, `sr2`, `cr2`, `cr3`, `crw`, `nef`, `nrw`, `raf`, `rw2`, `rw1`, `orf`, `ori`, `pef`, `ptx`, `kdc`, `dcr`, `k25`, `erf`, `mef`, `mos`, `iiq`, `3fr`, `fff`, `x3f`, `srw`, `bay`, `cap`
- **Images:** `jpg`, `jpeg`, `png`, `webp`, `heic`, `heif`, `gif`, `tif`, `tiff`

</details>

## Feedback

Found a bug or missing something? [Open an issue](https://github.com/franklioxygen/raw-comp/issues). Better RAW decoding, folder browsing, and ratings are planned.

## Build from Source

You need Xcode with Swift 6.1 or newer.

```bash
git clone https://github.com/franklioxygen/raw-comp.git
cd raw-comp
./scripts/run-debug-app.sh
```

This builds RawComp and opens it as a regular app. Run the tests with `swift test`.

## License

RawComp is available under the [MIT License](LICENSE).

The sample images and the screenshots use [Red boat Eretria Greece](https://commons.wikimedia.org/wiki/File:Red_boat_Eretria_Greece.jpg) by Jebulon, released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The samples are scaled to 1920×1280 and saved at two JPEG qualities, without the location data.
