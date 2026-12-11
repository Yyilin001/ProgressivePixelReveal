import SwiftUI

/// Metadata displayed beneath the progressively revealed image.
public struct ProgressiveUploadMetadata: Sendable, Equatable {
    public var fileName: String
    public var totalMegabytes: Double
    public var pixelDimensions: String
    public var transferSpeedMBps: Double

    public init(
        fileName: String = "studio-shoot-04.jpg",
        totalMegabytes: Double = 8.4,
        pixelDimensions: String = "4032 × 2520",
        transferSpeedMBps: Double = 2.4
    ) {
        self.fileName = fileName
        self.totalMegabytes = totalMegabytes
        self.pixelDimensions = pixelDimensions
        self.transferSpeedMBps = transferSpeedMBps
    }
}

/// Studio-style upload preview card combining `progressivePixelReveal`,
/// an `Animatable` status row, and `DitherProgressBar`, with full Light & Dark Mode support.
public struct ProgressiveUploadCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    public let progress: Double
    public let metadata: ProgressiveUploadMetadata
    public let densityScale: Double
    public let fillMode: ProgressiveFillMode
    public let colorStyle: ProgressiveColorStyle
    public let palette: ProgressivePalette?
    public let cardBackgroundColor: Color?
    public let progressFilledColor: Color?
    public let progressEmptyColor: Color?
    public let onReset: (() -> Void)?
    private let imageContent: () -> Content

    public init(
        progress: Double,
        metadata: ProgressiveUploadMetadata = ProgressiveUploadMetadata(),
        densityScale: Double = 1.0,
        fillMode: ProgressiveFillMode = .dissolve,
        colorStyle: ProgressiveColorStyle = .fullSpectrum,
        palette: ProgressivePalette? = nil,
        cardBackgroundColor: Color? = nil,
        progressFilledColor: Color? = nil,
        progressEmptyColor: Color? = nil,
        onReset: (() -> Void)? = nil,
        @ViewBuilder imageContent: @escaping () -> Content
    ) {
        self.progress = progress
        self.metadata = metadata
        self.densityScale = densityScale
        self.fillMode = fillMode
        self.colorStyle = colorStyle
        self.palette = palette
        self.cardBackgroundColor = cardBackgroundColor
        self.progressFilledColor = progressFilledColor
        self.progressEmptyColor = progressEmptyColor
        self.onReset = onReset
        self.imageContent = imageContent
    }

    private var clampedProgress: Double {
        min(max(progress, 0.0), 1.0)
    }

    private var cardBackground: Color {
        if let cardBackgroundColor { return cardBackgroundColor }
        return colorScheme == .dark
            ? Color(red: 0.125, green: 0.125, blue: 0.135)
            : Color.white
    }

    private var cardBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.06)
    }

    private var imageBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.06)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Progressive pixel-reveal image frame (Animatable Metal shader)
            imageContent()
                .progressivePixelReveal(
                    progress: clampedProgress,
                    densityScale: densityScale,
                    fillMode: fillMode,
                    colorStyle: colorStyle,
                    palette: palette
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(imageBorder, lineWidth: 0.5)
                )

            // Animatable file info row (interpolates smoothly with `withAnimation`)
            ProgressiveUploadStatusRow(
                progress: clampedProgress,
                metadata: metadata,
                onReset: onReset
            )
            .padding(.horizontal, 4)

            // Matching pixel-grid dithered progress bar (Animatable Canvas)
            DitherProgressBar(
                progress: clampedProgress,
                filledColor: progressFilledColor,
                emptyColor: progressEmptyColor
            )
            .padding(.horizontal, 4)
            .padding(.bottom, 2)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(cardBackground)
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08),
                    radius: 22,
                    x: 0,
                    y: 12
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.03),
                    radius: 4,
                    x: 0,
                    y: 1
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: 1)
        )
    }
}

/// Leaf `Animatable` status row so `withAnimation { progress = 1.0 }` updates
/// transferred MB, remaining seconds, and the completion state smoothly in lockstep.
private struct ProgressiveUploadStatusRow: View, @preconcurrency Animatable {
    @Environment(\.colorScheme) private var colorScheme

    var progress: Double
    let metadata: ProgressiveUploadMetadata
    let onReset: (() -> Void)?

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var clampedProgress: Double {
        min(max(progress, 0.0), 1.0)
    }

    private var isComplete: Bool {
        clampedProgress >= 0.999
    }

    private var uploadedMB: Double {
        metadata.totalMegabytes * clampedProgress
    }

    private var remainingSeconds: Int {
        let remainingMB = max(0, metadata.totalMegabytes - uploadedMB)
        let speed = max(metadata.transferSpeedMBps, 0.1)
        return max(1, Int(ceil(remainingMB / speed)))
    }

    private var titleColor: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.93, blue: 0.91)
            : Color(red: 0.12, green: 0.12, blue: 0.11)
    }

    private var secondaryColor: Color {
        colorScheme == .dark
            ? Color(red: 0.62, green: 0.61, blue: 0.59)
            : Color(red: 0.46, green: 0.45, blue: 0.43)
    }

    private var resetButtonFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color(red: 0.94, green: 0.93, blue: 0.91)
    }

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                Text(metadata.fileName)
                    .font(.system(size: 16, weight: .medium, design: .monospaced))
                    .foregroundStyle(titleColor)

                if isComplete {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .semibold))
                        Text(
                            "Uploaded · \(metadata.totalMegabytes, specifier: "%.1f") MB · \(metadata.pixelDimensions)"
                        )
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(secondaryColor)
                } else {
                    Text(
                        "\(uploadedMB, specifier: "%.1f") of \(metadata.totalMegabytes, specifier: "%.1f") MB"
                    )
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(secondaryColor)
                }
            }

            Spacer(minLength: 12)

            if isComplete, let onReset {
                Button(action: onReset) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(titleColor.opacity(0.75))
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(resetButtonFill)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset preview")
            } else if !isComplete {
                Text(
                    "\(metadata.transferSpeedMBps, specifier: "%.1f") MB/s · \(remainingSeconds) s left"
                )
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(secondaryColor)
            }
        }
    }
}
