import AppKit
import PeepShowCore

enum Alerts {
    @MainActor
    static func fire(_ output: AlertOutput, soundName: String) {
        switch output {
        case .sound:
            NSSound(named: NSSound.Name(soundName))?.play()
        case .haptic:
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(150 * i)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                }
            }
        case .none:
            break
        }
    }
}
