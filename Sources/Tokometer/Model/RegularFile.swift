import Foundation

/// A regular file, checked after it's opened so it can't be swapped for a pipe or device
/// in between. Opening doesn't block, and reads stop at a size limit even if the file grows.
struct RegularFile {
    let info: stat
    private let handle: FileHandle

    init?(path: String, followsLinks: Bool = true) {
        let flags = O_RDONLY | O_NONBLOCK | O_CLOEXEC | (followsLinks ? 0 : O_NOFOLLOW)
        let descriptor = open(path, flags)
        guard descriptor >= 0 else { return nil }
        handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        self.info = info
    }

    /// Nil if the read fails or the file holds more than `limit` bytes.
    func read(limit: Int) -> Data? {
        var data = Data()
        do {
            while let chunk = try handle.read(upToCount: 64 << 10), !chunk.isEmpty {
                data.append(chunk)
                if data.count > limit { return nil }
            }
        } catch {
            return nil
        }
        return data
    }
}
