import SwiftUI

/// The Chat tab: every conversation of the channels shown, newest first (pinned ones on top), like Messages.
struct InboxScreen: View {
    @Environment(ChatStore.self) private var chat
    @Environment(AppRouter.self) private var router
    @State private var error: String?
    @State private var tagging: Conversation?
    @State private var readAll = 0
    @State private var query = ""

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.chatPath) {
            Group {
                if query.trimmingCharacters(in: .whitespaces).isEmpty { content } else { SearchResults(text: query) }
            }
                .navigationTitle("Chat")
                // the screens opened from here (a conversation) get the system's back button without "Chat" beside it:
                // just the arrow. Set on the list's own bar item (the editor role did it too, but moved "Chat" off the middle)
                .background(MinimalBackButton())
                // the search field under the title, as in Messages / Telegram: shown at the top of the list,
                // it slides away when scrolling and comes back when the list is pulled down (system Liquid Glass)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic),
                            prompt: Text("Tìm kiếm"))
                .toolbar { toolbar }
                .chatDestinations()
                .refreshable { await chat.refresh() }
                .errorAlert($error)
                .sheet(item: $tagging) { c in TagPickerSheet(conversation: c) }
                .sensoryFeedback(.success, trigger: readAll)
        }
    }

    @ViewBuilder private var content: some View {
        if chat.locked {
            LockedView()
        } else if chat.conversations.isEmpty {
            // still loading, or not asked yet (the app has just opened and is still signing in): never "no channel"
            // before the server has answered
            if chat.loading || chat.error == nil && (chat.updatedAt == nil || !chat.channelsLoaded) {
                InboxSkeleton()
            } else if let error = chat.error {
                EmptyState(title: "Không tải được", symbol: "wifi.exclamationmark", text: error,
                           action: EmptyAction(title: "Thử lại", symbol: "arrow.clockwise") { Task { await chat.refresh() } })
            } else if chat.channels.isEmpty {
                EmptyState(title: "Chưa kết nối kênh nào", symbol: "bubble.left.and.bubble.right",
                           text: String(localized: "Kết nối Facebook Page, Telegram hoặc Zalo để nhận tin nhắn ở đây.", bundle: .app),
                           action: EmptyAction(title: "Kết nối kênh", symbol: "link.badge.plus") { router.chatPath.append(.connections) })
            } else if chat.filter.isNarrowed {
                EmptyState(title: "Không có hội thoại phù hợp", symbol: "line.3.horizontal.decrease.circle",
                           action: EmptyAction(title: "Bỏ lọc", symbol: "xmark.circle") { chat.filter = InboxFilter() })
            } else {
                EmptyState(title: "Chưa có tin nhắn", symbol: "tray",
                           text: String(localized: "Tin nhắn mới của khách sẽ hiện ở đây.", bundle: .app))
            }
        } else {
            list
        }
    }

    private var list: some View {
        List {
            if chat.live == .offline, chat.updatedAt != nil {
                Label("Đang chờ kết nối mạng…", systemImage: "wifi.slash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
            let showsHidden = !chat.hidden.isEmpty && !chat.filter.isNarrowed
            if showsHidden {
                HiddenChatsRow()
                    .listRowSeparator(.hidden, edges: .top) // the list starts without a line, as in Messages
            }
            ForEach(chat.conversations) { c in
                ConversationLink(conversation: c)
                // lines only between rows (as in Messages): none above the first, none below the last
                .listRowSeparator(!showsHidden && c.id == chat.conversations.first?.id ? .hidden : .automatic, edges: .top)
                .listRowSeparator(c.id == chat.conversations.last?.id ? .hidden : .automatic, edges: .bottom)
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    if c.unread > 0 {
                        Button { Task { await chat.markRead(c.id) } } label: {
                            Label("Đã đọc", systemImage: "envelope.open.fill")
                        }
                        .tint(.blue)
                    }
                    Button { act { try await chat.setPinned(c, !c.isPinned) } } label: {
                        Label(c.isPinned ? "Bỏ ghim" : "Ghim", systemImage: c.isPinned ? "pin.slash.fill" : "pin.fill")
                    }
                    .tint(.orange)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button { act { try await chat.setHidden(c, !c.isHidden) } } label: {
                        Label(c.isHidden ? "Hiện lại" : "Ẩn", systemImage: c.isHidden ? "eye.fill" : "eye.slash.fill")
                    }
                    .tint(.gray)
                    Button { act { try await chat.setMuted(c, !c.isMuted) } } label: {
                        Label(c.isMuted ? "Bật thông báo" : "Tắt thông báo",
                              systemImage: c.isMuted ? "bell.fill" : "bell.slash.fill")
                    }
                    .tint(.indigo)
                }
                .contextMenu { ConversationActions(conversation: c, tagging: $tagging, error: $error) }
                .onAppear {
                    if c.id == chat.conversations.last?.id { Task { await chat.loadMore() } }
                }
            }
            if chat.loadingMore {
                ProgressView().frame(maxWidth: .infinity).listRowSeparator(.hidden).padding(.vertical, Space.s)
            }
        }
        .listStyle(.plain)
        .animation(.smooth, value: chat.conversations.map(\.id))
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            FilterMenu()
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    act { _ = try await chat.markAllRead(); readAll += 1 }
                } label: {
                    Label("Đánh dấu đã đọc tất cả", systemImage: "checkmark.message")
                }
                .disabled(chat.locked)
                Divider()
                NavigationLink(value: ChatRoute.connections) { Label("Kết nối kênh", systemImage: "link") }
                NavigationLink(value: ChatRoute.tags) { Label("Quản lý tag", systemImage: "tag") }
            } label: {
                Label("Thêm", systemImage: "ellipsis")
            }
        }
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { if !error.isCancellation { self.error = error.shownText } }
        }
    }
}

