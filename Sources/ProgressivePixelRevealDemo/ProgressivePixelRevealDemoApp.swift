import AppKit
import ProgressivePixelReveal
import SwiftUI
import UniformTypeIdentifiers

@main
struct ProgressivePixelRevealDemoApp: App {
    init() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--render-preview"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            let customImagePath: String? = (idx + 2 < args.count) ? args[idx + 2] : nil
            PreviewSnapshotRenderer.renderAll(to: outputDir, customImagePath: customImagePath)
            exit(0)
        }
    }

    var body: some Scene {
        WindowGroup("Progressive Pixel Reveal") {
            DemoContentView()
                .frame(minWidth: 620, minHeight: 620)
        }
        .windowResizability(.contentSize)
    }
}

// MARK: - Interactive Demo View

struct DemoContentView: View {
    private enum RevealKind: String, CaseIterable, Identifiable {
        case dissolve = "散点填充"
        case radial = "中心扩散"
        case pixelBloom = "点阵生长"
        case scan = "扫描还原"

        var id: String { rawValue }
    }

    @State private var isDarkMode: Bool = false
    @State private var progress: Double = 0.0
    @State private var isPlaying: Bool = false
    @State private var duration: Double = 4.5
    @State private var densityScale: Double = 1.0
    @State private var revealKind: RevealKind = .dissolve
    @State private var colorStyle: ProgressiveColorStyle = .fullSpectrum
    @State private var useTransparentBackdrop: Bool = false
    @State private var scanDirection: ProgressiveScanDirection = .topToBottom
    @State private var showScanline: Bool = true
    @State private var loadedImage: NSImage?

    private var activePalette: ProgressivePalette {
        let light = ProgressivePalette(
            ink: Color(red: 0.173, green: 0.157, blue: 0.310),
            backdrop: Color(red: 0.957, green: 0.945, blue: 0.984)
        )
        let dark = ProgressivePalette(
            ink: Color(red: 0.616, green: 0.573, blue: 0.824),
            backdrop: Color(red: 0.078, green: 0.071, blue: 0.137)
        )
        if useTransparentBackdrop {
            return .transparent(ink: isDarkMode ? dark.ink : light.ink)
        }
        return isDarkMode ? dark : light
    }

    private var defaultArtworkImage: NSImage? {
        guard let url = Bundle.module.url(forResource: "IMG_7730", withExtension: "PNG") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }

    private var activeFillMode: ProgressiveFillMode {
        switch revealKind {
        case .dissolve: return .dissolve
        case .radial: return .radial
        case .pixelBloom: return .pixelBloom
        case .scan:
            return .scan(
                direction: scanDirection,
                scanlineOpacity: showScanline ? 0.65 : 0.0
            )
        }
    }
    @State private var metadata = ProgressiveUploadMetadata(
        fileName: "IMG_7730.PNG",
        totalMegabytes: 9.1,
        pixelDimensions: "2840 × 2712",
        transferSpeedMBps: 2.6
    )
    @State private var isDropTargeted: Bool = false
    @State private var playbackToken = UUID()
    @State private var runStartDate: Date?
    @State private var runStartProgress: Double = 0.0
    @State private var runDuration: Double = 4.5

