import Foundation
import CoreGraphics

public struct ScreenInfo: Equatable, Sendable {
    public var id: UInt32
    public var isBuiltin: Bool
    public var frame: CGRect
    public var visibleFrame: CGRect

    public init(id: UInt32, isBuiltin: Bool, frame: CGRect, visibleFrame: CGRect) {
        self.id = id
        self.isBuiltin = isBuiltin
        self.frame = frame
        self.visibleFrame = visibleFrame
    }
}

public struct HUDPlacement: Equatable, Sendable {
    public var screenID: UInt32
    public var frame: CGRect
    public var safeTop: CGFloat
    public var safeBottom: CGFloat
    public var safeLeft: CGFloat
    public var safeRight: CGFloat

    public init(screenID: UInt32, frame: CGRect, safeTop: CGFloat, safeBottom: CGFloat,
                safeLeft: CGFloat, safeRight: CGFloat) {
        self.screenID = screenID
        self.frame = frame
        self.safeTop = safeTop
        self.safeBottom = safeBottom
        self.safeLeft = safeLeft
        self.safeRight = safeRight
    }
}

/// The HUD lives on the built-in display only; without one there is no HUD.
public func planHUD(screens: [ScreenInfo]) -> HUDPlacement? {
    guard let s = screens.first(where: { $0.isBuiltin }) else { return nil }
    return HUDPlacement(
        screenID: s.id,
        frame: s.frame,
        safeTop: s.frame.maxY - s.visibleFrame.maxY,
        safeBottom: s.visibleFrame.minY - s.frame.minY,
        safeLeft: s.visibleFrame.minX - s.frame.minX,
        safeRight: s.frame.maxX - s.visibleFrame.maxX
    )
}
