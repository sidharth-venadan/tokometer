import Foundation

enum Home {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
    static let shell = ProcessInfo.processInfo.environment["SHELL"]
}
