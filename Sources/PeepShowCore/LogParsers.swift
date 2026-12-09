import Foundation

/// One privacy dot: which sensor, and the app macOS attributes it to.
public struct Attribution: Equatable, Hashable, Sendable {
    public let sensor: Sensor
    public let app: String

    public init(sensor: Sensor, app: String) {
        self.sensor = sensor
        self.app = app
    }
}

/// Control Center logs every change to the menu-bar privacy dots:
/// `Active activity attributions changed to ["cam:com.apple.PhotoBooth", "scr:System"]`.
/// Undocumented; seen on macOS 27.
public enum AttributionParser {
    static let marker = "Active activity attributions changed to ["

    /// The dots in one log line, or nil when the line isn't an "Active … changed" line.
    public static func parse(_ line: String) -> [Attribution]? {
        guard let start = line.range(of: marker) else { return nil }
        let body = line[start.upperBound...].prefix { $0 != "]" }
        // Quoted items sit at the odd positions once split on quotes.
        let items = body.split(separator: "\"", omittingEmptySubsequences: false)
            .enumerated().filter { $0.offset % 2 == 1 }.map { String($0.element) }
        return items.compactMap { item in
            guard let colon = item.firstIndex(of: ":"),
                  let sensor = Sensor(logPrefix: String(item[..<colon])) else { return nil }
            return Attribution(sensor: sensor, app: String(item[item.index(after: colon)...]))
        }
    }

    /// The newest "Active … changed" line in a block of log text.
    public static func last(in text: String) -> [Attribution]? {
        text.split(separator: "\n").reversed().lazy.compactMap { parse(String($0)) }.first
    }
}

/// What a screen capture covers: which display, and the whole display or chosen windows.
public struct ShareFilter: Equatable, Sendable {
    public let displayID: UInt32
    public let shareAll: Bool

    public init(displayID: UInt32, shareAll: Bool) {
        self.displayID = displayID
        self.shareAll = shareAll
    }
}

/// replayd's SkyLight line when a capture starts:
/// `-[SLContentFilter initWithDisplay:…]: self = 0x…, displayID = 0x00000003, shareAll = YES`.
public enum ShareFilterParser {
    public static func parse(_ line: String) -> ShareFilter? {
        guard line.contains("SLContentFilter initWithDisplay"),
              let id = line.range(of: "displayID = 0x"),
              let all = line.range(of: "shareAll = ") else { return nil }
        let hex = line[id.upperBound...].prefix { $0.isHexDigit }
        guard let displayID = UInt32(hex, radix: 16) else { return nil }
        return ShareFilter(displayID: displayID, shareAll: line[all.upperBound...].hasPrefix("YES"))
    }
}

/// replayd's `updateAudioSessionConfigFromConfiguration … audioEnabled=0/1`: whether the
/// capture includes the computer's sound.
public enum ShareAudioParser {
    public static func parse(_ line: String) -> Bool? {
        guard line.contains("updateAudioSessionConfigFromConfiguration"),
              let r = line.range(of: "audioEnabled=") else { return nil }
        switch line[r.upperBound...].first {
        case "1": return true
        case "0": return false
        default: return nil
        }
    }
}
