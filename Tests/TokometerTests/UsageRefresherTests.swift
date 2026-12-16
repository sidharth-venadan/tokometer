import Foundation
import Testing

@testable import Tokometer

struct UsageRefresherTests {
    let refresher = UsageRefresher(home: URL(fileURLWithPath: "/Users/someone"))

    @Test func prefersTheNativeInstall() async {
        let found = await refresher.findClaude { path in
            path == "/Users/someone/.local/bin/claude" || path == "/opt/homebrew/bin/claude"
        }
        #expect(found?.path == "/Users/someone/.local/bin/claude")
    }

    @Test func fallsBackToHomebrew() async {
        let found = await refresher.findClaude { $0 == "/opt/homebrew/bin/claude" }
        #expect(found?.path == "/opt/homebrew/bin/claude")
    }

    @Test func findsNothingWithoutAnExecutable() async {
        #expect(await refresher.findClaude { _ in false } == nil)
    }

    @Test func keepsTheRunOutOfSessionsHooksAndMCP() {
        let arguments = UsageRefresher.arguments
        #expect(arguments.starts(with: ["-p", "/usage"]))
        #expect(arguments.contains("--no-session-persistence"))
        #expect(arguments.contains("--strict-mcp-config"))
        #expect(arguments.contains(#"{"disableAllHooks":true}"#))
    }
}
