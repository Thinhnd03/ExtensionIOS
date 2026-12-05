import SwiftUI

/// "Đoạn chat đã ẩn" at the top of the inbox, like Telegram's archive: who is in it, how many. Opening it asks for
/// Face ID (or the iPhone's passcode).
struct HiddenChatsRow: View {
    @Environment(ChatStore.self) private var chat
    @Environment(AppRouter.self) private var router
    @State private var refused = 0

    var body: some View {
        Button(action: open) {
            HStack(alignment: .center, spacing: Space.m) {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: Size.rowAvatar, height: Size.rowAvatar)
                    .background(Color.gray.gradient, in: .circle)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    HStack(spacing: Space.xs) {
                        Text("Đoạn chat đã ẩn").font(.body.weight(.semibold))
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(chat.hidden.map(\.customer.name).joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: chat.hiddenMore ? "\(chat.hidden.count)+" : "\(chat.hidden.count)")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, Space.xs + Space.xxs)
                    .frame(minWidth: Size.dot + Space.s, minHeight: Size.dot + Space.s)
                    .background(Color.gray, in: .capsule)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: Space.s + Space.xxs, leading: Space.l, bottom: Space.s + Space.xxs, trailing: Space.l))
        // a line between conversations, like Messages: from under the name to the edge, not under the picture
        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] + Size.rowAvatar + Space.m }
        .sensoryFeedback(.error, trigger: refused)
        .accessibilityHint(Text("Cần Face ID hoặc mật khẩu máy để mở"))
    }

    private func open() {
        Task {
            if await DeviceLock.unlock(reason: String(localized: "Mở các đoạn chat đã ẩn", bundle: .app)) {
                router.chatPath.append(.hidden)
            } else {
                refused += 1
            }
        }
    }
}

/// The hidden conversations, newest first. Leaving the app closes this screen: Face ID again next time.
struct HiddenChatsScreen: View {
    @Environment(ChatStore.self) private var chat
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var phase
    @State private var list: [Conversation] = []
    @State private var next: String?
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        Group {
            if loading, list.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if list.isEmpty {
                EmptyState(title: "Không còn đoạn chat nào bị ẩn", symbol: "eye")
            } else {
                List {
                    ForEach(list) { c in
                        ConversationLink(conversation: c)
                            .listRowSeparator(c.id == list.first?.id ? .hidden : .automatic, edges: .top)
                            .listRowSeparator(c.id == list.last?.id ? .hidden : .automatic, edges: .bottom)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button { show(c) } label: { Label("Hiện lại", systemImage: "eye.fill") }
                                    .tint(.blue)
                            }
                            .onAppear {
                                if c.id == list.last?.id { Task { await load(more: true) } }
                            }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Đoạn chat đã ẩn")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(more: false) }
        .task { await load(more: false) }
        .onChange(of: chat.hidden) { _, now in
            // shown again (here or elsewhere) or a new hidden one: follow the store's list
            let ids = Set(now.map(\.id))
            list.removeAll { !ids.contains($0.id) }
            for c in now where !list.contains(where: { $0.id == c.id }) { list.insert(c, at: 0) }
        }
        .onChange(of: phase) { _, now in
            if now == .background, let i = router.chatPath.firstIndex(of: .hidden) {
                router.chatPath.removeSubrange(i...)
            }
        }
        .errorAlert($error)
    }

    private func load(more: Bool) async {
        struct Answer: Decodable { var conversations: [Conversation]; var next: String? }
        if more, next == nil { return }
        var filter = InboxFilter()
        filter.show = .hidden
        var query = filter.query()
        if more, let next { query.append(.init(name: "before", value: next)) }
        defer { loading = false }
        do {
            let a: Answer = try await chat.api.send("GET", "chat/conversations", query: query)
            list = more ? list + a.conversations.filter { c in !list.contains { $0.id == c.id } } : a.conversations
            next = a.next
        } catch {
            if !error.isCancellation { self.error = error.shownText }
        }
    }

    private func show(_ c: Conversation) {
        Task {
            do {
                try await chat.setHidden(c, false)
                list.removeAll { $0.id == c.id }
            } catch {
                self.error = error.shownText
            }
        }
    }
}
