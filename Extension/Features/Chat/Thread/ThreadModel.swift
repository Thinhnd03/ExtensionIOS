import Foundation
import Observation

/// One open conversation: its messages (oldest first), older pages on demand, answers sent at once on screen
/// (marked sending, then replaced by the platform's copy; refused ones can be sent again).
@Observable
final class ThreadModel {
    let conversationId: String
    private let store: ChatStore
    private var api: APIClient { store.api }

    private(set) var conversation: Conversation?
    private(set) var messages: [Message] = []
    private(set) var next: String?
    private(set) var loading = false
    private(set) var loadingOlder = false
    var error: String?
    /// The message being answered (Telegram, Zalo).
    var replyTo: Message?

    private var listener: UUID?

    init(conversationId: String, store: ChatStore) {
        self.conversationId = conversationId
        self.store = store
        conversation = store.conversations.first { $0.id == conversationId }
        if let cached = Cache.read([Message].self, "thread.\(conversationId)") { messages = cached }
    }

    var channel: Channel? { conversation.flatMap { store.channel($0.channelId) } }
    var provider: Provider { channel?.provider ?? .facebook }

    /// Facebook answers a customer only for a while after their last message.
    var replyClosed: Bool {
        guard provider == .facebook, let until = conversation?.replyUntil else { return false }
        return until < .now
    }

    func start() async {
        store.openConversationId = conversationId
        if listener == nil { listener = store.listen { [weak self] in self?.apply($0) } }
        await load()
    }

    func stop() {
        if store.openConversationId == conversationId { store.openConversationId = nil }
        if let listener { store.stopListening(listener) }
        listener = nil
    }

    // ---- reading ----

    private struct Page: Decodable { var conversation: Conversation; var messages: [Message]; var next: String? }

    func load() async {
        loading = messages.isEmpty
        defer { loading = false }
        do {
            let page: Page = try await api.send("GET", "chat/conversations/\(conversationId)/messages")
            conversation = page.conversation
            let pending = messages.filter { $0.pending != nil }
            messages = page.messages + pending.filter { p in !page.messages.contains { $0.clientId == p.clientId } }
            next = page.next
            error = nil
            save()
            if page.conversation.unread > 0 { await store.markRead(conversationId) }
        } catch {
            if !error.isCancellation { self.error = error.shownText }
        }
    }

    func loadOlder() async {
        guard let cursor = next, !loadingOlder else { return }
        loadingOlder = true
        defer { loadingOlder = false }
        do {
            let page: Page = try await api.send(
                "GET", "chat/conversations/\(conversationId)/messages", query: [.init(name: "before", value: cursor)])
            let known = Set(messages.map(\.id))
            messages.insert(contentsOf: page.messages.filter { !known.contains($0.id) }, at: 0)
            next = page.next
        } catch {
            if !error.isCancellation { self.error = error.shownText }
        }
    }

    /// Facebook's attachment links expire: fresh ones for this message.
    func refreshLinks(_ m: Message) async {
        struct Answer: Decodable { var message: Message }
        if let a: Answer = try? await api.send("POST", "chat/messages/\(m.id)/refresh") { replace(a.message) }
    }

    // ---- sending ----

    private struct Sent: Decodable { var conversation: Conversation; var message: Message }

