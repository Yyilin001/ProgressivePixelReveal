import SwiftUI

/// A pixel-grid progress bar with a Bayer-dithered dissolving frontier,
/// adapting automatically to Light & Dark Mode unless explicit colors are provided.
public struct DitherProgressBar: View, @preconcurrency Animatable {
    @Environment(\.colorScheme) private var colorScheme

    public var progress: Double
    public var rows: Int
    public var cellSize: CGFloat
    public var spacing: CGFloat
    public var filledColor: Color?
    public var emptyColor: Color?

    public var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    public init(
        progress: Double,
        rows: Int = 4,
        cellSize: CGFloat = 2.6,
        spacing: CGFloat = 0.9,
        filledColor: Color? = nil,
        emptyColor: Color? = nil
    ) {
        self.progress = progress
        self.rows = max(1, rows)
        self.cellSize = cellSize
        self.spacing = spacing
        self.filledColor = filledColor
        self.emptyColor = emptyColor
    }

    private var totalHeight: CGFloat {
        CGFloat(rows) * cellSize + CGFloat(max(0, rows - 1)) * spacing
    }

    private var resolvedFilledColor: Color {
        if let filledColor { return filledColor }
        return colorScheme == .dark
            ? Color(red: 0.92, green: 0.91, blue: 0.88)
            : Color(red: 0.11, green: 0.106, blue: 0.102)
    }

    private var resolvedEmptyColor: Color {
        if let emptyColor { return emptyColor }
        return colorScheme == .dark
            ? Color(red: 0.20, green: 0.20, blue: 0.22)
            : Color(red: 0.92, green: 0.91, blue: 0.89)
    }

    public var body: some View {
        let clamped = min(max(progress, 0.0), 1.0)
        let activeFilled = resolvedFilledColor
        let activeEmpty = resolvedEmptyColor

        Canvas { context, size in
            let step = cellSize + spacing
            let cols = max(1, Int(floor((size.width + spacing) / step)))
            let yOffset = max(0, (size.height - totalHeight) * 0.5)

            let edgeCols: Double = 8.0
            let head = clamped * Double(cols)

            var filledPath = Path()
            var emptyPath = Path()

            for col in 0..<cols {
                let x = CGFloat(col) * step
                let colCenter = Double(col) + 0.5

                for row in 0..<rows {
                    let y = yOffset + CGFloat(row) * step
                    let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)

                    let isFilled: Bool
                    if clamped >= 0.999 {
                        isFilled = true
                    } else if clamped <= 0.001 {
                        isFilled = false
                    } else {
                        let normalized = (head - colCenter) / edgeCols + 0.5
                        let density = min(max(normalized, 0.0), 1.0)
                        let threshold = Self.bayer4x4(x: col, y: row)
                        isFilled = density > threshold
                    }

                    if isFilled {
                        filledPath.addRect(rect)
                    } else {
                        emptyPath.addRect(rect)
                    }
                }
            }

            context.fill(emptyPath, with: .color(activeEmpty))
            context.fill(filledPath, with: .color(activeFilled))
        }
        .frame(height: totalHeight)
        .accessibilityValue("\(Int((clamped * 100).rounded()))%")
    }

    private static let bayer4x4Table: [Double] = [
        0,  8,  2, 10,
        12, 4, 14,  6,
        3, 11,  1,  9,
        15, 7, 13,  5,
    ].map { ($0 + 0.5) / 16.0 }

    private static func bayer4x4(x: Int, y: Int) -> Double {
        bayer4x4Table[(y & 3) * 4 + (x & 3)]
    }
}
