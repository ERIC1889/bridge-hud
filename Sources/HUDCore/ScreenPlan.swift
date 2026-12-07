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

/// The Mac's own screen, or a monitor connected to it.
public enum DisplayKind: String, Sendable, CaseIterable {
    case builtin, external
}

/// What can be moved to another screen: the widgets (the HUD).
public enum DisplayPart: String, Sendable, CaseIterable {
    case widgets
}

/// The screen of that kind (the first monitor when there are several); nil when there is none.
public func pickScreen(_ screens: [ScreenInfo], kind: DisplayKind) -> ScreenInfo? {
    screens.first { $0.isBuiltin == (kind == .builtin) }
}

/// The HUD is on one screen: the kind it was told (`prefer`), else the Mac's own screen, else a monitor (the lid
/// is closed). Nil when there is no screen.
public func planHUD(screens: [ScreenInfo], prefer: DisplayKind? = nil) -> HUDPlacement? {
    let first: DisplayKind = prefer ?? .builtin
    guard let s = pickScreen(screens, kind: first) ?? pickScreen(screens, kind: first == .builtin ? .external : .builtin) else { return nil }
    return HUDPlacement(
        screenID: s.id,
        frame: s.frame,
        safeTop: s.frame.maxY - s.visibleFrame.maxY,
        safeBottom: s.visibleFrame.minY - s.frame.minY,
        safeLeft: s.visibleFrame.minX - s.frame.minX,
        safeRight: s.frame.maxX - s.visibleFrame.maxX
    )
}
