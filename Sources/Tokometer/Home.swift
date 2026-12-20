import Foundation

/// From the user database, so it doesn't depend on the app's environment. Looked up once,
/// since `getpwuid` shares one buffer between threads.
enum Home {
    static var directory: URL { user.directory }
    static var shell: String? { user.shell }

    private static let user: (directory: URL, shell: String?) = {
        guard let entry = getpwuid(getuid())?.pointee else {
            return (FileManager.default.homeDirectoryForCurrentUser, nil)
        }
        return (
            URL(fileURLWithPath: String(cString: entry.pw_dir), isDirectory: true),
            entry.pw_shell.map { String(cString: $0) }
        )
    }()
}
