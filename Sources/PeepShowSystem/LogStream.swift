import Foundation
import PeepShowCore

/// Runs `log stream` with a predicate and hands over each line. Restarts the stream if it dies,
/// reporting `false` while it is down and `true` once it is running again.
public final class LogStream: @unchecked Sendable {
    private let predicate: String
    private let onLine: @Sendable (String) -> Void
    private let onRunningChange: @Sendable (Bool) -> Void
    private let queue = DispatchQueue(label: "peepshow.logstream")
    private var process: Process?
    private var stopped = false

    public init(predicate: String, onLine: @escaping @Sendable (String) -> Void,
                onRunningChange: @escaping @Sendable (Bool) -> Void) {
        self.predicate = predicate
        self.onLine = onLine
        self.onRunningChange = onRunningChange
    }

    public func start() {
        queue.async { [self] in
            stopped = false
            launch()
        }
    }

    public func stop() {
        queue.async { [self] in
            stopped = true
            process?.terminate()
            process = nil
        }
    }

    /// The pid of the running `log` process, for tests that kill it.
    public var pid: Int32? { queue.sync { process?.processIdentifier } }

    private var restarting = false
    private var backoff = RestartBackoff()
    private var startedAt = Date()

    /// Runs on `queue`. Waits longer each time a stream dies right away.
    private func relaunchLater() {
        guard !stopped else { return }
        process = nil
        if !restarting {
            restarting = true
            onRunningChange(false)
        }
        let delay = backoff.next(ranFor: Date().timeIntervalSince(startedAt))
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.stopped else { return }
            self.launch()
        }
    }

    private func launch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["stream", "--style", "compact", "--predicate", predicate]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        var buffer = LineBuffer()
        let onLine = self.onLine
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            for line in buffer.append(String(decoding: data, as: UTF8.self)) { onLine(line) }
        }
        p.terminationHandler = { [weak self] _ in
            guard let self else { return }
            self.queue.async { self.relaunchLater() }
        }
        do {
            try p.run()
            process = p
            startedAt = Date()
            // Only call it running once it has stayed up: `log` can exit at once (e.g. not admin).
            queue.asyncAfter(deadline: .now() + 3) { [weak self, weak p] in
                guard let self, let p, self.process === p, p.isRunning, self.restarting else { return }
                self.restarting = false
                self.onRunningChange(true)
            }
        } catch {
            relaunchLater()
        }
    }
}

/// Runs a command and returns its standard output.
func runCommand(_ path: String, _ args: [String]) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return "" }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}
