import Foundation
import Darwin

struct Feedback: Codable, Equatable {
    let mode: String
    let position: String
    var screenNumber: Int?
    var screenCount: Int?
    var screenName: String?

    static func placement(_ plan: Plan, displays: [Display], position: String? = nil) -> Feedback {
        let ring = Display.ordered(displays)
        let index = ring.firstIndex { $0.id == plan.display.id }
        return Feedback(mode: plan.mode.rawValue, position: position ?? plan.label,
                        screenNumber: index.map { $0 + 1 }, screenCount: ring.count,
                        screenName: String(plan.display.name.prefix(28)))
    }
    static func message(_ message: String) -> Feedback {
        Feedback(mode: "Gimbal", position: message)
    }
}

// Named pipes carry ordered messages in memory. Each writer sends an entire
// short line in one atomic write. No disk state, sockets, or network listener.
final class Bridge {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/family.lachmish.Gimbal", isDirectory: true)
    private var input: Int32 = -1
    private let output: String
    private var source: DispatchSourceRead?
    private var buffer = [UInt8]()
    private let receive: ([Command]) -> Feedback

    private static func check(_ path: String, type: mode_t) throws {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_uid == getuid(),
              (info.st_mode & S_IFMT) == type, info.st_mode & 0o077 == 0 else {
            throw POSIXError(.EACCES)
        }
    }

    init(at folder: URL = Bridge.directory, receive: @escaping ([Command]) -> Feedback) throws {
        self.receive = receive
        let commandPath = folder.appendingPathComponent("input").path
        output = folder.appendingPathComponent("reply").path
        if mkdir(folder.path, 0o700) != 0 && errno != EEXIST { throw POSIXError(.EACCES) }
        try Self.check(folder.path, type: S_IFDIR)
        for path in [commandPath, output] {
            if mkfifo(path, 0o600) != 0 && errno != EEXIST { throw POSIXError(.EIO) }
            try Self.check(path, type: S_IFIFO)
        }
        signal(SIGPIPE, SIG_IGN)
        input = open(commandPath, O_RDWR | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW)
        guard input >= 0 else { throw POSIXError(.EIO) }
        let reader = DispatchSource.makeReadSource(fileDescriptor: input, queue: .main)
        reader.setEventHandler { [weak self] in self?.drain() }
        let descriptor = input
        reader.setCancelHandler { close(descriptor) }
        source = reader
        reader.resume()
    }

    deinit { source?.cancel() }

    private func drain() {
        var bytes = [UInt8](repeating: 0, count: 4096)
        let count = read(input, &bytes, bytes.count)
        guard count > 0 else { return }
        var batch = [Command]()
        for byte in bytes.prefix(count) {
            if byte == 10 {
                if buffer.count <= 32, let c = Command(wire: String(decoding: buffer, as: UTF8.self)) {
                    // A native macOS Space transition is a separate operation.
                    // Do not combine it with geometry writes for a later Space.
                    if c == .fullScreen {
                        if !batch.isEmpty { send(receive(batch)); batch.removeAll(keepingCapacity: true) }
                        send(receive([c]))
                    } else {
                        batch.append(c)
                    }
                }
                buffer.removeAll(keepingCapacity: true)
            } else if buffer.count <= 32 {
                buffer.append(byte)
            }
        }
        if !batch.isEmpty { send(receive(batch)) }
    }

    func send(_ reply: Feedback) {
        let fd = open(output, O_WRONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else { return }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFIFO,
              var data = try? JSONEncoder().encode(reply) else { return }
        data.append(10)
        _ = data.withUnsafeBytes { write(fd, $0.baseAddress, data.count) }
    }
}
