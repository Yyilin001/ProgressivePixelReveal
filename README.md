# ProgressivePixelReveal

<p align="center">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Platforms-iOS%2017%2B%20%7C%20macOS%2014%2B-blue.svg" alt="Platforms" />
  <img src="https://img.shields.io/badge/Renderer-SwiftUI%20%2B%20Metal-purple.svg" alt="SwiftUI + Metal" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

A lightweight, GPU-accelerated **SwiftUI + Metal** (`[[ stitchable ]]`) image reveal effect that progressively decodes any SwiftUI view from ordered Bayer pixel dithering into the crisp original image — complete with a matching dithered pixel progress bar and studio upload card.

<p align="center">
  <img src="Assets/preview-banner.png" alt="ProgressivePixelReveal Light & Dark Mode Preview" width="100%" />
</p>

---

## Features

- **4 Reveal Modes (`ProgressiveFillMode`)**
  - `.dissolve` *(default)* — Organic blue-noise-like pixel fill across the entire canvas with power-of-2 grid subdivision (`32 → 64 → 128`) for zero edge slivers and zero scanline seams.
  - `.radial` — Dithered pixel ripples expanding radially from the center.
  - `.pixelBloom` — Halftone dots blooming outward into full square tiles while refining into the full-resolution photo.
  - `.scan(direction:scanlineOpacity:)` — Multi-pass directional scanline sweep carrying its own `ProgressiveScanDirection` (`.topToBottom`, `.bottomToTop`, `.leftToRight`, `.rightToLeft`) and optional frontier highlight line.
- **2 Color Progression Presets (`ProgressiveColorStyle`)**
  - `.fullSpectrum` *(default)* — Artistic multi-stage decode: 1-bit monochrome → 4-level grayscale → limited color → fine RGB Bayer → original (ideal for 2.5s–5s upload/showcase moments).
  - `.colorOnly` — Fast true-color pixel decode: coarse color → medium color → fine color → original (ideal for snappy 0.4s–1.2s feed & gallery loading).
- **Light & Dark Mode + Custom Palettes (`ProgressivePalette`)**
  - Automatically adapts to `@Environment(\.colorScheme)` (`.lightPaper` in Light Mode, low-glare `.darkStudio` in Dark Mode with natural luminance polarity preserved).
  - Supports custom `ProgressivePalette(ink:backdrop:)` and `.transparent(ink:)` so transparent PNG silhouettes materialize cleanly over any background.
- **Native 60/120Hz ProMotion Performance**
  - `ProgressivePixelRevealModifier`, `DitherProgressBar`, and the `ProgressiveUploadCard` status row all conform to `Animatable`.
  - Driven directly by SwiftUI's `withAnimation(.linear(duration:))` on `CADisplayLink` — zero `Timer` / `Task.sleep` polling and zero parent `body` invalidation.
  - Automatically disables `.layerEffect` when `progress >= 0.9999` (zero idle GPU overhead).
- **Cross-Platform & App Store Safe**
  - Zero third-party dependencies and no precompiled single-platform `.metallib` binaries inside the Swift Package; Xcode compiles `ProgressiveDither.metal` natively for each target architecture.

---

## Requirements

- **iOS 17.0+** / **macOS 14.0+**
- **Swift 6.0+** / **Xcode 16+**

---

## Installation

### Swift Package Manager (Recommended)

Add `ProgressivePixelReveal` in Xcode via **File → Add Package Dependencies...** using:

```text
https://github.com/Yyilin001/ProgressivePixelReveal.git
```

Or add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/Yyilin001/ProgressivePixelReveal.git", from: "1.0.0")
]
```

### Direct Source Drop-In

Prefer zero SPM setup? Copy just these 2 files into your Xcode app target:

1. `Sources/ProgressivePixelReveal/Shaders/ProgressiveDither.metal`
2. `Sources/ProgressivePixelReveal/ProgressivePixelReveal.swift`

*(Optionally also copy `DitherProgressBar.swift` and `ProgressiveUploadCard.swift`.)*

---

## Usage

### 1. Basic Progressive Pixel Reveal

```swift
import ProgressivePixelReveal
import SwiftUI

struct PhotoRevealView: View {
    @State private var progress: Double = 0.0

    var body: some View {
        VStack(spacing: 16) {
            Image("sample")
                .resizable()
                .scaledToFill()
                .frame(width: 320, height: 220)
                .progressivePixelReveal(
                    progress: progress,
                    densityScale: 1.0,
                    fillMode: .dissolve,
                    colorStyle: .fullSpectrum
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            DitherProgressBar(progress: progress)
                .frame(width: 320)

            Button("Reveal") {
                progress = 0.0
                withAnimation(.linear(duration: 3.5)) {
                    progress = 1.0
                }
            }
        }
    }
}
```

### 2. Switching Reveal Modes, Directions & Fast Color-Only Loading

```swift
// Fast color-only reveal for image feeds (0.8s)
Image("feed-photo")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .dissolve,
        colorStyle: .colorOnly
    )

// Radial pixel ripple from center
Image("avatar")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .radial
    )

// Directional scanline sweep (direction & scanline opacity carried by .scan)
Image("banner")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .scan(direction: .leftToRight, scanlineOpacity: 0.65)
    )

// Transparent RGBA artwork floating over your own background
Image("character-rgba")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .dissolve,
        palette: .transparent(ink: .indigo)
    )
```

### 3. Ready-Made Studio Upload Card

```swift
ProgressiveUploadCard(
    progress: progress,
    metadata: ProgressiveUploadMetadata(
        fileName: "studio-shot.png",
        totalMegabytes: 9.1,
        pixelDimensions: "2840 × 2712",
        transferSpeedMBps: 2.6
    ),
    fillMode: .dissolve,
    colorStyle: .fullSpectrum,
    onReset: { progress = 0.0 }
) {
    Image("studio-shot")
        .resizable()
        .scaledToFill()
        .aspectRatio(1.06, contentMode: .fit)
}
```

---

## Running the Demos

- **iOS Demo (Simulator or Device)**: Open `Examples/iOSDemo/ProgressivePixelRevealDemo.xcodeproj` in Xcode and run the `ProgressivePixelRevealDemo` scheme.
- **macOS Demo**: Open `Package.swift` in Xcode and run the `ProgressivePixelRevealMacDemo` scheme.

---

## Repository Structure

```text
ProgressivePixelReveal/
├── Package.swift
├── LICENSE
├── README.md
├── README.zh-CN.md
├── Assets/
│   └── preview-banner.png
├── Sources/
│   ├── ProgressivePixelReveal/          # Core library (iOS 17+ / macOS 14+)
│   │   ├── ProgressivePixelReveal.swift
│   │   ├── DitherProgressBar.swift
│   │   ├── ProgressiveUploadCard.swift
│   │   └── Shaders/
│   │       └── ProgressiveDither.metal
│   └── ProgressivePixelRevealDemo/      # macOS interactive demo
├── Tests/
│   └── ProgressivePixelRevealTests/     # Swift Testing unit tests
└── Examples/
    └── iOSDemo/                         # Full iOS SwiftUI demo app
```

---

## License

`ProgressivePixelReveal` is released under the **MIT License**. See [LICENSE](LICENSE) for details.