    func send(_ text: String) async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        let quoted = replyTo
        replyTo = nil
        let local = draft(text: body, quoted: quoted)
        messages.append(local)
        await deliver(local)
    }

    func sendFile(_ data: Data, name: String, type: String, preview: Data?) async {
        let quoted = replyTo
        replyTo = nil
        var local = draft(text: "", quoted: quoted)
        local.attachments = [Attachment(type: Self.kind(of: type), url: nil, name: name)]
        local.localImage = preview
        messages.append(local)
        await deliver(local, file: (data, name, type))
    }

    /// A refused answer sent again (same clientId: never twice on the platform).
    func retry(_ m: Message) async {
        guard let i = messages.firstIndex(where: { $0.id == m.id }) else { return }
        messages[i].pending = .sending
        messages[i].errorCode = nil
        await deliver(messages[i], file: files[m.id])
    }

    func discard(_ m: Message) {
        messages.removeAll { $0.id == m.id }
        files[m.id] = nil
    }

    /// The bytes of files not sent yet (for "Gửi lại").
    private var files: [String: (Data, String, String)] = [:]

    private func deliver(_ local: Message, file: (Data, String, String)? = nil) async {
        let clientId = local.clientId ?? UUID().uuidString
        do {
            let sent: Sent
            if let file {
                files[local.id] = file
                var query: [URLQueryItem] = [
                    .init(name: "clientId", value: clientId), .init(name: "name", value: file.1), .init(name: "type", value: file.2),
                ]
                if let r = local.replyTo?.id { query.append(.init(name: "replyTo", value: r)) }
                sent = try await api.send(
                    "POST", "chat/conversations/\(conversationId)/files", query: query, file: (data: file.0, type: file.2))
            } else {
                var body = ["text": local.text, "clientId": clientId]
                if let r = local.replyTo?.id { body["replyTo"] = r }
                sent = try await api.send("POST", "chat/conversations/\(conversationId)/messages", json: body)
            }
            files[local.id] = nil
            conversation = sent.conversation
            store.place(sent.conversation, moved: true)
            settle(sent.message)
            save()
        } catch {
            guard let i = messages.firstIndex(where: { $0.id == local.id }) else { return }
            messages[i].pending = .failed
            messages[i].errorCode = (error as? APIError)?.code ?? "NETWORK"
        }
    }

    private func draft(text: String, quoted: Message?) -> Message {
        let clientId = UUID().uuidString.lowercased()
        return Message(
            id: "local-\(clientId)", conversationId: conversationId, direction: "out", text: text, attachments: [],
            sentAt: .now, clientId: clientId, reaction: nil, sender: nil,
            replyTo: quoted.map { ReplyRef(id: $0.id, direction: $0.direction, text: $0.text, name: $0.sender?.name) },
            pending: .sending, errorCode: nil, localImage: nil)
    }

    // ---- realtime ----

    private func apply(_ event: ChatEvent) {
        switch event {
        case .message(let c, let m) where c.id == conversationId:
            conversation = c
            settle(m)
            save()
            if m.direction == "in" { Task { await store.markRead(conversationId) } }
        case .messageChanged(let m) where m.conversationId == conversationId:
            replace(m)
        case .conversation(let c) where c.id == conversationId:
            conversation = c
        case .reload:
            // the stream was cut (background, network, the server's 10 minutes): read what came meanwhile
            Task { await load() }
        default:
            break
        }
    }

    /// The server's copy of a message: replaces the local one with the same clientId, or an older copy.
    private func settle(_ m: Message) {
        if let clientId = m.clientId, let i = messages.firstIndex(where: { $0.clientId == clientId && $0.pending != nil }) {
            var settled = m
            settled.localImage = messages[i].localImage // the picked picture until the platform's link loads
            messages[i] = settled
            return
        }
        if let i = messages.firstIndex(where: { $0.id == m.id }) {
            messages[i] = m
            return
        }
        let at = messages.lastIndex { $0.pending == nil && $0.sentAt <= m.sentAt }.map { $0 + 1 } ?? 0
        messages.insert(m, at: at)
    }

    private func replace(_ m: Message) {
        if let i = messages.firstIndex(where: { $0.id == m.id }) { messages[i] = m }
    }

    private func save() {
        Cache.write(Array(messages.filter { $0.pending == nil }.suffix(60)), "thread.\(conversationId)")
    }

    static func kind(of type: String) -> String {
        if type.hasPrefix("image/") { return "image" }
        if type.hasPrefix("video/") { return "video" }
        if type.hasPrefix("audio/") { return "audio" }
        return "file"
    }
}
