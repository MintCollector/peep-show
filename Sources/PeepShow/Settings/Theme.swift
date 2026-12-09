import SwiftUI

/// Peep Show's design tokens. Native first: system fonts and colours; red only for the warning.
enum Theme {
    enum Brand {
        /// The warning red, also used for the banner and the app's signature.
        static let red = Color(red: 0.86, green: 0.12, blue: 0.16)
        static let redDeep = Color(red: 0.62, green: 0.05, blue: 0.09)
    }

    enum Tint {
        static let overview = Color.indigo
        static let triggers = Color.blue
        static let browsers = Color.purple
        static let warning = Brand.red
        static let general = Color.gray
        static let camera = Color.green
        static let mic = Color.orange
        static let screen = Color.purple
        static let vnc = Color.teal
        static let ok = Color.green
        static let attention = Color.orange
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
        static let tile: CGFloat = 7
        static let card: CGFloat = 12
    }

    enum Layout {
        static let windowMin = CGSize(width: 820, height: 580)
        static let sidebar: CGFloat = 210
        static let content: CGFloat = 640
    }
}