/// Which conversations the inbox lists: a quick view, some channels, a tag.
struct FilterMenu: View {
    @Environment(ChatStore.self) private var chat

    var body: some View {
        @Bindable var chat = chat
        Menu {
            Picker("Hiển thị", selection: $chat.filter.show) {
                Label("Tất cả", systemImage: "tray").tag(InboxFilter.Show.all)
                Label("Chưa đọc", systemImage: "envelope.badge").tag(InboxFilter.Show.unread)
                Label("Chờ trả lời", systemImage: "clock").tag(InboxFilter.Show.waiting)
            }
            let shown = chat.channels.filter(\.isShown)
            if shown.count > 1 {
                Menu {
                    ForEach(shown) { ch in
                        Toggle(isOn: Binding(
                            get: { chat.filter.channels.contains(ch.id) },
                            set: { on in
                                if on { chat.filter.channels.insert(ch.id) } else { chat.filter.channels.remove(ch.id) }
                            })
                        ) {
                            Text(verbatim: "\(ch.name) · \(ch.provider.title)")
                        }
                    }
                } label: {
                    Label("Kênh", systemImage: "bubble.left.and.bubble.right")
                }
            }
            if !chat.tags.isEmpty {
                Picker(selection: $chat.filter.tag) {
                    Text("Mọi tag").tag(String?.none)
                    ForEach(chat.tags) { t in Text(t.name).tag(Optional(t.id)) }
                } label: {
                    Label("Tag", systemImage: "tag")
                }
                .pickerStyle(.menu)
            }
            if chat.filter.isNarrowed {
                Divider()
                Button(role: .destructive) { chat.filter = InboxFilter() } label: {
                    Label("Bỏ lọc", systemImage: "xmark.circle")
                }
            }
        } label: {
            Label("Lọc", systemImage: chat.filter.isNarrowed
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}

/// The actions of a conversation (long press in the list, the menu of the open conversation).
struct ConversationActions: View {
    let conversation: Conversation
    @Binding var tagging: Conversation?
    @Binding var error: String?
    @Environment(ChatStore.self) private var chat

    var body: some View {
        let c = conversation
        Button { act { try await chat.setPinned(c, !c.isPinned) } } label: {
            Label(c.isPinned ? "Bỏ ghim" : "Ghim lên đầu", systemImage: c.isPinned ? "pin.slash" : "pin")
        }
        Button { tagging = c } label: { Label("Gắn tag", systemImage: "tag") }
        Button { act { try await chat.setMuted(c, !c.isMuted) } } label: {
            Label(c.isMuted ? "Bật thông báo" : "Tắt thông báo", systemImage: c.isMuted ? "bell" : "bell.slash")
        }
        Button { act { try await chat.setLocked(c, !c.isLocked) } } label: {
            Label(c.isLocked ? "Cho phép trả lời" : "Tạm chặn trả lời", systemImage: c.isLocked ? "lock.open" : "lock")
        }
        Divider()
        Button(role: c.isHidden ? nil : .destructive) { act { try await chat.setHidden(c, !c.isHidden) } } label: {
            Label(c.isHidden ? "Hiện lại trong hộp thư" : "Ẩn khỏi hộp thư", systemImage: c.isHidden ? "eye" : "eye.slash")
        }
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { if !error.isCancellation { self.error = error.shownText } }
        }
    }
}

/// A conversation of a list, opening it: a line under it from the name on and no chevron (like Messages), the same room above
/// and below it (8 pt) and the screen's 16 pt gutter on both sides.
struct ConversationLink: View {
    let conversation: Conversation
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button {
            router.chatPath.append(.conversation(conversation.id))
        } label: {
            ConversationRow(conversation: conversation)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: Space.s + Space.xxs, leading: Space.l, bottom: Space.s + Space.xxs, trailing: Space.l))
        // a line between conversations, like Messages: from under the name to the edge, not under the picture
        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] + Size.rowAvatar + Space.m }
    }
}

