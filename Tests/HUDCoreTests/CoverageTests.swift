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
        #expect(!isHUDCovered(hudRects: [CGRect(x: 800, y: 100, width: 200, height: 100)], windowRects: [left, right]))
    }
    @Test func anythingUncertainCountsAsVisible() {
        #expect(!isHUDCovered(hudRects: [a, b], windowRects: []))
        #expect(!isHUDCovered(hudRects: [], windowRects: [CGRect(x: 0, y: 0, width: 1710, height: 1107)]))
    }
}
