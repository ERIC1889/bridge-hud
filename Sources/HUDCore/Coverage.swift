import Foundation
import CoreGraphics

/// True when the windows together cover every HUD rectangle completely, even where no single window does.
/// An empty `hudRects` is never covered: whatever is uncertain counts as visible.
public func isHUDCovered(hudRects: [CGRect], windowRects: [CGRect]) -> Bool {
    let painted = hudRects.filter { !$0.isEmpty }
    guard !painted.isEmpty else { return false }
    return painted.allSatisfy { hud in
        // Cut every window out of the rectangle; it is covered when no piece is left.
        var left = [hud]
        for window in windowRects where !left.isEmpty {
            left = left.flatMap { subtract(window, from: $0) }
        }
        return left.isEmpty
    }
}

/// Whether there is anything to compare the windows with: the page has said what it paints. Before that the HUD is
/// taken to be visible (see `isHUDCovered`), which is a guess: good enough to draw, not to send anything out.
public func isHUDMeasured(hudRects: [CGRect]) -> Bool {
    hudRects.contains { !$0.isEmpty }
}

/// The parts of `r` outside `w`: up to four rectangles (above, below, left of and right of `w`).
private func subtract(_ w: CGRect, from r: CGRect) -> [CGRect] {
    let i = r.intersection(w)
    guard !i.isNull, !i.isEmpty else { return [r] }
    return [
        CGRect(x: r.minX, y: r.minY, width: r.width, height: i.minY - r.minY),
        CGRect(x: r.minX, y: i.maxY, width: r.width, height: r.maxY - i.maxY),
        CGRect(x: r.minX, y: i.minY, width: i.minX - r.minX, height: i.height),
        CGRect(x: i.maxX, y: i.minY, width: r.maxX - i.maxX, height: i.height),
    ].filter { $0.width > 0 && $0.height > 0 }
}
