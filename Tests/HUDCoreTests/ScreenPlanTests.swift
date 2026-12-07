import Testing
import Foundation
@testable import HUDCore

@Suite struct ScreenPlanTests {
    // AppKit 좌표(왼쪽 아래 원점). 메뉴바 39pt, Dock 83pt.
    let builtin = ScreenInfo(id: 1, isBuiltin: true, frame: CGRect(x: 0, y: 0, width: 1710, height: 1107),
                             visibleFrame: CGRect(x: 0, y: 83, width: 1710, height: 985))
    let external = ScreenInfo(id: 2, isBuiltin: false, frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                              visibleFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1055))
    @Test func picksBuiltinScreenWhateverTheOrder() {
        let p = planHUD(screens: [external, builtin])
        #expect(p?.screenID == 1)
        #expect(p?.frame == builtin.frame)
    }
    @Test func insetsFollowVisibleFrame() {
        let p = planHUD(screens: [builtin])!
        #expect(p.safeTop == 39); #expect(p.safeBottom == 83); #expect(p.safeLeft == 0); #expect(p.safeRight == 0)
    }
    @Test func theHUDGoesWhereItWasToldAndElseWhereThereIsAScreen() {
        #expect(planHUD(screens: [builtin, external], prefer: .external)?.screenID == 2)
        #expect(planHUD(screens: [external, builtin], prefer: .builtin)?.screenID == 1)
        // the lid closed: the monitor; the monitor gone: the Mac's own screen
        #expect(planHUD(screens: [external])?.screenID == 2)
        #expect(planHUD(screens: [builtin], prefer: .external)?.screenID == 1)
        #expect(planHUD(screens: []) == nil)
        #expect(pickScreen([builtin, external], kind: .external)?.id == 2)
        #expect(pickScreen([builtin], kind: .external) == nil)
        #expect(pickScreen([external], kind: .builtin) == nil)
    }
}
