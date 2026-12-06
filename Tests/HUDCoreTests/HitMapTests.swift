import Testing
import Foundation
@testable import HUDCore

@Suite struct HitMapTests {
    let map = HitMap(rects: [CGRect(x: 440, y: 96, width: 594, height: 300)])
    @Test func insideEdgeAndSlop() {
        #expect(map.contains(webPoint: CGPoint(x: 440, y: 96)))
        #expect(map.contains(webPoint: CGPoint(x: 437, y: 93)))
        #expect(!map.contains(webPoint: CGPoint(x: 436, y: 96)))
        #expect(!HitMap(rects: []).contains(webPoint: CGPoint(x: 500, y: 200)))
    }
    @Test func screenPointBecomesTopLeftWebPoint() {
        let p = HitMap.webPoint(fromScreen: CGPoint(x: 500, y: 1000), panelFrame: CGRect(x: 0, y: 0, width: 1710, height: 1107))
        #expect(p == CGPoint(x: 500, y: 107))
    }
}
