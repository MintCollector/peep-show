import AppKit
import PeepShowCore

/// The browsers on this Mac, found by what they can do rather than by name.
enum Browsers {
    /// Apps in the usual folders that open web links and either can be scripted like a browser or
    /// are a known one. Link routers, terminals and development copies also open web links.
    static var installed: [String] {
        guard let link = URL(string: "https://example.com") else { return [] }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var seen = Set<String>()
        return NSWorkspace.shared.urlsForApplications(toOpen: link).compactMap { app in
            guard let id = Bundle(url: app)?.bundleIdentifier, seen.insert(id).inserted else { return nil }
            let usual = ["/Applications/", "\(home)/Applications/", "/System/"].contains { app.path.hasPrefix($0) }
            return usual && (BrowserList.defaultBundleIDs.contains(id) || dialect(of: id) != nil) ? id : nil
        }
    }

    /// How a browser is scripted, from the dictionary inside the app. Reads a file; never runs it.
    static func dialect(of bundleID: String) -> BrowserSoundScript.Dialect? {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID), let bundle = Bundle(url: app),
              let name = bundle.object(forInfoDictionaryKey: "OSAScriptingDefinition") as? String,
              let file = bundle.url(forResource: name, withExtension: nil),
              let dictionary = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return .init(dictionary: dictionary)
    }
}
