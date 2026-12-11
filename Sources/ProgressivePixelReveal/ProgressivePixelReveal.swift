import SwiftUI

/// Sweep direction used by `ProgressiveFillMode.scan`.
public enum ProgressiveScanDirection: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case topToBottom = 0
    case bottomToTop = 1
    case leftToRight = 2
    case rightToLeft = 3

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .topToBottom: return "上→下"
        case .bottomToTop: return "下→上"
        case .leftToRight: return "左→右"
        case .rightToLeft: return "右→左"
        }
    }
}

/// Controls how pixel cells progressively reveal the original image.
public enum ProgressiveFillMode: Hashable, Sendable {
    /// Pixels organically populate and refine cell-by-cell across the entire canvas.
    case dissolve
    /// Dithered pixel ripples expand radially outward from the center of the image.
    case radial
    /// Halftone dots bloom outward into square tiles while refining into the full photo.
    case pixelBloom
    /// Multi-pass directional scanline sweep across the image.
    case scan(
        direction: ProgressiveScanDirection = .topToBottom,
        scanlineOpacity: Double = 0.65
    )

    public var displayName: String {
        switch self {
        case .dissolve: return "散点填充"
        case .radial: return "中心扩散"
        case .pixelBloom: return "点阵生长"
        case .scan: return "扫描还原"
        }
    }

    internal var shaderParameters: (mode: Double, direction: Double, scanlineOpacity: Double) {
        switch self {
        case .dissolve:
            return (0, 0, 0)
        case .radial:
            return (1, 0, 0)
        case .pixelBloom:
            return (2, 0, 0)
        case let .scan(direction, scanlineOpacity):
            return (3, Double(direction.rawValue), scanlineOpacity)
        }
    }
}

/// Stage preset controlling whether the reveal walks through monochrome/grayscale
/// dithering or starts directly from true-color pixel blocks.
public enum ProgressiveColorStyle: Int, CaseIterable, Identifiable, Hashable, Sendable {
    /// Full artistic progression: 1-bit monochrome → grayscale → limited color → fine RGB → original.
    /// Ideal for deliberate 2.5s–5s showcase or upload animations.
    case fullSpectrum = 0
    /// Fast color-only progression: coarse color pixels → medium color → fine color → original.
    /// Ideal for snappy 0.4s–1.2s photo feed / image-loading transitions.
    case colorOnly = 1

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .fullSpectrum: return "完整渐进"
        case .colorOnly: return "彩色快充"
        }
    }
}

/// Ink and backdrop colors used by monochrome/grayscale stages and empty canvas cells.
public struct ProgressivePalette: Hashable, Sendable {
    public var ink: Color
    public var backdrop: Color

    public init(ink: Color, backdrop: Color) {
        self.ink = ink
        self.backdrop = backdrop
    }

    /// Warm paper light-mode aesthetic (`#1B1A19` ink on `#F4EFE8` paper).
    public static let lightPaper = ProgressivePalette(
        ink: Color(red: 0.105, green: 0.102, blue: 0.098),
        backdrop: Color(red: 0.955, green: 0.938, blue: 0.910)
    )

    /// Deep charcoal dark-mode aesthetic (muted warm silver `#8F8C87` highlights on `#161618` canvas,
    /// avoiding a harsh bright flash on dark cards before color stages bloom in).
    public static let darkStudio = ProgressivePalette(
        ink: Color(red: 0.56, green: 0.55, blue: 0.53),
        backdrop: Color(red: 0.086, green: 0.086, blue: 0.094)
    )

    /// Transparent backdrop so pixel dots materialize directly over whatever sits behind the view.
    public static func transparent(
        ink: Color = Color(red: 0.105, green: 0.102, blue: 0.098)
    ) -> ProgressivePalette {
        ProgressivePalette(ink: ink, backdrop: .clear)
    }

    /// Returns `.darkStudio` in Dark Mode and `.lightPaper` in Light Mode.
    public static func adaptive(for colorScheme: ColorScheme) -> ProgressivePalette {
        colorScheme == .dark ? .darkStudio : .lightPaper
    }
}

