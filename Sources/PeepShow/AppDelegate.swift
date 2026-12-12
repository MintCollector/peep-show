import AppKit
import Combine
import PeepShowCore
import PeepShowSystem

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        if let dir = ProcessInfo.processInfo.environment["PEEPSHOW_SNAPSHOT_DIR"] {
            app.setActivationPolicy(.accessory)
            MainActor.assumeIsolated { Snapshots.run(into: dir) }
        }
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    private let model = AppModel()
    private var menu: StatusMenu!
    private lazy var settingsWindow = SettingsWindow(model: model)
    private lazy var welcomeWindow = WelcomeWindow(model: model)
    private var bag: Set<AnyCancellable> = []
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu = StatusMenu(model: model)
        model.openMenu = { [weak self] in self?.menu.open() }
        menu.openSettings = { [weak self] in self?.settingsWindow.show() }
        model.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.menu.updateIcon() }
            .store(in: &bag)
        model.start()
        if WelcomeWindow.needed { welcomeWindow.show() }
        // `make test-warning` (or any script) can show the test banner: handy for capture checks.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.jedwards.peepshow.test"),
                                                            object: nil, queue: .main) { [weak self] n in
            let level: Level = ["warn", "gentle"].contains(n.object as? String) ? .gentle : .full
            MainActor.assumeIsolated { self?.model.testWarning(level: level) }
        }
        // `pkill` (make install) sends SIGTERM: quit properly so the log streams stop too.
        signal(SIGTERM, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        src.setEventHandler { NSApp.terminate(nil) }
        src.resume()
        sigterm = src
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }

    /// Opening Peep Show again (Spotlight, Finder, `open`) shows Settings, so it's reachable even
    /// when a menu bar manager hides the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindow.show()
        return false
    }
}
