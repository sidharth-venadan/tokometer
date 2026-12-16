import Foundation

struct ClaudeSession: Identifiable, Equatable, Sendable {
    enum State: Equatable {
        case working
        case waiting(reason: String?)
        case idle
        /// A status this version doesn't know.
        case other(String)
    }

    let id: String
    let pid: pid_t
    let name: String?
    let folder: String?
    let state: State
    /// When the session entered its current state.
    let since: Date?

    var needsAttention: Bool {
        if case .waiting = state { return true }
        return false
    }
}

extension ClaudeSession {
    var title: String {
        name ?? folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Session \(pid)"
    }

    /// Hidden when it's already the title.
    var displayFolder: String? {
        guard let folder, name != nil else { return nil }
        let home = Home.directory.path
        return folder.hasPrefix(home + "/") ? String(folder.dropFirst(home.count + 1)) : folder
    }
}
