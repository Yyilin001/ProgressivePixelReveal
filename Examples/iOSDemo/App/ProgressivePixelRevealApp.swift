import PhotosUI
import ProgressivePixelReveal
import SwiftUI
import UIKit

@main
struct ProgressivePixelRevealApp: App {
    var body: some Scene {
        WindowGroup {
            iOSDemoView()
        }
    }
}

/// Color theme harmonized with IMG_7730.PNG (twilight indigo, crystal periwinkle,
/// astral lavender, nebula rose-blush, and warm starlight).
private enum AstralTheme {
    // Light Mode
    static let lightPageTop = Color(red: 0.969, green: 0.955, blue: 0.988)      // #F7F4FC
    static let lightPageBottom = Color(red: 0.933, green: 0.922, blue: 0.973)   // #EEEBF8
    static let lightCardFill = Color(red: 0.996, green: 0.992, blue: 1.000)     // #FEFDFF
    static let lightAccent = Color(red: 0.306, green: 0.263, blue: 0.569)       // #4E4391 twilight indigo
    static let lightProgressEmpty = Color(red: 0.910, green: 0.894, blue: 0.953)// #E8E4F3
    static let lightPalette = ProgressivePalette(
        ink: Color(red: 0.173, green: 0.157, blue: 0.310),                      // #2C284F deep indigo ink
        backdrop: Color(red: 0.957, green: 0.945, blue: 0.984)                  // #F4F1FB pearl lilac
    )

    // Dark Mode
    static let darkPageTop = Color(red: 0.055, green: 0.051, blue: 0.098)       // #0E0D19 astral midnight
    static let darkPageBottom = Color(red: 0.086, green: 0.075, blue: 0.145)    // #161325 deep nebula
    static let darkCardFill = Color(red: 0.106, green: 0.098, blue: 0.169)      // #1B192B twilight velvet
    static let darkAccent = Color(red: 0.725, green: 0.663, blue: 0.988)        // #B9A9FC luminous lavender
    static let darkProgressEmpty = Color(red: 0.184, green: 0.169, blue: 0.286) // #2F2B49
    static let darkPalette = ProgressivePalette(
        ink: Color(red: 0.616, green: 0.573, blue: 0.824),                      // #9D92D2 soft periwinkle silver
        backdrop: Color(red: 0.078, green: 0.071, blue: 0.137)                  // #141223 deep cosmic backdrop
    )
}

struct iOSDemoView: View {
    private enum RevealKind: String, CaseIterable, Identifiable {
        case dissolve = "散点填充"
        case radial = "中心扩散"
        case pixelBloom = "点阵生长"
        case scan = "扫描还原"

        var id: String { rawValue }
    }

    private enum BackdropPreset: String, CaseIterable, Identifiable {
        case adaptive = "星雾底"
        case transparent = "透明底"

        var id: String { rawValue }
    }

    @Environment(\.colorScheme) private var systemColorScheme

    @State private var overrideColorScheme: ColorScheme? = nil
    @State private var progress: Double = 0.0
    @State private var isPlaying: Bool = false
    @State private var duration: Double = 4.5
    @State private var densityScale: Double = 1.0
    @State private var revealKind: RevealKind = .dissolve
    @State private var colorStyle: ProgressiveColorStyle = .fullSpectrum
    @State private var backdropPreset: BackdropPreset = .adaptive
    @State private var scanDirection: ProgressiveScanDirection = .topToBottom
    @State private var showScanline: Bool = true
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var customImage: UIImage?
    @State private var metadata = ProgressiveUploadMetadata(
        fileName: "IMG_7730.PNG",
        totalMegabytes: 9.1,
        pixelDimensions: "2840 × 2712",
        transferSpeedMBps: 2.6
    )

    // Lightweight bookkeeping for accurate pause/resume without any polling Task
    @State private var playbackToken = UUID()
    @State private var runStartDate: Date?
    @State private var runStartProgress: Double = 0.0
    @State private var runDuration: Double = 4.5

