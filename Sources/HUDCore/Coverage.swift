import Foundation
import CoreGraphics

/// True when every HUD rectangle lies completely inside some single window.
/// An empty `hudRects` is never covered: whatever is uncertain counts as visible.
public func isHUDCovered(hudRects: [CGRect], windowRects: [CGRect]) -> Bool {
    guard !hudRects.isEmpty else { return false }
    return hudRects.allSatisfy { hud in windowRects.contains { $0.contains(hud) } }
}
