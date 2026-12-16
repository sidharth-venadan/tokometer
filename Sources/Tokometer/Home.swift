import Foundation

enum Home {
    /// The user's real home folder, which `homeDirectoryForCurrentUser` isn't in the
    /// App Sandbox.
    static var directory: URL {
        guard let path = getpwuid(getuid())?.pointee.pw_dir else {
            return FileManager.default.homeDirectoryForCurrentUser
        }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true)
    }
}
