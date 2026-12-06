import Testing
import CoreGraphics
@testable import HUDCore

@Suite struct CoverageTests {
    let a = CGRect(x: 68, y: 100, width: 300, height: 300), b = CGRect(x: 1230, y: 600, width: 265, height: 265)
    @Test func oneBigWindowCoversEverything() {
        #expect(isHUDCovered(hudRects: [a, b], windowRects: [CGRect(x: 0, y: 39, width: 1710, height: 985)]))
    }
    @Test func eachRectMayBeCoveredByADifferentWindow() {
        let left = CGRect(x: 0, y: 39, width: 855, height: 985), right = CGRect(x: 855, y: 39, width: 855, height: 985)
        #expect(isHUDCovered(hudRects: [a, b], windowRects: [left, right]))
        // Crosses the boundary between the two windows: together they cover it.
        #expect(isHUDCovered(hudRects: [CGRect(x: 800, y: 100, width: 200, height: 100)], windowRects: [left, right]))
    }
    @Test func anythingUncertainCountsAsVisible() {
        #expect(!isHUDCovered(hudRects: [a, b], windowRects: []))
        #expect(!isHUDCovered(hudRects: [], windowRects: [CGRect(x: 0, y: 0, width: 1710, height: 1107)]))
    }

    // The core's text on this screen spans about x 1080–1281.
    let coreText = CGRect(x: 1080, y: 520, width: 201, height: 120)

    @Test func twoWindowsSideBySideCoverWhatCrossesTheirBoundary() {
        let twoThirds = CGRect(x: 0, y: 39, width: 1140, height: 985), oneThird = CGRect(x: 1140, y: 39, width: 570, height: 985)
        #expect(isHUDCovered(hudRects: [a, coreText, b], windowRects: [twoThirds, oneThird]))
    }
    @Test func aGapBetweenTwoWindowsLeavesItVisible() {
        let left = CGRect(x: 0, y: 39, width: 1140, height: 985), right = CGRect(x: 1150, y: 39, width: 560, height: 985)
        #expect(!isHUDCovered(hudRects: [coreText], windowRects: [left, right]))
    }
    @Test func overlappingWindowsCoverTheirUnion() {
        let w1 = CGRect(x: 1000, y: 500, width: 200, height: 100), w2 = CGRect(x: 1150, y: 450, width: 200, height: 250),
            w3 = CGRect(x: 1050, y: 590, width: 120, height: 60)
        #expect(isHUDCovered(hudRects: [coreText], windowRects: [w1, w2, w3]))
        #expect(!isHUDCovered(hudRects: [coreText], windowRects: [w1, w2]))
    }
    @Test func onePointStickingOutLeavesItVisible() {
        let window = CGRect(x: 1080, y: 520, width: 201, height: 119)
        #expect(!isHUDCovered(hudRects: [coreText], windowRects: [window]))
        #expect(!isHUDCovered(hudRects: [coreText], windowRects: [window.offsetBy(dx: 1, dy: 0), window.offsetBy(dx: 0, dy: 1)]))
        #expect(isHUDCovered(hudRects: [coreText], windowRects: [window, window.offsetBy(dx: 0, dy: 1)]))
    }
    @Test func nothingIsKnownUntilThePageHasSaidWhatItPaints() {
        #expect(!isHUDMeasured(hudRects: []))
        #expect(!isHUDMeasured(hudRects: [.zero]))
        #expect(isHUDMeasured(hudRects: [coreText]))
    }
}
