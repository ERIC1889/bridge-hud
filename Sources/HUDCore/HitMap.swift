import Foundation
import CoreGraphics

/// Regions of the HUD page that accept clicks, in web coordinates (top-left origin, pt).
public struct HitMap: Equatable, Sendable {
    public var rects: [CGRect]
    public static let slop: CGFloat = 3

    public init(rects: [CGRect]) { self.rects = rects }

    public func contains(webPoint p: CGPoint) -> Bool {
        rects.contains { $0.insetBy(dx: -Self.slop, dy: -Self.slop).contains(p) }
    }

    /// Converts an AppKit screen point (bottom-left origin) to a web point of the panel.
    public static func webPoint(fromScreen p: CGPoint, panelFrame: CGRect) -> CGPoint {
        CGPoint(x: p.x - panelFrame.minX, y: panelFrame.maxY - p.y)
    }
}