/// One conversation in the list: the picture centered on the text beside it.
struct ConversationRow: View {
    let conversation: Conversation
    @Environment(ChatStore.self) private var chat

    var body: some View {
        let c = conversation
        let unread = c.unread > 0
        HStack(alignment: .center, spacing: Space.m) {
            Avatar(name: c.customer.name, url: c.customer.pictureUrl, size: Size.rowAvatar)
                // the platform on the picture's top left corner, ringed with the background so it stands off it
                .overlay(alignment: .topLeading) {
                    if let p = chat.channel(c.channelId)?.provider {
                        ProviderMark(provider: p, size: Space.l, ring: true).offset(x: -Space.xxs, y: -Space.xxs)
                    }
                }
            VStack(alignment: .leading, spacing: Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    if c.isGroup {
                        Image(systemName: "person.2.fill").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(c.customer.name)
                        .font(.body.weight(unread ? .bold : .semibold))
                        .lineLimit(1)
                    Spacer(minLength: Space.xs)
                    if c.isPinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.orange) }
                    if c.isMuted { Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(.secondary) }
                    Text(When.short(c.lastMessageAt))
                        .font(.subheadline)
                        .foregroundStyle(unread ? Color.accentColor : .secondary)
                        .monospacedDigit()
                }
                HStack(alignment: .top, spacing: Space.s) {
                    preview
                        .font(.subheadline)
                        .foregroundStyle(unread ? .primary : .secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if unread {
                        Text(c.unread > 99 ? "99+" : "\(c.unread)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, Space.xs + Space.xxs)
                            .frame(minWidth: Size.dot + Space.s, minHeight: Size.dot + Space.s)
                            .background(c.isMuted ? Color.gray : Color.accentColor, in: .capsule)
                    }
                }
                let tags = c.tagIds.compactMap(chat.tag)
                if !tags.isEmpty {
                    HStack(spacing: Space.xs) { ForEach(tags.prefix(3)) { TagChip(tag: $0) } }
                        .padding(.top, Space.xxs)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var preview: some View {
        let c = conversation
        if let match = c.match {
            Text(match)
        } else if c.lastDirection == "out" {
            Text("Bạn: \(c.lastText)")
        } else {
            Text(c.lastText)
        }
    }
}

/// The screens pushed from Chat (and from Settings).
extension View {
    func chatDestinations() -> some View {
        navigationDestination(for: ChatRoute.self) { route in
            switch route {
            case .conversation(let id): ThreadScreen(conversationId: id)
            case .connections: ConnectionsScreen()
            case .tags: TagsScreen()
            case .plan: PlanScreen()
            case .hidden: HiddenChatsScreen()
            }
        }
    }
}

/// The list while it loads for the first time: rows shaped like conversations, drawn by the system as placeholders
/// (`redacted(reason: .placeholder)`, as Apple's apps and widgets do), not a spinner on an empty screen.
private struct InboxSkeleton: View {
    /// Lengths (in letters) of each row's name and last message: different, so it looks like a real list.
    /// Enough rows for the tallest screen (iPad included): the list below them is cut, never an empty bottom.
    private let rows = Array(repeating: [(14, 26), (19, 40), (9, 14), (15, 30), (10, 28), (13, 17), (12, 44), (8, 6)],
                             count: 3).flatMap { $0 }

    var body: some View {
        List(rows.indices, id: \.self) { i in
            HStack(spacing: Space.m) {
                Circle()
                    .fill(Color(.systemFill))
                    .frame(width: Size.rowAvatar, height: Size.rowAvatar)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    HStack {
                        Text(verbatim: String(repeating: "a", count: rows[i].0)).font(.headline)
                        Spacer()
                        Text(verbatim: "12:00").font(.subheadline)
                    }
                    Text(verbatim: String(repeating: "a", count: rows[i].1)).font(.subheadline).lineLimit(1)
                }
            }
            .listRowInsets(EdgeInsets(top: Space.s + Space.xxs, leading: Space.l, bottom: Space.s + Space.xxs, trailing: Space.l))
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .redacted(reason: .placeholder)
        .scrollDisabled(true)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Đang tải"))
    }
}

/// Makes the back button of the screens opened from the one it is placed in the system's arrow alone, without that
/// screen's title beside it (`UINavigationItem.backButtonDisplayMode = .minimal`, which SwiftUI has no modifier for;
/// the editor role sets it too, but also moves the title to the left).
private struct MinimalBackButton: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.apply() }

    final class Controller: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply()
        }

        /// The screen's own controller in the navigation stack: the ancestor whose parent is the navigation controller.
        func apply() {
            var vc: UIViewController? = self
            while let current = vc, !(current.parent is UINavigationController) { vc = current.parent }
            vc?.navigationItem.backButtonDisplayMode = .minimal
        }
    }
}
