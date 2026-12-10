import Foundation

/// A keyboard shortcut: a key and its modifiers, plus the key's name for showing it.
public struct Shortcut: Codable, Equatable, Sendable {
    public struct Modifiers: OptionSet, Codable, Equatable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
    }

    /// The virtual key code (`kVK_…`).
    public var keyCode: UInt32
    public var modifiers: Modifiers
    /// How the key reads on its keycap: "P", "Space", "F5".
    public var key: String

    public init(keyCode: UInt32, modifiers: Modifiers, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    /// ⌃⌥⌘P.
    public static let panicDefault = Shortcut(keyCode: 0x23, modifiers: [.control, .option, .command], key: "P")

    /// "⌃⌥⇧⌘P", in Apple's order.
    public var display: String {
        let symbols: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + key
    }

    /// Needs ⌃, ⌥ or ⌘, so ordinary typing (with or without ⇧) never sets it off.
    public var isUsable: Bool { !modifiers.isDisjoint(with: [.control, .option, .command]) }
}
