import Foundation

/// Apple Screen Sharing / Remote Management: an established connection on local port 5900.
public final class VNCMonitor: @unchecked Sendable {
    private let onChange: @Sendable (Bool) -> Void
    private let queue = DispatchQueue(label: "peepshow.vnc")
    private var timer: DispatchSourceTimer?
    private var current: Bool?

    public init(onChange: @escaping @Sendable (Bool) -> Void) {
        self.onChange = onChange
    }

    public func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 5, leeway: .seconds(2))
        t.setEventHandler { [weak self] in self?.check() }
        t.resume()
        timer = t
    }

    private func check() {
        let on = Self.connected(netstat: runCommand("/usr/sbin/netstat", ["-anp", "tcp"]))
        if on != current {
            current = on
            onChange(on)
        }
    }

    static func connected(netstat: String) -> Bool {
        netstat.split(separator: "\n").contains { line in
            let cols = line.split(separator: " ", omittingEmptySubsequences: true)
            return cols.count >= 6 && cols[3].hasSuffix(".5900") && cols[5] == "ESTABLISHED"
        }
    }
}
