import SwiftUI

/// Peep Show's design tokens. Native first: system fonts and colours; red only for the warning.
enum Theme {
    enum Brand {
        /// The warning red for Settings. The banner's own colours are `BannerColor.swiftUI`.
        static let red = Color(red: 0.86, green: 0.12, blue: 0.16)
    }

    enum Tint {
        static let triggers = Color.blue
        static let browsers = Color.purple
        static let warning = Brand.red
        static let permissions = Color.teal
        static let general = Color.gray
        static let camera = Color.green
        static let mic = Color.orange
        static let screen = Color.purple
        static let vnc = Color.teal
        static let ok = Color.green
        static let attention = Color.orange
        /// A missing permission. For icons and dots: too pale for text.
        static let missing = Color.yellow
        static let off = Color.secondary
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let card: CGFloat = 12
    }

    enum Layout {
        static let windowMin = CGSize(width: 820, height: 580)
        /// Tall enough for the whole Warn and Critical cards on the first page.
        static let window = CGSize(width: 980, height: 800)
        static let sidebar: CGFloat = 210
        static let content: CGFloat = 640
    }
}
