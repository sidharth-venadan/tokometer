import Foundation

enum Home {
    /// From the user database, so it doesn't depend on the app's environment.
    static var directory: URL {
        guard let path = getpwuid(getuid())?.pointee.pw_dir else {
            return FileManager.default.homeDirectoryForCurrentUser
        }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true)
    }
}
