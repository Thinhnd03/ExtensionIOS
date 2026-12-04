import SwiftUI

/// One conversation, like Messages: bubbles grouped by sender and day, the composer floating on Liquid Glass at
/// the bottom, the customer's name and picture in the middle of the bar.
struct ThreadScreen: View {
    let conversationId: String

    @Environment(ChatStore.self) private var chat
    @State private var model: ThreadModel?
    @State private var tagging: Conversation?
    @State private var actionError: String?
    @State private var showInfo = false
    @State private var viewing: MediaItem?
    @Namespace private var media

    var body: some View {
        Group {
            if let model {
                ThreadContent(model: model, viewing: $viewing, media: media)
            } else {
                ProgressView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { showInfo = true } label: { titleView }
                    .buttonStyle(.plain)
            }
            if let c = model?.conversation {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ConversationActions(conversation: c, tagging: $tagging, error: $actionError)
                    } label: {
                        Label("Tuỳ chọn", systemImage: "ellipsis")
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $tagging) { c in TagPickerSheet(conversation: c) }
        .sheet(isPresented: $showInfo) {
            if let model { ConversationInfoSheet(model: model, tagging: $tagging) }
        }
        .fullScreenCover(item: $viewing) { item in
            MediaViewer(item: item)
                .navigationTransition(.zoom(sourceID: item.id, in: media))
        }
        .errorAlert($actionError)
        .task {
            if model == nil { model = ThreadModel(conversationId: conversationId, store: chat) }
            await model?.start()
        }
        .onDisappear { model?.stop() }
    }

    private var titleView: some View {
        let c = model?.conversation
        return VStack(spacing: Space.xxs) {
            Avatar(name: c?.customer.name ?? "", url: c?.customer.pictureUrl, size: 30)
            HStack(spacing: Space.xxs) {
                Text(c?.customer.name ?? "")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, Space.xxs)
        .accessibilityLabel(Text(c?.customer.name ?? ""))
        .accessibilityHint(Text("Xem thông tin hội thoại"))
    }
}

/// The messages and the composer.
private struct ThreadContent: View {
    @Bindable var model: ThreadModel
    @Binding var viewing: MediaItem?
    let media: Namespace.ID

    @Environment(ChatStore.self) private var chat
    @State private var sent = 0

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if model.next != nil {
                    ProgressView()
                        .padding(.vertical, Space.m)
                        .onAppear { Task { await model.loadOlder() } }
                }
                ForEach(rows) { row in
                    switch row.kind {
                    case .day(let date):
                        Text(When.day(date))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.top, Space.l)
                            .padding(.bottom, Space.s)
                    case .message(let m, let first, let last):
                        MessageBubble(
                            message: m,
                            isGroup: model.conversation?.isGroup ?? false,
                            first: first,
                            last: last,
                            seen: m.id == seenId,
                            canQuote: model.provider.canQuote && !(model.conversation?.isReadOnly ?? false),
                            media: media,
                            viewing: $viewing,
                            onReply: { model.replyTo = m },
                            onRetry: { Task { await model.retry(m) } },
                            onDiscard: { model.discard(m) },
                            onRefresh: { Task { await model.refreshLinks(m) } })
                        .padding(.top, first ? Space.s : Space.xxs)
                        .id(m.id)
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.bottom, Space.s)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if model.loading, model.messages.isEmpty { ProgressView() }
        }
        .safeAreaBar(edge: .bottom) {
            Composer(model: model, sent: $sent)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sent)
        .errorAlert($model.error)
    }

    /// The last answer the customer has seen ("Đã xem").
    private var seenId: String? {
        guard let readAt = model.conversation?.readAt else { return nil }
        return model.messages.last { $0.isOut && $0.pending == nil && $0.sentAt <= readAt }?.id
    }

    private struct Row: Identifiable {
        enum Kind { case day(Date), message(Message, first: Bool, last: Bool) }
        let id: String
        let kind: Kind
    }

    /// Day lines and the messages, each knowing whether it starts / ends a run of the same sender (bubble shapes).
    private var rows: [Row] {
        let list = model.messages
        let cal = Calendar.current
        var out: [Row] = []
        out.reserveCapacity(list.count + 8)
        for (i, m) in list.enumerated() {
            let prev = i > 0 ? list[i - 1] : nil
            let next = i + 1 < list.count ? list[i + 1] : nil
            let newDay = prev.map { !cal.isDate($0.sentAt, inSameDayAs: m.sentAt) } ?? true
            if newDay { out.append(Row(id: "day-\(m.id)", kind: .day(m.sentAt))) }
            let first = newDay || !Self.sameRun(prev, m)
            let last = next.map { !cal.isDate($0.sentAt, inSameDayAs: m.sentAt) || !Self.sameRun(m, $0) } ?? true
            out.append(Row(id: m.id, kind: .message(m, first: first, last: last)))
        }
        return out
    }

    /// Two messages in a row from the same side (and sender, in a group), less than 5 minutes apart.
    private static func sameRun(_ a: Message?, _ b: Message) -> Bool {
        guard let a else { return false }
        return a.direction == b.direction && a.sender?.id == b.sender?.id && b.sentAt.timeIntervalSince(a.sentAt) < 300
    }
}

/// The customer, the channel, the conversation's tags and settings.
private struct ConversationInfoSheet: View {
    let model: ThreadModel
    @Binding var tagging: Conversation?
    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        NavigationStack {
            if let c = model.conversation {
                List {
                    Section {
                        VStack(spacing: Space.s) {
                            Avatar(name: c.customer.name, url: c.customer.pictureUrl, size: 88)
                            Text(c.customer.name).font(.title2.bold()).multilineTextAlignment(.center)
                            if let ch = model.channel {
                                Label {
                                    Text(verbatim: "\(ch.provider.title) · \(ch.name)")
                                } icon: {
                                    ProviderMark(provider: ch.provider, size: 16)
                                }
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                    }
                    Section("Tag") {
                        let tags = c.tagIds.compactMap(chat.tag)
                        if tags.isEmpty {
                            Text("Chưa gắn tag").foregroundStyle(.secondary)
                        } else {
                            ForEach(tags) { t in Label { Text(t.name) } icon: { Circle().fill(Color(hex: t.color)).frame(width: Size.dot, height: Size.dot) } }
                        }
                        Button("Gắn tag") {
                            dismiss()
                            tagging = c
                        }
                    }
                    Section {
                        Toggle("Ghim lên đầu", isOn: binding(c.isPinned) { try await chat.setPinned(c, $0) })
                        Toggle("Tắt thông báo", isOn: binding(c.isMuted) { try await chat.setMuted(c, $0) })
                        Toggle("Tạm chặn trả lời", isOn: binding(c.isLocked) { try await chat.setLocked(c, $0) })
                        Toggle("Ẩn khỏi hộp thư", isOn: binding(c.isHidden) { try await chat.setHidden(c, $0) })
                    } footer: {
                        Text("Chặn trả lời giúp tránh gửi nhầm. Hội thoại bị ẩn sẽ hiện lại khi khách nhắn, trừ khi đã tắt thông báo.")
                    }
                    if c.isGroup {
                        Section {
                            Text("Tin nhắn nhóm được giữ 10 ngày.").foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle("Thông tin")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .errorAlert($error)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func binding(_ value: Bool, _ set: @escaping (Bool) async throws -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: { on in
            Task {
                do { try await set(on) } catch { self.error = error.shownText }
            }
        })
    }
}