    var body: some View {
        VStack(spacing: 24) {
            // Main studio card
            ProgressiveUploadCard(
                progress: progress,
                metadata: metadata,
                densityScale: densityScale,
                fillMode: activeFillMode,
                colorStyle: colorStyle,
                palette: activePalette,
                cardBackgroundColor: isDarkMode
                    ? Color(red: 0.106, green: 0.098, blue: 0.169)
                    : Color(red: 0.996, green: 0.992, blue: 1.000),
                progressFilledColor: isDarkMode
                    ? Color(red: 0.725, green: 0.663, blue: 0.988)
                    : Color(red: 0.306, green: 0.263, blue: 0.569),
                progressEmptyColor: isDarkMode
                    ? Color(red: 0.184, green: 0.169, blue: 0.286)
                    : Color(red: 0.910, green: 0.894, blue: 0.953),
                onReset: {
                    setProgressImmediately(0.0)
                }
            ) {
                ZStack {
                    if !useTransparentBackdrop {
                        LinearGradient(
                            colors: isDarkMode
                                ? [Color(red: 0.11, green: 0.09, blue: 0.20), Color(red: 0.08, green: 0.07, blue: 0.15)]
                                : [Color(red: 0.988, green: 0.968, blue: 0.996), Color(red: 0.945, green: 0.952, blue: 0.992)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                    if let loadedImage {
                        Image(nsImage: loadedImage)
                            .resizable()
                            .scaledToFill()
                    } else if let artwork = defaultArtworkImage {
                        Image(nsImage: artwork)
                            .resizable()
                            .scaledToFit()
                            .padding(8)
                    } else {
                        StudioStillLifeArtwork()
                    }
                }
                .frame(width: 440, height: 416)
                .clipped()
            }
            .frame(width: 472)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.clear,
                        style: StrokeStyle(lineWidth: 2, dash: [6, 4])
                    )
            )
            .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted, perform: handleDrop)

            // Controls panel
            VStack(spacing: 14) {
                HStack {
                    Button {
                        if isPlaying {
                            pausePlayback()
                        } else {
                            startPlayback(fromBeginning: progress >= 0.99)
                        }
                    } label: {
                        Label(
                            isPlaying ? "Pause" : (progress >= 0.99 ? "Replay" : "Play"),
                            systemImage: isPlaying ? "pause.fill" : (progress >= 0.99 ? "arrow.counterclockwise" : "play.fill")
                        )
                        .frame(minWidth: 84)
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Choose Image…") {
                        pickImageFromFinder()
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    MacStageLabel(progress: progress, fillMode: activeFillMode)
                }

                // Animatable progress scrubber (native withAnimation + drag)
                MacAnimatableScrubber(
                    progress: progress,
                    onScrub: { newValue in
                        setProgressImmediately(newValue)
                    }
                )

                // Color style + dark mode + transparent backdrop
                HStack(spacing: 12) {
                    Picker("", selection: $colorStyle) {
                        ForEach(ProgressiveColorStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                    .onChange(of: colorStyle) { _, newStyle in
                        duration = (newStyle == .colorOnly) ? 1.0 : 4.5
                        startPlayback(fromBeginning: true)
                    }

                    Toggle("透明底", isOn: $useTransparentBackdrop)
                        .font(.system(size: 12, weight: .medium))
                        .toggleStyle(.switch)
                        .controlSize(.mini)

                    Spacer()

                    Toggle("深色模式", isOn: $isDarkMode)
                        .font(.system(size: 12, weight: .medium))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }

                // Fill mode + density + duration
                HStack(spacing: 12) {
                    Picker("", selection: $revealKind) {
                        ForEach(RevealKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 268)
                    .onChange(of: revealKind) { _, _ in
                        startPlayback(fromBeginning: true)
                    }

                    HStack(spacing: 6) {
                        Text("密度")
                            .font(.system(size: 12, weight: .medium))
                        Slider(value: $densityScale, in: 0.6...1.6)
                            .frame(width: 72)
                        Text(String(format: "%.1fx", densityScale))
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 30, alignment: .trailing)
                    }

                    Picker("", selection: $duration) {
                        Text("2.5s").tag(2.5)
                        Text("4.5s").tag(4.5)
                        Text("7.0s").tag(7.0)
                    }
                    .labelsHidden()
                    .frame(width: 64)
                }

                if revealKind == .scan {
                    HStack(spacing: 12) {
                        Text("扫描方向")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Picker("", selection: $scanDirection) {
                            ForEach(ProgressiveScanDirection.allCases) { dir in
                                Text(dir.displayName).tag(dir)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: scanDirection) { _, _ in
                            startPlayback(fromBeginning: true)
                        }

                        Toggle("扫描线", isOn: $showScanline)
                            .font(.system(size: 12, weight: .medium))
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }
                }
            }
            .padding(16)
            .frame(width: 512)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.85))
                    .shadow(color: Color.black.opacity(0.04), radius: 8, y: 3)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
            )
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: isDarkMode
                    ? [Color(red: 0.055, green: 0.051, blue: 0.098), Color(red: 0.086, green: 0.075, blue: 0.145)]
                    : [Color(red: 0.969, green: 0.955, blue: 0.988), Color(red: 0.933, green: 0.922, blue: 0.973)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .onAppear {
            startPlayback(fromBeginning: true)
        }
    }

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

    private func pickImageFromFinder() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            loadImage(from: url)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in
                    loadImage(from: url)
                }
            }
            return true
        }
        return false
    }

    @MainActor
    private func loadImage(from url: URL) {
        guard let image = NSImage(contentsOf: url) else { return }
        loadedImage = image
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = (attrs?[.size] as? NSNumber)?.doubleValue ?? 4_200_000
        let rep = image.representations.first
        let dims = rep.map { "\($0.pixelsWide) × \($0.pixelsHigh)" } ?? "\(Int(image.size.width)) × \(Int(image.size.height))"
        metadata = ProgressiveUploadMetadata(
            fileName: url.lastPathComponent,
            totalMegabytes: max(0.1, bytes / 1_000_000.0),
            pixelDimensions: dims,
            transferSpeedMBps: 2.4
        )
        startPlayback(fromBeginning: true)
    }
}

