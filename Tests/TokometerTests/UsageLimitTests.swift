import Foundation
import Testing

@testable import Tokometer

struct PaceTests {
    let resetsAt = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func paceIsTheShareOfTheWindowElapsed() {
        let session = UsageLimit(kind: .session, fraction: 0.2, resetsAt: resetsAt)
        #expect(session.pace(at: resetsAt.addingTimeInterval(-4 * 3600)) == 0.2)
        #expect(session.pace(at: resetsAt.addingTimeInterval(-1)) == 17_999.0 / 18_000)

        let weekly = UsageLimit(kind: .weekly, fraction: 0.2, resetsAt: resetsAt)
        #expect(weekly.pace(at: resetsAt.addingTimeInterval(-3.5 * 86_400)) == 0.5)
    }

    @Test func noPaceWithoutAnHonestAnswer() {
        let session = UsageLimit(kind: .session, fraction: 0.2, resetsAt: resetsAt)
        #expect(session.pace(at: resetsAt) == nil)  // reset already due
        #expect(session.pace(at: resetsAt.addingTimeInterval(-6 * 3600)) == nil)  // before start
        #expect(UsageLimit(kind: .session, fraction: 0, resetsAt: nil).pace(at: resetsAt) == nil)
        let unknown = UsageLimit(kind: .other("monthly_x"), fraction: 0, resetsAt: resetsAt)
        #expect(unknown.window == nil)
        #expect(unknown.pace(at: resetsAt.addingTimeInterval(-60)) == nil)
    }

    @Test func windowComesFromTheKindWhenNotGiven() {
        #expect(
            UsageLimit(kind: .other("weekly_opus"), fraction: 0, resetsAt: nil).window == 604_800)
        #expect(
            UsageLimit(kind: .other("seven_day_sonnet"), fraction: 0, resetsAt: nil).window
                == 604_800)
    }
}
