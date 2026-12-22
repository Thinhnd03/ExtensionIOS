import SwiftUI

/// Chat's inbox: every conversation of the channels shown, newest first (pinned ones on top), like Messages. Its
/// "Trang chủ" floats in the bottom corner (only here, not over a conversation's composer).
struct InboxScreen: View {
    @Environment(ChatStore.self) private var chat
    @Environment(AppRouter.self) private var router
    @State private var error: String?
    @State private var tagging: Conversation?
    @State private var readAll = 0
    @State private var query = ""
    @State private var confirmHome = false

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
                // the unread count under the title (Chat has no menu bar to carry it)
                .navigationSubtitle(chat.unreadTotal > 0 ? Text("\(chat.unreadTotal) chưa đọc") : Text(verbatim: ""))
                // "Trang chủ": a tap asks, held it leaves at once; the list's end stays clear of it
                .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                    ChatHomeButton(ask: { confirmHome = true }, leave: { router.goHome() })
                        .padding(.trailing, Space.l)
                        .padding(.bottom, Space.s)
                }
                .alert("Thoát Chat?", isPresented: $confirmHome) {
                    Button("Về trang chủ") { router.goHome() }
                    Button("Ở lại", role: .cancel) {}
                } message: {
                    Text("Nhấn giữ Trang chủ để thoát ngay, không cần hỏi.")
                }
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
                    .listRowInsets(EdgeInsets(top: Space.s, leading: Space.l, bottom: Space.s, trailing: Space.l))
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
                    HStack(spacing: Space.s) {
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
