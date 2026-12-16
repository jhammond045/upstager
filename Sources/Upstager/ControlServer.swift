import Foundation

/// Newline-delimited JSON over a Unix socket that only this user can open.
///
/// Request:  {"cmd": "show", "args": {"window": 1234}}
/// Response: {"ok": true, "result": …} or {"ok": false, "error": "…"}
/// {"cmd": "watch"} answers with the status, then sends {"event": "status", "status": …}
/// whenever it changes, until the client disconnects.
enum ControlSocket {
    static var path: String {
        CardStyle.supportFolder.appendingPathComponent("control.sock").path
    }

    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        return addr
    }

    static func noSigPipe(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    /// A connected socket, or nil if nothing is listening.
    static func connect(_ path: String = path) -> Int32? {
        guard var addr = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else { close(fd); return nil }
        noSigPipe(fd)
        return fd
    }

    @discardableResult
    static func writeLine(_ fd: Int32, _ object: Any) -> Bool {
        let json: Any = JSONSerialization.isValidJSONObject(object) ? object : ["ok": false, "error": "Result isn't JSON."]
        guard var data = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]) else { return false }
        data.append(0x0A)
        return data.withUnsafeBytes { raw -> Bool in
            var sent = 0
            while sent < raw.count {
                let n = write(fd, raw.baseAddress! + sent, raw.count - sent)
                if n < 0 { if errno == EINTR { continue }; return false }
                sent += n
            }
            return true
        }
    }
}

/// Reads lines from a file descriptor.
final class LineReader {
    private let fd: Int32
    private var buffer = Data()

    init(_ fd: Int32) { self.fd = fd }

    /// The next line, or nil at end of input.
    func next() -> Data? {
        while true {
            if let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<nl]
                buffer.removeSubrange(buffer.startIndex...nl)
                return Data(line)
            }
            var chunk = [UInt8](repeating: 0, count: 65536)
            let n = read(fd, &chunk, chunk.count)
            if n < 0, errno == EINTR { continue }
            guard n > 0 else {
                if buffer.isEmpty { return nil }
                defer { buffer.removeAll() }
                return buffer
            }
            buffer.append(chunk, count: n)
        }
    }
}

final class ControlServer: @unchecked Sendable {
    /// Runs on the main thread.
    private let handler: ([String: Any]) -> [String: Any]
    private var listenFD: Int32 = -1
    private let lock = NSLock()
    private var watchers: [Int32: DispatchQueue] = [:]
    private var lastBroadcast: Data?

    init(handler: @escaping ([String: Any]) -> [String: Any]) {
        self.handler = handler
    }

    func start() throws {
        let path = ControlSocket.path
        if let fd = ControlSocket.connect(path) {
            close(fd)
            throw ControlError("another Upstager is already listening at \(path)")
        }
        unlink(path)
        guard var addr = ControlSocket.address(path) else { throw ControlError("socket path too long: \(path)") }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ControlError("socket: errno \(errno)") }
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0 else { close(fd); throw ControlError("bind: errno \(errno)") }
        chmod(path, 0o600)
        guard listen(fd, 16) == 0 else { close(fd); throw ControlError("listen: errno \(errno)") }
        listenFD = fd
        log("control socket listening at \(path)")
        Thread.detachNewThread { [self] in acceptLoop(fd) }
    }

    func stop() {
        if listenFD >= 0 {
            close(listenFD)
            listenFD = -1
            unlink(ControlSocket.path)
        }
        lock.lock()
        for fd in watchers.keys { shutdown(fd, SHUT_RDWR) }
        lock.unlock()
    }

    private func acceptLoop(_ fd: Int32) {
        while true {
            let client = accept(fd, nil, nil)
            if client < 0 {
                if errno == EINTR { continue }
                return  // closed by stop()
            }
            // Only the same user, even if the folder's permissions were loosened.
            var uid: uid_t = 0, gid: gid_t = 0
            guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else {
                close(client)
                continue
            }
            ControlSocket.noSigPipe(client)
            Thread.detachNewThread { [self] in serve(client) }
        }
    }

    private func serve(_ fd: Int32) {
        let reader = LineReader(fd)
        defer {
            lock.lock()
            let queue = watchers.removeValue(forKey: fd)
            lock.unlock()
            queue?.sync {}  // let a write in progress finish before the descriptor is reused
            close(fd)
        }
        while let line = reader.next() {
            guard !line.isEmpty else { continue }
            guard let request = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else {
                ControlSocket.writeLine(fd, ["ok": false, "error": "Send one JSON object per line, like {\"cmd\":\"status\"}."])
                continue
            }
            var response: [String: Any] = [:]
            DispatchQueue.main.sync { response = handler(request) }
            if request["cmd"] as? String == "watch" {
                lock.lock()
                watchers[fd] = DispatchQueue(label: "upstager.watch.\(fd)")
                lock.unlock()
            }
            guard ControlSocket.writeLine(fd, response) else { return }
        }
    }

    /// Sends the status to every watcher, if it changed. Call on the main thread.
    func broadcast(_ status: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(status),
              let data = try? JSONSerialization.data(withJSONObject: status, options: [.sortedKeys]),
              data != lastBroadcast else { return }
        lastBroadcast = data
        lock.lock()
        let targets = watchers
        lock.unlock()
        for (fd, queue) in targets {
            queue.async { [self] in
                lock.lock()
                let current = watchers[fd] === queue
                lock.unlock()
                guard current else { return }
                if !ControlSocket.writeLine(fd, ["event": "status", "status": status]) {
                    shutdown(fd, SHUT_RDWR)
                }
            }
        }
    }
}