    private var isDarkMode: Bool {
        (overrideColorScheme ?? systemColorScheme) == .dark
    }

    private var activeFillMode: ProgressiveFillMode {
        switch revealKind {
        case .dissolve:
            return .dissolve
        case .radial:
            return .radial
        case .pixelBloom:
            return .pixelBloom
        case .scan:
            return .scan(
                direction: scanDirection,
                scanlineOpacity: showScanline ? 0.65 : 0.0
            )
        }
    }

    private var activePalette: ProgressivePalette {
        switch backdropPreset {
        case .adaptive:
            return isDarkMode ? AstralTheme.darkPalette : AstralTheme.lightPalette
        case .transparent:
            let ink = isDarkMode ? AstralTheme.darkPalette.ink : AstralTheme.lightPalette.ink
            return .transparent(ink: ink)
        }
    }

    private var cardFill: Color {
        isDarkMode ? AstralTheme.darkCardFill : AstralTheme.lightCardFill
    }

    private var accentTint: Color {
        isDarkMode ? AstralTheme.darkAccent : AstralTheme.lightAccent
    }

    private var progressEmptyColor: Color {
        isDarkMode ? AstralTheme.darkProgressEmpty : AstralTheme.lightProgressEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Astral themed progressive upload card
                    ProgressiveUploadCard(
                        progress: progress,
                        metadata: metadata,
                        densityScale: densityScale,
                        fillMode: activeFillMode,
                        colorStyle: colorStyle,
                        palette: activePalette,
                        cardBackgroundColor: cardFill,
                        progressFilledColor: accentTint,
                        progressEmptyColor: progressEmptyColor,
                        onReset: {
                            setProgressImmediately(0.0)
                        }
                    ) {
                        artworkFrame
                    }

                    // Leaf Animatable stage badge (updates smoothly via CADisplayLink)
                    ProgressiveStageBadge(
                        progress: progress,
                        fillMode: activeFillMode,
                        colorStyle: colorStyle
                    )

                    // Interactive controls card
                    VStack(spacing: 15) {
                        HStack(spacing: 10) {
                            Button {
                                if isPlaying {
                                    pausePlayback()
                                } else {
                                    startPlayback(fromBeginning: progress >= 0.99)
                                }
                            } label: {
                                Label(
                                    isPlaying ? "暂停" : (progress >= 0.99 ? "重播" : "播放"),
                                    systemImage: isPlaying ? "pause.fill" : (progress >= 0.99 ? "arrow.counterclockwise" : "play.fill")
                                )
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(isDarkMode ? Color(red: 0.09, green: 0.08, blue: 0.16) : Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(accentTint)

                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("选图", systemImage: "photo.on.rectangle")
                                    .font(.system(size: 15, weight: .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(.bordered)
                            .tint(accentTint)
                        }

                        // Animatable progress scrubber (smooth 120Hz via withAnimation + instant finger drag)
                        AnimatableProgressScrubber(
                            progress: progress,
                            accentColor: accentTint,
                            onScrub: { newValue in
                                setProgressImmediately(newValue)
                            }
                        )

                        // Color stage preset + backdrop selector
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("色彩阶段")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker("色彩阶段", selection: $colorStyle) {
                                    ForEach(ProgressiveColorStyle.allCases) { style in
                                        Text(style.displayName).tag(style)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .onChange(of: colorStyle) { _, newStyle in
                                    duration = (newStyle == .colorOnly) ? 1.0 : 4.5
                                    startPlayback(fromBeginning: true)
                                }
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("底色模式")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker("底色模式", selection: $backdropPreset) {
                                    ForEach(BackdropPreset.allCases) { preset in
                                        Text(preset.rawValue).tag(preset)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .onChange(of: backdropPreset) { _, _ in
                                    startPlayback(fromBeginning: true)
                                }
                            }
                        }

                        // Reveal mode segmented picker
                        VStack(alignment: .leading, spacing: 6) {
                            Text("还原方式")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                            Picker("还原方式", selection: $revealKind) {
                                ForEach(RevealKind.allCases) { kind in
                                    Text(kind.rawValue).tag(kind)
                                }
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: revealKind) { _, _ in
                                startPlayback(fromBeginning: true)
                            }
                        }

                        // Scan-specific controls (direction + scanline toggle)
                        if revealKind == .scan {
                            VStack(alignment: .leading, spacing: 10) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("扫描方向")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    Picker("扫描方向", selection: $scanDirection) {
                                        ForEach(ProgressiveScanDirection.allCases) { dir in
                                            Text(dir.displayName).tag(dir)
                                        }
                                    }
                                    .pickerStyle(.segmented)
                                    .onChange(of: scanDirection) { _, _ in
                                        startPlayback(fromBeginning: true)
                                    }
                                }

                                Toggle("显示扫描高光线", isOn: $showScanline)
                                    .font(.system(size: 13, weight: .medium))
                                    .tint(accentTint)
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        // Pixel density slider
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("像素密度")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.1fx", densityScale))
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            }
                            Slider(value: $densityScale, in: 0.6...1.6)
                                .tint(accentTint)
                        }

                        // Duration picker
                        HStack(spacing: 12) {
                            Text("时长")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                                .fixedSize()
                            Picker("时长", selection: $duration) {
                                Text("1.0s").tag(1.0)
                                Text("2.5s").tag(2.5)
                                Text("4.5s").tag(4.5)
                                Text("7.0s").tag(7.0)
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(cardFill)
                            .shadow(
                                color: (isDarkMode ? Color.black : AstralTheme.lightAccent)
                                    .opacity(isDarkMode ? 0.35 : 0.08),
                                radius: 14,
                                y: 5
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(
                                isDarkMode
                                    ? AstralTheme.darkAccent.opacity(0.14)
                                    : AstralTheme.lightAccent.opacity(0.08),
                                lineWidth: 1
                            )
                    )
                    .animation(.snappy(duration: 0.25), value: revealKind)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .background(
                LinearGradient(
                    colors: isDarkMode
                        ? [AstralTheme.darkPageTop, AstralTheme.darkPageBottom]
                        : [AstralTheme.lightPageTop, AstralTheme.lightPageBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            )
            .navigationTitle("像素渐进还原")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        overrideColorScheme = isDarkMode ? .light : .dark
                        startPlayback(fromBeginning: true)
                    } label: {
                        Image(systemName: isDarkMode ? "sun.max.fill" : "moon.stars.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(accentTint)
                    }
                    .accessibilityLabel(isDarkMode ? "切换到浅色模式" : "切换到深色模式")
                }
            }
        }
        .preferredColorScheme(overrideColorScheme)
        .onAppear {
            startPlayback(fromBeginning: true)
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    customImage = uiImage
                    let mb = max(0.1, Double(data.count) / 1_000_000.0)
                    let pxW = Int(uiImage.size.width * uiImage.scale)
                    let pxH = Int(uiImage.size.height * uiImage.scale)
                    metadata = ProgressiveUploadMetadata(
                        fileName: "selected-photo.jpg",
                        totalMegabytes: mb,
                        pixelDimensions: "\(pxW) × \(pxH)",
                        transferSpeedMBps: 2.6
                    )
                    startPlayback(fromBeginning: true)
                }
            }
        }
    }

    @ViewBuilder
    private var artworkFrame: some View {
        ZStack {
            // Soft astral nebula backdrop in "星雾底" mode; omitted in "透明底" mode so
            // transparent RGBA silhouettes materialize directly over the card surface.
            if backdropPreset == .adaptive {
                AstralCanvasBackdrop(isDarkMode: isDarkMode)
            }

            if let customImage {
                Image(uiImage: customImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Image("DemoArtwork")
                    .resizable()
                    .scaledToFit()
                    .padding(6)
            }
        }
        .aspectRatio(1.06, contentMode: .fit)
        .clipped()
    }

    // MARK: - Native `withAnimation` Playback Control (Zero Polling Tasks)

    private func startPlayback(fromBeginning: Bool) {
        let token = UUID()
        playbackToken = token

        if fromBeginning && progress > 0.0001 {
            var resetTx = Transaction()
            resetTx.disablesAnimations = true
            withTransaction(resetTx) {
                progress = 0.0
            }
            isPlaying = true
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20)) {
                guard playbackToken == token else { return }
                launchLinearAnimation(from: 0.0, token: token)
            }
        } else {
            let start = fromBeginning ? 0.0 : min(max(progress, 0.0), 0.999)
            launchLinearAnimation(from: start, token: token)
        }
    }

    private func launchLinearAnimation(from start: Double, token: UUID) {
        let remaining = max(duration * (1.0 - start), 0.05)
        runStartDate = Date()
        runStartProgress = start
        runDuration = remaining
        isPlaying = true

        withAnimation(.linear(duration: remaining), completionCriteria: .logicallyComplete) {
            progress = 1.0
        } completion: {
            guard playbackToken == token else { return }
            isPlaying = false
            runStartDate = nil
        }
    }

    private func pausePlayback() {
        let frozenProgress: Double
        if let startDate = runStartDate, runDuration > 0 {
            let elapsed = Date().timeIntervalSince(startDate)
            let fraction = min(max(elapsed / runDuration, 0.0), 1.0)
            frozenProgress = runStartProgress + (1.0 - runStartProgress) * fraction
        } else {
            frozenProgress = progress
        }
        setProgressImmediately(frozenProgress)
    }

    private func setProgressImmediately(_ value: Double) {
        playbackToken = UUID()
        isPlaying = false
        runStartDate = nil

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            progress = min(max(value, 0.0), 1.0)
        }
    }
}

// MARK: - Soft Astral Canvas Backdrop (Echoes IMG_7730.PNG's Rose-Lilac & Periwinkle Glow)

private struct AstralCanvasBackdrop: View {
    let isDarkMode: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: isDarkMode
                    ? [
                        Color(red: 0.11, green: 0.09, blue: 0.20),
                        Color(red: 0.08, green: 0.07, blue: 0.15),
                        Color(red: 0.12, green: 0.10, blue: 0.22),
                    ]
                    : [
                        Color(red: 0.988, green: 0.968, blue: 0.996),
                        Color(red: 0.960, green: 0.955, blue: 0.995),
                        Color(red: 0.945, green: 0.952, blue: 0.992),
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Nebula rose-pink glow (upper-left)
            RadialGradient(
                colors: [
                    Color(red: 0.94, green: 0.66, blue: 0.85).opacity(isDarkMode ? 0.22 : 0.28),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.22, y: 0.28),
                startRadius: 10,
                endRadius: 210
            )

            // Periwinkle-violet starlight glow (lower-right)
            RadialGradient(
                colors: [
                    Color(red: 0.56, green: 0.62, blue: 0.98).opacity(isDarkMode ? 0.20 : 0.20),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.80, y: 0.72),
                startRadius: 10,
                endRadius: 210
            )
        }
    }
}

// MARK: - Leaf `Animatable` Views (Zero Parent Body Re-evaluation)

private struct ProgressiveStageBadge: View, @preconcurrency Animatable {
    @Environment(\.colorScheme) private var colorScheme

