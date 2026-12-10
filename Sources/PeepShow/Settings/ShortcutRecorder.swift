import AppKit
import Carbon.HIToolbox
import PeepShowCore
import SwiftUI

/// Shows the panic shortcut; click, then press a new one. Esc cancels; ⌫ on its own puts the
/// default back.
struct ShortcutRecorder: View {
    @ObservedObject var model: AppModel
    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        Button { recording ? stop() : start() } label: {
            Text(recording ? (hint ?? "Type shortcut…") : model.settings.panicShortcut.display)
                .font(.body.monospaced())
                .frame(minWidth: 110)
        }
        .help(recording ? "Press the new shortcut. Esc cancels, ⌫ resets." : "Click to change")
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        hint = nil
        model.recordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
    }

    private func handle(_ event: NSEvent) {
        let bare = event.modifierFlags.intersection([.control, .option, .shift, .command]).isEmpty
        if bare, Int(event.keyCode) == kVK_Escape { return stop() }
        if bare, Int(event.keyCode) == kVK_Delete {
            model.update { $0.panicShortcut = .panicDefault }
            return stop()
        }
        guard let shortcut = Shortcut(event: event) else { return }
        guard shortcut.isUsable else {
            hint = "Add ⌃, ⌥ or ⌘"
            return
        }
        model.update { $0.panicShortcut = shortcut }
        stop()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { model.recordingShortcut = false }
        recording = false
        hint = nil
    }
}
