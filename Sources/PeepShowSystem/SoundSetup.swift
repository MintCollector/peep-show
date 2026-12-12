import AppKit
import PeepShowCore

public enum PermissionStatus: Sendable { case allowed, denied, notAsked, unknown }

/// Permission to control one browser through AppleScript.
enum AutomationPermission {
    private static let lock = NSLock()
    /// Browsers with a question to macOS still unanswered, so a stuck one isn't asked again.
    nonisolated(unsafe) private static var waiting: Set<String> = []

    /// `unknown` when the browser isn't open or macOS doesn't answer in time: its call can hang, and
    /// muting must then go on to the next means. Waits for the person when `ask` is true.
    static func status(_ bundleID: String, ask: Bool = false) -> PermissionStatus {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty,
              lock.withLock({ waiting.insert(bundleID).inserted }) else { return .unknown }
        let answer = Answer()
        let answered = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            answer.status = read(bundleID, ask: ask)
            lock.withLock { _ = waiting.remove(bundleID) }
            answered.signal()
        }
        return answered.wait(timeout: .now() + (ask ? 120 : 0.5)) == .success ? answer.status : .unknown
    }

    /// Written before the semaphore is signalled and read after.
    private final class Answer: @unchecked Sendable { var status = PermissionStatus.unknown }

    private static func read(_ bundleID: String, ask: Bool) -> PermissionStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let desc = target.aeDesc else { return .unknown }
        return switch AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, ask) {
        case noErr: .allowed
        case OSStatus(errAEEventNotPermitted): .denied
        case OSStatus(errAEEventWouldRequireUserConsent): .notAsked
        default: .unknown
        }
    }
}

/// System Audio Recording, which macOS requires for silencing another app. There's no public way
/// to read or ask for it, so this goes to the permission system itself.
enum AudioCapturePermission {
    private static let service = "kTCCServiceAudioCapture" as CFString
    private static let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)

    static var status: PermissionStatus {
        guard let f = dlsym(tcc, "TCCAccessPreflight") else { return .unknown }
        let preflight = unsafeBitCast(f, to: (@convention(c) (CFString, CFDictionary?) -> Int32).self)
        return switch preflight(service, nil) {
        case 0: .allowed
        case 1: .denied
        default: .notAsked
        }
    }

    static func ask(_ done: @escaping @Sendable () -> Void) {
        guard let f = dlsym(tcc, "TCCAccessRequest") else { return done() }
        let request = unsafeBitCast(f, to: (@convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void).self)
        request(service, nil) { _ in done() }
    }
}

/// Checks and asks for what muting needs, ahead of time, from Settings.
public enum SoundSetup {
    public enum Browser: Sendable {
        case notOpen, notAsked, denied, javaScriptOff, noPage, ready
        /// macOS didn't answer.
        case noAnswer
        /// It can't mute single tabs: the whole browser is muted instead.
        case unsupported
    }

    /// The browsers installed on this Mac.
    public static var browsers: [String] { Browsers.installed }

    private static let queue = DispatchQueue(label: "peepshow.soundsetup", qos: .userInitiated)

    /// How far a browser is set up for muting only its private tabs. Runs an empty script in one
    /// page to see whether the browser allows it. Prompts only when `ask` is true.
    public static func check(_ bundleID: String, ask: Bool, _ done: @escaping @Sendable (Browser) -> Void) {
        guard let dialect = Browsers.dialect(of: bundleID) else { return done(.unsupported) }
        queue.async {
            let state: Browser = switch AutomationPermission.status(bundleID, ask: ask) {
            case .unknown: NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty ? .notOpen : .noAnswer
            case .notAsked: .notAsked
            case .denied: .denied
            case .allowed:
                switch AppleScript.run(BrowserSoundScript.probe(for: bundleID, dialect), "0") {
                case .done: .ready
                case .noPage: .noPage
                case .javaScriptOff, .failed: .javaScriptOff
                }
            }
            done(state)
        }
    }

    /// Whether a whole browser can be silenced.
    public static var wholeBrowser: PermissionStatus { AudioCapturePermission.status }
    public static func askWholeBrowser(_ done: @escaping @Sendable () -> Void) { AudioCapturePermission.ask(done) }

    @MainActor public static func openAutomationSettings() { open("Privacy_Automation") }
    @MainActor public static func openAudioSettings() { open("Privacy_AudioCapture") }

    @MainActor private static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }
}