    var progress: Double
    let fillMode: ProgressiveFillMode
    let colorStyle: ProgressiveColorStyle

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var label: String {
        let clamped = min(max(progress, 0.0), 1.0)
        let pct = Int((clamped * 100).rounded())

        if case let .scan(direction, _) = fillMode {
            let prefix = "\(fillMode.displayName)(\(direction.displayName))"
            if clamped >= 0.999 { return "\(prefix) · 原图还原完成" }
            let totalPasses = (colorStyle == .colorOnly) ? 3 : 5
            let pass = min(Int(floor(clamped * Double(totalPasses))) + 1, totalPasses)
            return "\(prefix) · 第 \(pass)/\(totalPasses) 遍扫描 (\(pct)%)"
        }

        let prefix = "\(fillMode.displayName) · \(colorStyle.displayName)"
        if clamped >= 0.999 { return "\(prefix) · 原图完成" }

        if colorStyle == .colorOnly {
            switch Int(floor(clamped * 4.0)) {
            case 0: return "\(prefix) · 粗彩块浮现 (\(pct)%)"
            case 1: return "\(prefix) · 中等彩块细化 (\(pct)%)"
            case 2: return "\(prefix) · 精细像素填充 (\(pct)%)"
            default: return "\(prefix) · 融合原图 (\(pct)%)"
            }
        }

        switch Int(floor(clamped * 6.0)) {
        case 0: return "\(prefix) · 像素点浮现 (\(pct)%)"
        case 1: return "\(prefix) · 加密点阵 (\(pct)%)"
        case 2: return "\(prefix) · 灰度层次填充 (\(pct)%)"
        case 3: return "\(prefix) · 色彩像素填充 (\(pct)%)"
        case 4: return "\(prefix) · 高密度细节 (\(pct)%)"
        default: return "\(prefix) · 融合原图 (\(pct)%)"
        }
    }

