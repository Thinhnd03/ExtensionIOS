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
            if chat.loading {
                ProgressView()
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
            if !chat.hidden.isEmpty, !chat.filter.isNarrowed {
                HiddenChatsRow()
            }
            ForEach(chat.conversations) { c in
                ConversationLink(conversation: c)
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
                // a long press, as in Messages: the last messages above the menu
                .contextMenu {
                    ConversationActions(conversation: c, tagging: $tagging, error: $error)
                } preview: {
                    ConversationPeek(conversation: c)
                }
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

/// A conversation of a list, opening it: no separator lines and no chevron (like Messenger), the same room above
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
        .listRowSeparator(.hidden)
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
            Avatar(name: c.customer.name, url: c.customer.pictureUrl, size: 56)
                // the platform on the picture's top left corner, ringed with the background so it stands off it
                .overlay(alignment: .topLeading) {
                    if let p = chat.channel(c.channelId)?.provider {
                        ProviderMark(provider: p, size: 18, ring: true).offset(x: -Space.xxs, y: -Space.xxs)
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
