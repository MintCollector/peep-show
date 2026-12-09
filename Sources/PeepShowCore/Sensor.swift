/// Something that can expose the person to a meeting: a device or a share.
public enum Sensor: String, Codable, CaseIterable, Sendable {
    case camera, mic, screen, vnc

    /// The prefix Control Center uses in its privacy-dot log ("cam:", "mic:", "scr:").
    /// Apple Screen Sharing (VNC) has no dot of its own.
    public var logPrefix: String? {
        switch self {
        case .camera: "cam"
        case .mic: "mic"
        case .screen: "scr"
        case .vnc: nil
        }
    }

    public init?(logPrefix: String) {
        guard let s = Sensor.allCases.first(where: { $0.logPrefix == logPrefix }) else { return nil }
        self = s
    }
}
