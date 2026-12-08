import SwiftUI

/// What the tab bar can show: the app's sections and each tool on its own (Cài đặt → Menu). Settings is always
/// there, last, so the menu can always be changed back.
nonisolated enum MenuItem: String, CaseIterable, Identifiable, Hashable, Sendable {
    case chat
    case tools
    case expenses
    case browser
    case tiktok
    case facebook
    case settings

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.bubble.right.fill"
        case .tools: "square.grid.2x2.fill"
        case .expenses: "chart.pie.fill"
        case .browser: "globe"
        case .tiktok: "arrow.down.to.line"
        case .facebook: "arrow.down.circle"
        case .settings: "gearshape.fill"
        }
    }

    /// The tile color in the menu settings (like Settings' icons).
    var color: Color {
        switch self {
        case .chat: .green
        case .tools: .blue
        case .expenses: .orange
        case .browser: .cyan
        case .tiktok: .pink
        case .facebook: .blue
        case .settings: .gray
        }
    }

    /// A tool of the Tiện ích list (it can also be put on the menu by itself).
    var isTool: Bool { self != .tools && self != .settings }

    /// Opens a menu of its own (Chat, Chi tiêu, Trình duyệt) instead of a tab of this one.
    var opensMenu: Bool { self == .chat || self == .expenses || self == .browser }
}

extension MenuItem {
    var title: LocalizedStringKey {
        switch self {
        case .chat: "Chat"
        case .tools: "Tiện ích"
        case .expenses: "Chi tiêu"
        case .browser: "Trình duyệt"
        case .tiktok: "TikTok"
        case .facebook: "Facebook"
        case .settings: "Cài đặt"
        }
    }
}

/// The items on the menu, in order (kept in UserDefaults as "tools,settings"). Settings is always on it and always
/// last; at most `limit` items, so the bar never folds into "More". Chat and Chi tiêu may be put between them: they
/// open their own menu.
nonisolated struct MenuLayout: Equatable, Sendable {
    static let key = "menu.items"
    static let standard = "tools,settings"
    /// The iPhone's tab bar shows 5 items before folding the rest.
    static let limit = 5

    var items: [MenuItem]

    init(_ stored: String) {
        var list: [MenuItem] = []
        for part in stored.split(separator: ",") {
            if let item = MenuItem(rawValue: String(part)), item != .settings, !list.contains(item) { list.append(item) }
        }
        items = Array(list.prefix(Self.limit - 1)) + [.settings]
    }

    static var current: MenuLayout { MenuLayout(UserDefaults.standard.string(forKey: key) ?? standard) }

    var stored: String { items.map(\.rawValue).joined(separator: ",") }
    /// The items the person can move or hide (all but Settings).
    var movable: [MenuItem] { items.filter { $0 != .settings } }
    var hidden: [MenuItem] { MenuItem.allCases.filter { !items.contains($0) } }
    var isFull: Bool { items.count >= Self.limit }
    func shows(_ item: MenuItem) -> Bool { items.contains(item) }
}
