/// Turns chunks read from a pipe into whole lines, keeping a partial last line for later.
public struct LineBuffer {
    private var pending = ""

    public init() {}

    public mutating func append(_ chunk: String) -> [String] {
        pending += chunk
        var lines: [String] = []
        while let nl = pending.firstIndex(of: "\n") {
            lines.append(String(pending[..<nl]))
            pending.removeSubrange(...nl)
        }
        return lines
    }
}
