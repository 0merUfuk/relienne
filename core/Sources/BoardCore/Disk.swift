import Foundation

/// Low-level file operations: cross-process locks, atomic replace and append.
enum Disk {
    /// An exclusive lock shared by every process on this Mac. It is released automatically if a process dies.
    static func locked<T>(_ lockFile: URL, _ body: () throws -> T) throws -> T {
        let fd = open(lockFile.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { throw CoreError.corrupt("cannot open lock \(lockFile.lastPathComponent): \(errnoText)") }
        defer { close(fd) }
        while flock(fd, LOCK_EX) != 0 {
            guard errno == EINTR else { throw CoreError.corrupt("cannot lock \(lockFile.lastPathComponent): \(errnoText)") }
        }
        return try body()
    }

    /// Readers see either the old file or the new one, never a half-written one.
    static func replace(_ url: URL, with data: Data) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".tmp-\(UUID().uuidString)")
        let fd = open(tmp.path, O_CREAT | O_EXCL | O_WRONLY, 0o644)
        guard fd >= 0 else { throw CoreError.corrupt("cannot create temporary file: \(errnoText)") }
        do { try writeAll(fd, data); guard fsync(fd) == 0 else { throw CoreError.corrupt("fsync failed: \(errnoText)") } }
        catch { close(fd); unlink(tmp.path); throw error }
        close(fd)
        guard rename(tmp.path, url.path) == 0 else { unlink(tmp.path); throw CoreError.corrupt("rename failed: \(errnoText)") }
    }

    /// Appends one line. Call while holding the log's lock. A torn last line (from a crash) is closed off first.
    static func appendLine(_ url: URL, _ line: Data) throws {
        let fd = open(url.path, O_CREAT | O_RDWR | O_APPEND, 0o644)
        guard fd >= 0 else { throw CoreError.corrupt("cannot open the activity log: \(errnoText)") }
        defer { close(fd) }
        var out = Data()
        let end = lseek(fd, 0, SEEK_END)
        if end > 0 {
            var last: UInt8 = 0
            if pread(fd, &last, 1, end - 1) == 1, last != 0x0A { out.append(0x0A) }
        }
        out.append(line); out.append(0x0A)
        try writeAll(fd, out)
        guard fsync(fd) == 0 else { throw CoreError.corrupt("fsync failed: \(errnoText)") }
    }

    private static func writeAll(_ fd: Int32, _ data: Data) throws {
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            var offset = 0
            while offset < raw.count {
                let n = write(fd, raw.baseAddress! + offset, raw.count - offset)
                if n < 0 { if errno == EINTR { continue }; throw CoreError.corrupt("write failed: \(errnoText)") }
                offset += n
            }
        }
    }

    private static var errnoText: String { String(cString: strerror(errno)) }
}
