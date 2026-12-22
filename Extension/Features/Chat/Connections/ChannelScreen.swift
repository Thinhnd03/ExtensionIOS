import SwiftUI

/// One channel: read its latest messages again, show or hide it in the inbox, Zalo's own actions, disconnect.
struct ChannelScreen: View {
    let channelId: String

    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss
    @State private var syncing = false
    @State private var reopening = false
    @State private var history: ZaloHistory?
    @State private var asking = false
    @State private var confirmDisconnect = false
    @State private var info: String?
    @State private var error: String?
    @State private var done = 0

    var body: some View {
        if let ch = chat.channel(channelId) {
            List {
                Section {
                    HStack(spacing: Space.m) {
                        Avatar(name: ch.name, url: ch.pictureUrl, size: Size.profile)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(ch.name).font(.title3.weight(.semibold))
                            Label { Text(verbatim: ch.provider.title) } icon: { ProviderMark(provider: ch.provider, size: 16) }
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, Space.xs)
                    if !ch.isActive {
                        Label(APIError.text(for: ch.error ?? "TOKEN_EXPIRED"), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    LabeledContent("Kết nối lúc", value: ch.connectedAt.formatted(date: .abbreviated, time: .shortened))
                    if let at = ch.lastSyncAt {
                        LabeledContent("Đồng bộ lần cuối", value: at.formatted(date: .abbreviated, time: .shortened))
                    }
                }

                Section {
                    Toggle("Hiện trong hộp thư", isOn: Binding(get: { ch.isShown }, set: { setShown(ch, $0) }))
                } footer: {
                    Text("Kênh bị ẩn vẫn nhận tin, chỉ không hiện trong hộp thư và khi tìm kiếm.")
                }

                Section {
                    if ch.provider == .zalo, !ch.isActive {
                        Button(action: reopen) {
                            HStack(spacing: Space.s) { Label("Mở lại kết nối", systemImage: "arrow.clockwise"); Spacer(); if reopening { ProgressView() } }
                        }
                        .disabled(reopening)
                    }
                    Button(action: sync) {
                        HStack(spacing: Space.s) { Label("Đồng bộ tin mới nhất", systemImage: "arrow.triangle.2.circlepath"); Spacer(); if syncing { ProgressView() } }
                    }
                    .disabled(syncing || !ch.isActive)
                    if ch.provider == .zalo {
                        Button(action: askHistory) {
                            HStack(spacing: Space.s) { Label("Lấy tin cũ từ điện thoại", systemImage: "iphone.and.arrow.forward"); Spacer(); if asking { ProgressView() } }
                        }
                        .disabled(asking || !ch.isActive)
                        if let history { historyLine(history) }
                    }
                } footer: {
                    if ch.provider == .zalo {
                        Text("Đồng bộ đọc lại tin của các nhóm và hội thoại đã có. Lấy tin cũ từ điện thoại xin điện thoại gửi tin nhắn 14 ngày gần nhất: hãy mở Zalo trên điện thoại và bấm đồng ý.")
                    }
                }

                Section {
                    Button("Ngắt kết nối", role: .destructive) { confirmDisconnect = true }
                }
            }
            .navigationTitle(ch.provider.title)
            .navigationBarTitleDisplayMode(.inline)
            .alert("Ngắt kết nối \(ch.name)?", isPresented: $confirmDisconnect) {
                Button("Ngắt kết nối", role: .destructive) { disconnect(ch) }
                Button("Huỷ", role: .cancel) {}
            } message: {
                Text("Mọi hội thoại và tin nhắn của kênh này trong Extension sẽ bị xoá.")
            }
            .alert("Đồng bộ", isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(info ?? "")
            }
            .errorAlert($error)
            .sensoryFeedback(.success, trigger: done)
            .task(id: ch.provider == .zalo) {
                guard ch.provider == .zalo else { return }
                if let h: ZaloHistory = try? await chat.api.send("GET", "chat/channels/\(ch.id)/history"), h.step != "idle" {
                    history = h
                    if ["starting", "confirm", "receiving"].contains(h.step) { await followHistory() }
                }
            }
        } else {
            ContentUnavailableView("Kênh đã được ngắt kết nối", systemImage: "link")
        }
    }

    @ViewBuilder private func historyLine(_ h: ZaloHistory) -> some View {
        switch h.step {
        case "starting": Label("Đang gửi yêu cầu tới điện thoại…", systemImage: "hourglass")
        case "confirm": Label("Mở Zalo trên điện thoại và bấm đồng ý.", systemImage: "iphone.radiowaves.left.and.right")
        case "receiving": Label("Đang nhận tin nhắn từ điện thoại…", systemImage: "arrow.down.circle")
        case "done":
            Label("Đã nhận \(h.messages ?? 0) tin nhắn của \(h.conversations ?? 0) hội thoại.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case "failed":
            Label(APIError.text(for: h.code ?? "GENERIC"), systemImage: "xmark.octagon.fill").foregroundStyle(.red)
        default: EmptyView()
        }
    }

    // ---- actions ----

    private func sync() {
        syncing = true
        Task {
            defer { syncing = false }
            do {
                let r: SyncResult = try await chat.api.send("POST", "chat/channels/\(channelId)/sync")
                chat.upsert(r.channel)
                await chat.loadConversations()
                done += 1
                info = String(localized: "Đã đọc \(r.messages) tin nhắn của \(r.conversations) hội thoại.", bundle: .app)
            } catch {
                self.error = error.shownText
            }
        }
    }

    private func reopen() {
        struct Answer: Decodable { var channel: Channel }
        reopening = true
        Task {
            defer { reopening = false }
            do {
                let a: Answer = try await chat.api.send("POST", "chat/channels/\(channelId)/reopen")
                chat.upsert(a.channel)
                done += 1
            } catch {
                self.error = error.shownText
            }
        }
    }

    private func askHistory() {
        asking = true
        Task {
            do {
                history = try await chat.api.send("POST", "chat/channels/\(channelId)/history")
                await followHistory()
            } catch {
                asking = false
                self.error = error.shownText
            }
        }
    }

    /// Every 3 s until the phone said yes and the messages came (or not).
    private func followHistory() async {
        asking = true
        defer { asking = false }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3))
            guard let h: ZaloHistory = try? await chat.api.send("GET", "chat/channels/\(channelId)/history") else { continue }
            history = h
            if h.step == "done" {
                done += 1
                await chat.loadConversations()
                return
            }
            if h.step == "failed" || h.step == "idle" { return }
        }
    }

    private func setShown(_ ch: Channel, _ on: Bool) {
        var ids = Set(chat.channels.filter(\.isShown).map(\.id))
        if on { ids.insert(ch.id) } else { ids.remove(ch.id) }
        guard !ids.isEmpty else {
            error = String(localized: "Hộp thư cần hiện ít nhất một kênh.", bundle: .app)
            return
        }
        Task {
            do { try await chat.setShown(ids) } catch { self.error = error.shownText }
        }
    }

    private func disconnect(_ ch: Channel) {
        Task {
            do {
                let _: Empty = try await chat.api.send("DELETE", "chat/channels/\(ch.id)")
                chat.removeChannel(ch.id)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
