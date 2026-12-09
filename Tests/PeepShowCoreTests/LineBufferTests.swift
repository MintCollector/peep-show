import Testing
@testable import PeepShowCore

@Test func lineBufferKeepsPartialLines() {
    var b = LineBuffer()
    #expect(b.append("ab") == [])
    #expect(b.append("c\nde") == ["abc"])
    #expect(b.append("\n\n") == ["de", ""])
}
