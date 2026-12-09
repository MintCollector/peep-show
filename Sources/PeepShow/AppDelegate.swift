import AppKit
import Combine
import PeepShowSystem

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    private let model = AppModel()
    private var menu: StatusMenu!
    private lazy var settingsWindow = SettingsWindow(model: model)
    private var bag: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu = StatusMenu(model: model)
        model.openMenu = { [weak self] in self?.menu.open() }
        menu.openSettings = { [weak self] in self?.settingsWindow.show() }
        model.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.menu.updateIcon() }
            .store(in: &bag)
        model.start()
    }
}
