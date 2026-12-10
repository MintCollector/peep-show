import Foundation

/// Apple Screen Sharing / Remote Management: an established connection on local port 5900.
public final class VNCMonitor: @unchecked Sendable {
    private var changes: Changes<Bool>
    private let queue = DispatchQueue(label: "peepshow.vnc")
    private var timer: DispatchSourceTimer?

    public init(onChange: @escaping @Sendable (Bool) -> Void) {
        changes = Changes(onChange)
    }

    public func start() {
        timer = repeatingTimer(on: queue, every: 5, leeway: .seconds(2)) { [weak self] in self?.check() }
    }

    private func check() {
        changes.send(Self.connected(netstat: runCommand("/usr/sbin/netstat", ["-anp", "tcp"])))
    }

    static func connected(netstat: String) -> Bool {
        netstat.split(separator: "\n").contains { line in
            let cols = line.split(separator: " ", omittingEmptySubsequences: true)
            return cols.count >= 6 && cols[3].hasSuffix(".5900") && cols[5] == "ESTABLISHED"
        }
    }
}
