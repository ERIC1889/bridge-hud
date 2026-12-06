import Testing
import Foundation
@testable import HUDCore

@Suite struct EditRequestTests {
    @Test func aGoodMessageBecomesARequest() {
        let r = EditRequest(message: ["type": "carryon.edit", "x": 64.5, "y": 600, "w": 500, "h": 30, "fontPx": 27.2])
        #expect(r == EditRequest(rect: CGRect(x: 64.5, y: 600, width: 500, height: 30), fontPx: 27.2))
    }
    @Test func missingOrWildNumbersAreRefused() {
        #expect(EditRequest(message: ["x": 1, "y": 2, "w": 500, "h": 30]) == nil)
        #expect(EditRequest(message: ["x": 1, "y": 2, "w": 5, "h": 30, "fontPx": 20]) == nil)
        #expect(EditRequest(message: ["x": 1, "y": 2, "w": 500, "h": 1300, "fontPx": 20]) == nil)
        #expect(EditRequest(message: ["x": 1, "y": 2, "w": 500, "h": 30, "fontPx": 500]) == nil)
        #expect(EditRequest(message: ["x": Double.nan, "y": 2, "w": 500, "h": 30, "fontPx": 20]) == nil)
        #expect(EditRequest(message: ["x": "1", "y": 2, "w": 500, "h": 30, "fontPx": 20]) == nil)
    }
    @Test func aLongLineThatWrapsCanStillBeEdited() {
        #expect(EditRequest(message: ["x": 1, "y": 2, "w": 500, "h": 900, "fontPx": 20])?.rect.height == 900)
        #expect(EditRequest(message: ["x": 1, "y": 2, "w": 500, "h": 1200, "fontPx": 20])?.rect.height == 1200)
    }
    @Test func pageCoordinatesBecomeScreenCoordinates() {
        let r = EditRequest(rect: CGRect(x: 64, y: 600, width: 500, height: 30), fontPx: 27)
        #expect(r.screenFrame(panelFrame: CGRect(x: 0, y: 0, width: 1710, height: 1107)) == CGRect(x: 64, y: 477, width: 500, height: 30))
        #expect(r.screenFrame(panelFrame: CGRect(x: -1710, y: 200, width: 1710, height: 1107)) == CGRect(x: -1646, y: 677, width: 500, height: 30))
    }
}
