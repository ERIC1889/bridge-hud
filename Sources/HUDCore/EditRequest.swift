import Foundation
import CoreGraphics

/// A press on the carry-on line: where the line is and how large its letters are, so the edit field can sit on it.
public struct EditRequest: Equatable, Sendable {
    /// The line, in page coordinates (top-left origin, y grows downwards, pt).
    public var rect: CGRect
    public var fontPx: Double

    public init(rect: CGRect, fontPx: Double) {
        self.rect = rect
        self.fontPx = fontPx
    }

    /// nil unless x, y, w, h and fontPx are finite numbers with w in 20...4000, h in 8...1200, fontPx in 8...200.
    /// A long line wraps on the page, so its rectangle can be many lines tall and must still open the field.
    public init?(message: [String: Any]) {
        func number(_ key: String) -> Double? {
            guard let n = message[key] as? NSNumber, n !== kCFBooleanTrue, n !== kCFBooleanFalse,
                  n.doubleValue.isFinite else { return nil }
            return n.doubleValue
        }
        guard let x = number("x"), let y = number("y"), let w = number("w"), let h = number("h"),
              let fontPx = number("fontPx"),
              (20...4000).contains(w), (8...1200).contains(h), (8...200).contains(fontPx) else { return nil }
        self.init(rect: CGRect(x: x, y: y, width: w, height: h), fontPx: fontPx)
    }

    /// The same rectangle on the screen (y grows upwards), for a page that fills `panelFrame`.
    public func screenFrame(panelFrame: CGRect) -> CGRect {
        CGRect(x: panelFrame.minX + rect.minX, y: panelFrame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
}
