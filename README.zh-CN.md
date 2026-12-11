# ProgressivePixelReveal

<p align="center">
  <a href="README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Platforms-iOS%2017%2B%20%7C%20macOS%2014%2B-blue.svg" alt="Platforms" />
  <img src="https://img.shields.io/badge/Renderer-SwiftUI%20%2B%20Metal-purple.svg" alt="SwiftUI + Metal" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

一个轻量级、基于 **SwiftUI + Metal**（`[[ stitchable ]]`）GPU 加速的渐进式像素点阵还原组件库：可将任意 SwiftUI 视图从 Bayer 有序像素抖动丝滑还原至高清原图，并附带同款像素抖动进度条与上传预览卡片组件。

<p align="center">
  <img src="Assets/preview-banner.png" alt="ProgressivePixelReveal 浅色与深色模式效果预览" width="100%" />
</p>

---

## 核心特性

- **4 种还原模式（`ProgressiveFillMode`）**
  - `.dissolve` *（默认，散点填充）*：基于 Bayer 有序分布与区块相位抖动，网格按 `32 → 64 → 128`（2 的幂次）精确 `2×2` 细分，整张画面均匀有机填充，无扫描线、无切片毛边。
  - `.radial` *（中心扩散）*：以像素点阵涟漪的形式从画面中心向外扩散填满。
  - `.pixelBloom` *（点阵生长）*：每个像素格从居中圆点逐渐膨胀填满方格并同步细化至原图。
  - `.scan(direction:scanlineOpacity:)` *（扫描还原）*：经典多阶段定向扫描，由关联值直接携带扫描方向（`.topToBottom` / `.bottomToTop` / `.leftToRight` / `.rightToLeft`）与前沿扫描高光线透明度。
- **2 种色彩阶段预设（`ProgressiveColorStyle`）**
  - `.fullSpectrum` *（默认，完整渐进）*：1-bit 单色点阵 → 4 级灰度 → 有限色彩 → 细 RGB 抖动 → 原图（适合 2.5s–5s 上传/仪式感展示动效）。
  - `.colorOnly` *（彩色快充）*：跳过黑白与灰度阶段，直接从粗彩色像素块逐级细化至原图（适合 0.4s–1.2s 相册、瀑布流等快速加载过渡）。
- **深色模式自适应 & 自定义配色（`ProgressivePalette`）**
  - 默认自动响应 `@Environment(\.colorScheme)`（浅色 `.lightPaper` / 深色低眩光 `.darkStudio`，深色下保持自然明暗极性不反色）。
  - 支持自定义 `ProgressivePalette(ink:backdrop:)` 以及 `.transparent(ink:)` 透明底，透明通道 PNG 可直接沿主体轮廓浮现像素。
- **原生 60/120Hz 高性能动画**
  - `ProgressivePixelRevealModifier`、`DitherProgressBar` 及 `ProgressiveUploadCard` 状态栏均遵循 `Animatable` 协议。
  - 直接用 SwiftUI 原生 `withAnimation(.linear(duration:))` 驱动，自动走系统 `CADisplayLink`（适配 120Hz ProMotion），无需 `Timer` / `Task.sleep` 轮询，也不会高频重算父视图 `body`。
  - 当 `progress >= 0.9999` 时自动关闭 `.layerEffect`，还原完成后零 GPU 额外开销。
- **零第三方依赖 & 跨平台 App Store 安全**
  - SwiftPM 包内不包含任何单平台预编译 `.metallib`，由 Xcode 自动为 iOS / iPadOS / macOS / visionOS 原生编译 `ProgressiveDither.metal`。

---

## 环境要求

- **iOS 17.0+** / **macOS 14.0+**
- **Swift 6.0+** / **Xcode 16+**

---

## 安装方式

### Swift Package Manager（推荐）

在 Xcode 中选择 **File → Add Package Dependencies...**，输入仓库地址：

```text
https://github.com/Yyilin001/ProgressivePixelReveal.git
```

或在你的 `Package.swift` 中添加依赖：

```swift
dependencies: [
    .package(url: "https://github.com/Yyilin001/ProgressivePixelReveal.git", from: "1.0.0")
]
```

### 直接复制源码集成

如果不想引入 SPM，只需把以下 **2 个核心文件**拖入你的 Xcode Target 即可使用：

1. `Sources/ProgressivePixelReveal/Shaders/ProgressiveDither.metal`
2. `Sources/ProgressivePixelReveal/ProgressivePixelReveal.swift`

*（如需像素进度条与上传卡片，可一并复制 `DitherProgressBar.swift` 和 `ProgressiveUploadCard.swift`。）*

---

## 使用示例

### 1. 基础渐进像素还原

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

            Button("开始还原") {
                progress = 0.0
                withAnimation(.linear(duration: 3.5)) {
                    progress = 1.0
                }
            }
        }
    }
}
```

### 2. 切换填充模式、扫描方向与彩色快充

```swift
// 列表 / 相册快速彩色加载（0.8s）
Image("feed-photo")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .dissolve,
        colorStyle: .colorOnly
    )

// 中心扩散像素涟漪
Image("avatar")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .radial
    )

// 定向扫描还原（方向与扫描线透明度由 .scan 关联值携带）
Image("banner")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .scan(direction: .leftToRight, scanlineOpacity: 0.65)
    )

// 透明 RGBA 图片使用透明底直接浮现轮廓像素
Image("character-rgba")
    .resizable()
    .progressivePixelReveal(
        progress: progress,
        fillMode: .dissolve,
        palette: .transparent(ink: .indigo)
    )
```

### 3. 开箱即用的上传卡片组件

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

## 运行示例工程

- **iOS Demo（模拟器 / 真机）**：用 Xcode 打开 `Examples/iOSDemo/ProgressivePixelRevealDemo.xcodeproj`，选择 `ProgressivePixelRevealDemo` Scheme 运行。
- **macOS Demo**：用 Xcode 打开根目录 `Package.swift`，选择 `ProgressivePixelRevealMacDemo` Scheme 运行。

---

## 目录结构

```text
ProgressivePixelReveal/
├── Package.swift
├── LICENSE
├── README.md
├── README.zh-CN.md
├── Assets/
│   └── preview-banner.png
├── Sources/
│   ├── ProgressivePixelReveal/          # 核心组件库（iOS 17+ / macOS 14+）
│   │   ├── ProgressivePixelReveal.swift
│   │   ├── DitherProgressBar.swift
│   │   ├── ProgressiveUploadCard.swift
│   │   └── Shaders/
│   │       └── ProgressiveDither.metal
│   └── ProgressivePixelRevealDemo/      # macOS 交互演示 App
├── Tests/
│   └── ProgressivePixelRevealTests/     # Swift Testing 单元测试
└── Examples/
    └── iOSDemo/                         # 完整 iOS SwiftUI 演示工程
```

---

## 开源协议

本项目基于 **MIT License** 开源，详见 [LICENSE](LICENSE)。
