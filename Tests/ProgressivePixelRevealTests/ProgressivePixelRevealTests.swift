import SwiftUI
import Testing
@testable import ProgressivePixelReveal

@Suite("ProgressivePixelReveal Core API")
struct ProgressivePixelRevealTests {
    @Test("Fill mode shader parameters encode accurately")
    func fillModeEncoding() {
        let dissolve = ProgressiveFillMode.dissolve.shaderParameters
        #expect(dissolve.mode == 0)

        let radial = ProgressiveFillMode.radial.shaderParameters
        #expect(radial.mode == 1)

        let bloom = ProgressiveFillMode.pixelBloom.shaderParameters
        #expect(bloom.mode == 2)

        let defaultScan = ProgressiveFillMode.scan().shaderParameters
        #expect(defaultScan.mode == 3)
        #expect(defaultScan.direction == Double(ProgressiveScanDirection.topToBottom.rawValue))
        #expect(defaultScan.scanlineOpacity == 0.65)

        let customScan = ProgressiveFillMode.scan(
            direction: .leftToRight,
            scanlineOpacity: 0.0
        ).shaderParameters
        #expect(customScan.mode == 3)
        #expect(customScan.direction == Double(ProgressiveScanDirection.leftToRight.rawValue))
        #expect(customScan.scanlineOpacity == 0.0)
    }

    @Test("All scan directions have distinct raw values and labels")
    func scanDirections() {
        let directions = ProgressiveScanDirection.allCases
        #expect(directions.count == 4)
        #expect(Set(directions.map(\.rawValue)).count == 4)
        #expect(directions.allSatisfy { !$0.displayName.isEmpty })
    }

    @Test("Adaptive palette switches cleanly between Light and Dark Mode")
    func adaptivePalette() {
        #expect(ProgressivePalette.adaptive(for: .light) == .lightPaper)
        #expect(ProgressivePalette.adaptive(for: .dark) == .darkStudio)
        #expect(ProgressivePalette.lightPaper != .darkStudio)

        let transparent = ProgressivePalette.transparent()
        #expect(transparent.backdrop == .clear)
    }

    @Test("AnimatableData mirrors progress on modifier and progress bar")
    @MainActor
    func animatableDataSync() {
        var modifier = ProgressivePixelRevealModifier(progress: 0.25)
        #expect(modifier.animatableData == 0.25)
        modifier.animatableData = 0.75
        #expect(modifier.progress == 0.75)

        var bar = DitherProgressBar(progress: 0.1)
        #expect(bar.animatableData == 0.1)
        bar.animatableData = 0.9
        #expect(bar.progress == 0.9)
    }
}
