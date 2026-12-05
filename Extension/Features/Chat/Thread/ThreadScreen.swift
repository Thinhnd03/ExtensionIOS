import PhotosUI
import QuickLook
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
    /// Quick Look (the system's viewer): the file shown, and the conversation's other pictures and videos to swipe to.
    @State private var preview: URL?
    @State private var previewFiles: [URL] = []
    @State private var opening = false
    /// The screen's place in the window (its width: the most the name's capsule may take; its middle: where the
    /// capsule belongs).
    @State private var screen: CGRect = .zero
    /// How far the capsule is moved to sit in the screen's middle, when the bar has put it off the middle.
    @State private var titleShift: CGFloat = 0
    /// The capsule's middle in the window as the bar placed it (without the shift).
    @State private var titleMidX: CGFloat = 0
    /// The wait before the capsule is moved to the middle (started again at each move of the bar's).
    @State private var centering: Task<Void, Never>?

    var body: some View {
        Group {
            if let model {
                ThreadContent(model: model, viewing: $viewing)
            } else {
                ProgressView()
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { screen = $0; center() }
        // Like Telegram, on the system's bar: its back button; the name in a glass capsule in the middle, as wide as the
        // name (a tap: the conversation's details); the picture in a round glass of the back button's size (a tap:
        // the options). The bar's own glass made it an oval of about 57 x 44 pt (it pads any drawn content on both
        // sides), wider than the back button: the name, in the screen's middle, then touched it.
        // The bar offers its middle a different width before and after a swipe back that is let go (a little more
        // after): the name showed a letter or two more, or ran under the picture. So the capsule takes no width
        // from the bar at all: its own size (the name's, at most the room between the two buttons), always the same.
        // And after such a swipe the bar may also leave it a little to the right: so, once the bar has stopped moving
        // it for a moment, a capsule a little off the middle slides back there. Not while a swipe moves it (it moves
        // all the time, and far): moving it then fought the swipe (it went left first, then followed late).
        // The back button stays the system's own.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { showInfo = true } label: { titleView }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .fixedSize() // its own size, whatever width the bar offers
                    .offset(x: titleShift)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { titleMidX = $0; center() }
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Xem thông tin hội thoại", systemImage: "info.circle") { showInfo = true }
                    if let c = model?.conversation {
                        ConversationActions(conversation: c, tagging: $tagging, error: $actionError)
                    }
                } label: {
                    Avatar(name: model?.conversation?.customer.name ?? "",
                           url: model?.conversation?.customer.pictureUrl, size: Size.control - 2 * Space.xs)
                        .frame(width: Size.control, height: Size.control) // a circle as big as the back button
                        .contentShape(.circle)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(Text("Tuỳ chọn"))
            }
            .sharedBackgroundVisibility(.hidden) // its own round glass, not the bar's oval
        }
        .toolbarVisibility(.hidden, for: .tabBar) // no menu in a conversation
        .sheet(item: $tagging) { c in TagPickerSheet(conversation: c) }
        .sheet(isPresented: $showInfo) {
            if let model { ConversationInfoSheet(model: model, tagging: $tagging) }
        }
        // a picture or video tapped: downloaded once, then shown in Quick Look, the system's viewer
        .onChange(of: viewing) { _, item in
            guard let item else { return }
            viewing = nil
            Task { await open(item) }
        }
        .quickLookPreview($preview, in: previewFiles)
        .onChange(of: preview) { _, shown in
            if shown == nil { AppAudio.ambient() } // back to GIFs that never stop another app's music
        }
        .overlay {
            if opening {
                ProgressView()
                    .controlSize(.large)
                    .padding(Space.xl)
                    .glassEffect(.regular, in: .rect(cornerRadius: Radius.card, style: .continuous))
            }
        }
        .errorAlert($actionError)
        .task {
            if model == nil { model = ThreadModel(conversationId: conversationId, store: chat) }
            await model?.start()
        }
        .onDisappear { model?.stop(); centering?.cancel() }
    }

    private func open(_ item: MediaItem) async {
        opening = true
        defer { opening = false }
        do {
            let file = try await MediaCache.file(for: item)
            var files = MediaCache.downloaded(in: model?.messages ?? [])
            if !files.contains(file) { files.append(file) }
            previewFiles = files
            AppAudio.playback() // a video's sound plays, even with the silent switch on
            preview = file
        } catch {
            if !error.isCancellation { actionError = String(localized: "Không mở được ảnh hoặc video này.", bundle: .app) }
        }
    }

    /// The widest the name's capsule may be (infinite until the screen's width is known).
    private var maxTitle: CGFloat {
        screen.width > 0 ? max(0, screen.width - 2 * (Space.l + Size.control + Space.m)) : .infinity
    }

    /// The capsule, from where the bar put it, slid to the screen's middle: once the bar has left it in the same
    /// place for 0.3 s, and only when it is a little off (a swipe back let go), never while a swipe moves it.
    private func center() {
        centering?.cancel()
        guard screen.width > 0, titleMidX > 0 else { return }
        centering = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, abs(screen.minX) < 0.5 else { return }
            let shift = (screen.midX - titleMidX).rounded()
            guard abs(shift - titleShift) >= 0.5, abs(shift) <= Space.xl else { return }
            withAnimation(.smooth) { titleShift = shift }
        }
    }

    /// The name (a group's mark before it, a muted conversation's bell after it) and, under it, the
    /// platform's logo and the account answering.
    private var titleView: some View {
        let c = model?.conversation
        return VStack(spacing: 0) {
            HStack(spacing: Space.xs) {
                // a group: its mark before the name (as in the list)
                if c?.isGroup == true {
                    Image(systemName: "person.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text("Nhóm"))
                }
                Text(verbatim: c?.customer.name ?? "")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if c?.isMuted == true {
                    Image(systemName: "bell.slash.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let ch = model?.channel {
                HStack(spacing: Space.xxs) {
                    ProviderMark(provider: ch.provider, size: Space.m)
                    Text(verbatim: ch.name) // the logo says the platform
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.horizontal, Space.xl) // room on both sides of the text, never tight against the glass
        .frame(minHeight: Size.control)
        // a short name still gets a capsule of some width (4 buttons' worth, centred text); at most the room between
        // the back button and the picture (44 pt each, the bar's 16 pt margins, 12 pt gaps)
        .frame(minWidth: min(4 * Size.control, maxTitle), maxWidth: maxTitle)
        .contentShape(.capsule)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Xem thông tin hội thoại"))
    }
}

/// The messages and the composer.
private struct ThreadContent: View {
    @Bindable var model: ThreadModel
    @Binding var viewing: MediaItem?

    @Environment(ChatStore.self) private var chat
    @State private var sent = 0
    @AppStorage(ChatWallpaper.key) private var wallpaperRaw = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var position = ScrollPosition(edge: .bottom)
    /// Scrolled up, away from the newest message: the button that goes back down shows.
    @State private var awayFromBottom = false
    /// Messages from the customer that came while scrolled up (the count on that button).
    @State private var newBelow = 0
    /// How far up from the newest message the view may be before the button back down shows.
    private static let nearBottom: CGFloat = 160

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
                            .padding(.horizontal, Space.s)
                            .padding(.vertical, Space.xxs)
                            .glassEffect(.regular, in: .capsule) // reads on any wallpaper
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
            // the last stretch of the conversation: while any of it shows, this is "at the newest message". Seen by
            // the scroll view itself, so the keyboard (which shrinks the view) or the composer do not fool it.
            .overlay(alignment: .bottom) {
                Color.clear
                    .frame(height: Self.nearBottom)
                    .allowsHitTesting(false)
                    .onScrollVisibilityChange(threshold: 0.01) { shown in
                        withAnimation(.smooth(duration: 0.25)) { awayFromBottom = !shown }
                        if shown { newBelow = 0 }
                    }
            }
        }
        // opens at the newest message and stays there: pictures and videos that load later, and new messages,
        // grow the content from the bottom instead of pushing the view up
        // the wallpaper (Cài đặt → Giao diện), still while the messages scroll
        .background {
            WallpaperView(wallpaper: ChatWallpaper.decode(wallpaperRaw))
                .ignoresSafeArea()
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .scrollPosition($position)
        .onChange(of: model.messages.last?.id) { _, _ in
            if awayFromBottom, model.messages.last?.direction == "in" { newBelow += 1 }
        }
        .onChange(of: sent) { _, _ in toBottom() }
        .overlay {
            if model.loading, model.messages.isEmpty { ProgressView() }
        }
        .overlay(alignment: .bottomTrailing) {
            if awayFromBottom {
                ToBottomButton(count: newBelow, action: toBottom)
                    .padding(.trailing, Space.l)
                    .padding(.bottom, Space.s)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .safeAreaBar(edge: .bottom) {
            Composer(model: model, sent: $sent, picked: $picked)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sent)
        .errorAlert($model.error)
    }

    private func toBottom() {
        withAnimation(.smooth) { position.scrollTo(edge: .bottom) }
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

/// Back to the newest message (shown while scrolled up), like Telegram: a round glass button with a chevron, the
/// number of the customer's new messages above it.
private struct ToBottomButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.down")
                .font(.headline)
                .frame(width: Size.control, height: Size.control)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .overlay(alignment: .top) {
            if count > 0 {
                Text(verbatim: count > 99 ? "99+" : String(count))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, Space.xs)
                    .frame(minWidth: Size.dot * 1.5, minHeight: Size.dot * 1.5)
                    .background(Color.accentColor, in: .capsule)
                    .offset(y: -Space.s)
            }
        }
        .accessibilityLabel(Text("Xuống tin nhắn mới nhất"))
    }
}
