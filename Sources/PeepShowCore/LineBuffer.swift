import Foundation

/// Turns chunks read from a pipe into whole lines, keeping a partial last line for later.
/// Works on bytes, so a character split across two reads stays whole.
public struct LineBuffer {
    private var pending = Data()

    public init() {}

    public mutating func append(_ chunk: Data) -> [String] {
        pending.append(chunk)
        var lines: [String] = []
        while let nl = pending.firstIndex(of: 0x0A) {
            lines.append(String(decoding: pending[pending.startIndex..<nl], as: UTF8.self))
            pending.removeSubrange(pending.startIndex...nl)
        }
        return lines
    }

    public mutating func append(_ chunk: String) -> [String] { append(Data(chunk.utf8)) }
}