// MARK: - Leaf `Animatable` Controls (macOS)

private struct MacStageLabel: View, @preconcurrency Animatable {
    var progress: Double
    let fillMode: ProgressiveFillMode

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var label: String {
        let clamped = min(max(progress, 0.0), 1.0)
        if clamped >= 0.999 { return "\(fillMode.displayName) · 原图" }
        switch Int(floor(clamped * 6.0)) {
        case 0: return "\(fillMode.displayName) · 像素点浮现"
        case 1: return "\(fillMode.displayName) · 加密点阵"
        case 2: return "\(fillMode.displayName) · 灰度填充"
        case 3: return "\(fillMode.displayName) · 色彩填充"
        case 4: return "\(fillMode.displayName) · 细节填充"
        default: return "\(fillMode.displayName) · 融合原图"
        }
    }

    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
    }
}

private struct MacAnimatableScrubber: View, @preconcurrency Animatable {
    var progress: Double
    let onScrub: (Double) -> Void

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var clamped: Double {
        min(max(progress, 0.0), 1.0)
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("Progress")
                .font(.system(size: 12, weight: .medium))
                .frame(width: 64, alignment: .leading)

            GeometryReader { geo in
                let thumbSize: CGFloat = 16
                let trackWidth = max(geo.size.width - thumbSize, 1)
                let fillWidth = trackWidth * clamped

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.black.opacity(0.12))
                        .frame(height: 4)
                        .padding(.horizontal, thumbSize * 0.5)

                    Capsule()
                        .fill(Color(red: 0.14, green: 0.14, blue: 0.13))
                        .frame(width: fillWidth + thumbSize * 0.5, height: 4)
                        .padding(.leading, thumbSize * 0.5)

                    Circle()
                        .fill(Color.white)
                        .frame(width: thumbSize, height: thumbSize)
                        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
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
            .frame(height: 20)

            Text("\(Int((clamped * 100).rounded()))%")
                .font(.system(size: 12, design: .monospaced))
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
    }
}

// MARK: - Built-in Studio Still-Life Artwork (Zero External Assets Required)

