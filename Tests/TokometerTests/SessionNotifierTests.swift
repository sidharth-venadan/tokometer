import Foundation
import Testing

@testable import Tokometer

@MainActor
struct SessionNotifierTests {
    @Test func notifiesOnlySessionsThatStartWaiting() {
        let previous = [
            session("a", .working), session("b", .waiting(reason: nil)), session("c", .idle),
        ]
        let current = [
            session("a", .waiting(reason: "input needed")), session("b", .waiting(reason: nil)),
            session("c", .idle), session("d", .waiting(reason: nil)),
        ]
        let started = SessionNotifier.startedWaiting(previous: previous, current: current)
        #expect(started.map(\.id) == ["a", "d"])
    }

    @Test func clearsSessionsThatStopWaitingOrEnd() {
        let previous = [session("a", .waiting(reason: nil)), session("b", .waiting(reason: nil))]
        let current = [session("a", .working)]
        #expect(SessionNotifier.stoppedWaiting(previous: previous, current: current) == ["a", "b"])
    }

    @Test func findsSessionsThatFinishWork() {
        let previous = [
            session("a", .working), session("b", .waiting(reason: nil)), session("c", .idle),
            session("d", .working),
        ]
        let current = [
            session("a", .idle), session("b", .idle), session("c", .idle),
            session("d", .waiting(reason: nil)),
        ]
        #expect(SessionNotifier.finished(previous: previous, current: current).map(\.id) == ["a"])
    }

    @Test func clearsFinishedWhenWorkResumes() {
        let previous = [session("a", .idle), session("b", .waiting(reason: nil))]
        let current = [session("a", .working), session("b", .working)]
        #expect(SessionNotifier.resumed(previous: previous, current: current) == ["a"])
    }

    @Test func watchesUntilTurnedOffOrEnded() {
        let notifier = SessionNotifier()
        let a = session("a", .working)
        let b = session("b", .working)
        notifier.toggleWatching(a)
        notifier.toggleWatching(b)
        notifier.toggleWatching(b)
        #expect(notifier.isWatching(a))
        #expect(!notifier.isWatching(b))

        notifier.sessionsChanged(from: [a], to: [session("a", .idle)])
        #expect(notifier.isWatching(a))
        notifier.sessionsChanged(from: [a], to: [])
        #expect(!notifier.isWatching(a))
    }

    @Test func saysWhenFinished() {
        let content = SessionNotifier.content(for: session("a", .idle, name: "Fix login"))
        #expect(content.title == "Fix login")
        #expect(content.body == "Finished")
    }

    @Test func namesTheSession() {
        let content = SessionNotifier.content(
            for: session("a", .waiting(reason: "input needed"), name: "Fix login"))
        #expect(content.title == "Fix login")
        #expect(content.subtitle == "/work/app")
        #expect(content.body == "Waiting for you: input needed")
        #expect(content.userInfo["sessionID"] as? String == "a")
    }

    @Test func shortensLongText() {
        let content = SessionNotifier.content(
            for: session(
                "a", .waiting(reason: String(repeating: "r", count: 300)),
                name: String(repeating: "n", count: 300)))
        #expect(content.title.count == SessionNotifier.maxTextLength)
        #expect(content.title.hasSuffix("…"))
        #expect(content.body.count == "Waiting for you: ".count + SessionNotifier.maxTextLength)
    }

    @Test func usesTheFolderWhenUnnamed() {
        let content = SessionNotifier.content(for: session("a", .waiting(reason: nil)))
        #expect(content.title == "app")
        #expect(content.subtitle == "")
        #expect(content.body == "Waiting for you")
    }

    private func session(_ id: String, _ state: ClaudeSession.State, name: String? = nil)
        -> ClaudeSession
    {
        ClaudeSession(
            id: id, pid: 1, name: name, folder: "/work/app", state: state, since: nil)
    }
}
