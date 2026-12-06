import Testing
import Foundation
@testable import HUDCore

@Suite struct ReloadThrottleTests {
    @Test func theFirstReloadHappensAtOnce() {
        #expect(ReloadThrottle(interval: 10).delay(at: 100) == 0)
    }
    @Test func aSecondReloadInsideTheIntervalWaitsForTheRest() {
        var t = ReloadThrottle(interval: 10)
        t.reloaded(at: 100)
        #expect(t.delay(at: 100) == 10)
        #expect(t.delay(at: 103) == 7)
        #expect(t.delay(at: 110) == 0)
        #expect(t.delay(at: 500) == 0)
        t.reloaded(at: 500)
        #expect(t.delay(at: 501) == 9)
    }
}