    var body: some View {
        let isDark = (colorScheme == .dark)
        Text(label)
            .font(.system(size: 13, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(
                isDark
                    ? Color(red: 0.85, green: 0.82, blue: 0.98)
                    : Color(red: 0.31, green: 0.27, blue: 0.54)
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isDark ? AstralTheme.darkCardFill : AstralTheme.lightCardFill.opacity(0.95))
                    .shadow(
                        color: (isDark ? Color.black : AstralTheme.lightAccent).opacity(isDark ? 0.28 : 0.08),
                        radius: 6,
                        y: 2
                    )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isDark
                            ? AstralTheme.darkAccent.opacity(0.18)
                            : AstralTheme.lightAccent.opacity(0.12),
                        lineWidth: 0.75
                    )
            )
    }
}

private struct AnimatableProgressScrubber: View, @preconcurrency Animatable {
    @Environment(\.colorScheme) private var colorScheme

    var progress: Double
    let accentColor: Color
    let onScrub: (Double) -> Void

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var clamped: Double {
        min(max(progress, 0.0), 1.0)
    }

    var body: some View {
        let trackFill = colorScheme == .dark
            ? AstralTheme.darkProgressEmpty
            : AstralTheme.lightProgressEmpty

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("还原进度")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((clamped * 100).rounded()))%")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(accentColor)
            }

            GeometryReader { geo in
                let thumbSize: CGFloat = 24
                let trackWidth = max(geo.size.width - thumbSize, 1)
                let fillWidth = trackWidth * clamped

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(trackFill)
                        .frame(height: 5)
                        .padding(.horizontal, thumbSize * 0.5)

                    Capsule()
                        .fill(accentColor)
                        .frame(width: fillWidth + thumbSize * 0.5, height: 5)
                        .padding(.leading, thumbSize * 0.5)

                    Circle()
                        .fill(Color.white)
                        .frame(width: thumbSize, height: thumbSize)
                        .shadow(color: accentColor.opacity(0.28), radius: 4, y: 1)
                        .overlay(
                            Circle()
                                .strokeBorder(accentColor.opacity(0.20), lineWidth: 0.75)
                        )
                        .offset(x: fillWidth)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = (value.location.x - thumbSize * 0.5) / trackWidth
                            onScrub(min(max(ratio, 0.0), 1.0))
                        }
                )
            }
            .frame(height: 28)
        }
    }
}