struct StudioStillLifeArtwork: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                // Warm beige studio backdrop with soft studio gradient
                LinearGradient(
                    colors: [
                        Color(red: 0.87, green: 0.81, blue: 0.74),
                        Color(red: 0.75, green: 0.67, blue: 0.58),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Floor plane
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.81, green: 0.74, blue: 0.66),
                                Color(red: 0.73, green: 0.65, blue: 0.56),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: h * 0.25)
                    .frame(maxHeight: .infinity, alignment: .bottom)

                // Soft shadows cast rightwards
                Ellipse()
                    .fill(Color(red: 0.35, green: 0.28, blue: 0.22).opacity(0.35))
                    .frame(width: w * 0.28, height: h * 0.08)
                    .blur(radius: 10)
                    .position(x: w * 0.45, y: h * 0.88)

                Ellipse()
                    .fill(Color(red: 0.22, green: 0.18, blue: 0.14).opacity(0.45))
                    .frame(width: w * 0.20, height: h * 0.07)
                    .blur(radius: 7)
                    .position(x: w * 0.73, y: h * 0.85)

                // Twigs emerging from vase
                Path { path in
                    path.move(to: CGPoint(x: w * 0.31, y: h * 0.19))
                    path.addQuadCurve(
                        to: CGPoint(x: w * 0.22, y: -h * 0.02),
                        control: CGPoint(x: w * 0.28, y: h * 0.07)
                    )
                    path.move(to: CGPoint(x: w * 0.325, y: h * 0.19))
                    path.addQuadCurve(
                        to: CGPoint(x: w * 0.38, y: -h * 0.02),
                        control: CGPoint(x: w * 0.35, y: h * 0.08)
                    )
                }
                .stroke(Color(red: 0.28, green: 0.24, blue: 0.18), lineWidth: 2.2)

                // Terracotta ceramic vase
                VaseShape()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.83, green: 0.49, blue: 0.30),
                                Color(red: 0.68, green: 0.34, blue: 0.19),
                                Color(red: 0.48, green: 0.22, blue: 0.12),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w * 0.17, height: h * 0.41)
                    .position(x: w * 0.315, y: h * 0.39)

                // White minimalist plinth (top face + front face)
                Path { path in
                    path.move(to: CGPoint(x: w * 0.17, y: h * 0.57))
                    path.addLine(to: CGPoint(x: w * 0.205, y: h * 0.515))
                    path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.515))
                    path.addLine(to: CGPoint(x: w * 0.47, y: h * 0.57))
                    path.closeSubpath()
                }
                .fill(Color(red: 0.96, green: 0.95, blue: 0.93))

                Path { path in
                    path.move(to: CGPoint(x: w * 0.47, y: h * 0.57))
                    path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.515))
                    path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.83))
                    path.addLine(to: CGPoint(x: w * 0.47, y: h * 0.89))
                    path.closeSubpath()
                }
                .fill(Color(red: 0.84, green: 0.82, blue: 0.79))

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.95, green: 0.94, blue: 0.92),
                                Color(red: 0.89, green: 0.87, blue: 0.84),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: w * 0.30, height: h * 0.32)
                    .position(x: w * 0.32, y: h * 0.73)

                // Dark glossy forest-slate sphere
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.34, green: 0.42, blue: 0.40),
                                Color(red: 0.16, green: 0.22, blue: 0.20),
                                Color(red: 0.07, green: 0.09, blue: 0.09),
                            ],
                            center: UnitPoint(x: 0.35, y: 0.30),
                            startRadius: 2,
                            endRadius: w * 0.085
                        )
                    )
                    .frame(width: w * 0.135, height: w * 0.135)
                    .position(x: w * 0.70, y: h * 0.76)
            }
        }
    }
}

struct VaseShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        // Rim & neck
        p.move(to: CGPoint(x: w * 0.34, y: 0))
        p.addLine(to: CGPoint(x: w * 0.66, y: 0))
        p.addCurve(
            to: CGPoint(x: w * 0.98, y: h * 0.58),
            control1: CGPoint(x: w * 0.62, y: h * 0.18),
            control2: CGPoint(x: w * 0.98, y: h * 0.28)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.72, y: h),
            control1: CGPoint(x: w * 0.98, y: h * 0.82),
            control2: CGPoint(x: w * 0.84, y: h * 0.96)
        )
        p.addLine(to: CGPoint(x: w * 0.28, y: h))
        p.addCurve(
            to: CGPoint(x: w * 0.02, y: h * 0.58),
            control1: CGPoint(x: w * 0.16, y: h * 0.96),
            control2: CGPoint(x: w * 0.02, y: h * 0.82)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.34, y: 0),
            control1: CGPoint(x: w * 0.02, y: h * 0.28),
            control2: CGPoint(x: w * 0.38, y: h * 0.18)
        )
        p.closeSubpath()
        return p
    }
}

// MARK: - Headless Preview Renderer (for automated visual verification)

@MainActor
enum PreviewSnapshotRenderer {
    static func renderAll(to outputDir: String, customImagePath: String?) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        let customImage = customImagePath.flatMap { NSImage(contentsOfFile: $0) }
        let stages: [(String, Double)] = [
            ("pass1_mono", 0.09),
            ("pass2_gray", 0.29),
            ("pass3_color", 0.49),
            ("pass4_rgb", 0.69),
            ("pass5_final", 0.89),
            ("complete", 1.00),
        ]

        for (name, progress) in stages {
            let card = ProgressiveUploadCard(progress: progress) {
                Group {
                    if let customImage {
                        Image(nsImage: customImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        StudioStillLifeArtwork()
                    }
                }
                .frame(width: 480, height: 300)
                .clipped()
            }
            .frame(width: 512)
            .padding(32)
            .background(Color(red: 0.955, green: 0.949, blue: 0.937))

            let renderer = ImageRenderer(content: card)
            renderer.scale = 2.0
            if let cgImage = renderer.cgImage {
                let rep = NSBitmapImageRep(cgImage: cgImage)
                if let png = rep.representation(using: .png, properties: [:]) {
                    let path = (outputDir as NSString).appendingPathComponent("\(name).png")
                    try? png.write(to: URL(fileURLWithPath: path))
                }
            }
        }
    }
}