/// Resolves the compiled Metal `ShaderLibrary` across SwiftPM builds (Xcode compiles
/// `Shaders/ProgressiveDither.metal` into `Bundle.module`'s `default.metallib` for every
/// Apple platform) and direct drop-in Xcode app targets (`ShaderLibrary.default`).
enum ProgressiveShaderLibrary {
    static let shared: ShaderLibrary = {
        #if SWIFT_PACKAGE
        if Bundle.module.url(forResource: "default", withExtension: "metallib") != nil {
            return .bundle(.module)
        }
        #endif
        return .default
    }()
}

/// An `Animatable` view modifier that progressively reveals any SwiftUI view
/// from Bayer pixel dithering to the crisp original image via organic fill modes
/// or a 4-direction scanline sweep, with automatic Light/Dark Mode palette support.
public struct ProgressivePixelRevealModifier: ViewModifier, @preconcurrency Animatable {
    @Environment(\.colorScheme) private var colorScheme

    public var progress: Double
    public var densityScale: Double
    public var fillMode: ProgressiveFillMode
    public var colorStyle: ProgressiveColorStyle
    public var palette: ProgressivePalette?

    public var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    public init(
        progress: Double,
        densityScale: Double = 1.0,
        fillMode: ProgressiveFillMode = .dissolve,
        colorStyle: ProgressiveColorStyle = .fullSpectrum,
        palette: ProgressivePalette? = nil
    ) {
        self.progress = progress
        self.densityScale = densityScale
        self.fillMode = fillMode
        self.colorStyle = colorStyle
        self.palette = palette
    }

    public func body(content: Content) -> some View {
        let clampedProgress = min(max(progress, 0.0), 1.0)
        let clampedDensity = max(densityScale, 0.25)
        let isEffectActive = clampedProgress < 0.9999
        let params = fillMode.shaderParameters
        let resolvedPalette = palette ?? .adaptive(for: colorScheme)

        content
            .compositingGroup()
            .visualEffect { view, proxy in
                let size = proxy.size
                let maxBlock = ceil(max(size.width, 1.0) / (30.0 * clampedDensity)) + 4.0
                let sampleOffset = CGSize(width: maxBlock, height: maxBlock)

                return view.layerEffect(
                    ProgressiveShaderLibrary.shared.progressiveDitherReveal(
                        .float2(size),
                        .float(clampedProgress),
                        .float(clampedDensity),
                        .float(params.mode),
                        .float(params.direction),
                        .float(params.scanlineOpacity),
                        .float(Double(colorStyle.rawValue)),
                        .color(resolvedPalette.ink),
                        .color(resolvedPalette.backdrop)
                    ),
                    maxSampleOffset: sampleOffset,
                    isEnabled: isEffectActive
                )
            }
    }
}

public extension View {
    /// Progressively reveals a view from Bayer pixel dithering to the full original image.
    ///
    /// - Parameters:
    ///   - progress: Normalized reveal progress in `0.0...1.0`.
    ///   - densityScale: Pixel grid density multiplier (`1.0` default).
    ///   - fillMode: Reveal style (`.dissolve`, `.radial`, `.pixelBloom`, or `.scan(direction:scanlineOpacity:)`).
    ///   - colorStyle: `.fullSpectrum` (monochrome → grayscale → color → original) or `.colorOnly` (fast true-color pixel reveal).
    ///   - palette: Optional custom ink/backdrop palette (including `.transparent()`). Defaults to adapting automatically to Light/Dark Mode.
    func progressivePixelReveal(
        progress: Double,
        densityScale: Double = 1.0,
        fillMode: ProgressiveFillMode = .dissolve,
        colorStyle: ProgressiveColorStyle = .fullSpectrum,
        palette: ProgressivePalette? = nil
    ) -> some View {
        modifier(
            ProgressivePixelRevealModifier(
                progress: progress,
                densityScale: densityScale,
                fillMode: fillMode,
                colorStyle: colorStyle,
                palette: palette
            )
        )
    }
}
